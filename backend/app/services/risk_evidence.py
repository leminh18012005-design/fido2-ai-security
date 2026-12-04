"""Pluggable, fail-safe telemetry providers for Risk Engine V4."""

from __future__ import annotations

import ipaddress
import hashlib
import json
import time
from threading import Lock
from datetime import datetime, timezone
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen
from dataclasses import asdict, dataclass
from functools import lru_cache
from typing import Protocol


@dataclass(frozen=True)
class LocationEvidence:
    status: str
    source: str | None = None
    provider: str | None = None
    normalized_location_id: str | None = None
    display_label: str | None = None
    country_code: str | None = None
    city: str | None = None
    accuracy_radius_km: int | None = None
    confidence: float | None = None
    reason: str | None = None
    lookup_timestamp: str | None = None

    def to_dict(self) -> dict[str, object | None]:
        return asdict(self)


LOCATION_RULE_POINTS = {
    "LOCATION_KNOWN": 0,
    "LOCATION_NEW": 15,
    "LOCATION_FIRST_LOGIN": 0,
    "LOCATION_UNKNOWN": 0,
    "LOCATION_UNAVAILABLE": 0,
    "LOCATION_ERROR": 0,
}


def assess_location_evidence(
    evidence: LocationEvidence,
    trusted_locations: dict[str, dict[str, object]] | None = None,
) -> dict[str, object | None]:
    """Resolve one binary location result from provider evidence and trusted history."""
    trusted_locations = trusted_locations or {}
    location_id = evidence.normalized_location_id
    if evidence.status == "UNAVAILABLE":
        rule_id, state, match, reason = "LOCATION_UNAVAILABLE", "UNAVAILABLE", None, evidence.reason or "GeoIP is unavailable; location cannot be treated as safe."
    elif evidence.status == "ERROR":
        rule_id, state, match, reason = "LOCATION_ERROR", "ERROR", None, evidence.reason or "GeoIP lookup failed; location cannot be treated as safe."
    elif evidence.status != "AVAILABLE" or not location_id:
        rule_id, state, match, reason = "LOCATION_UNKNOWN", "UNKNOWN", None, evidence.reason or "GeoIP did not resolve a usable location."
    elif not trusted_locations:
        rule_id, state, match, reason = "LOCATION_FIRST_LOGIN", "FIRST_LOGIN", None, "No trusted location baseline exists yet."
    elif location_id in trusted_locations:
        rule_id, state, match, reason = "LOCATION_KNOWN", "KNOWN", True, "Location matches a previously trusted location."
    else:
        rule_id, state, match, reason = "LOCATION_NEW", "NEW", False, "Location differs from all previously trusted locations."
    return {
        "rule_id": rule_id,
        "score": LOCATION_RULE_POINTS[rule_id],
        "previous_known_location_match": match,
        "normalized_location_id": location_id,
        "display_label": evidence.display_label,
        "evidence_status": evidence.status,
        "provider": evidence.provider or evidence.source,
        "lookup_timestamp": evidence.lookup_timestamp,
        "accuracy_radius_km": evidence.accuracy_radius_km,
        "confidence": evidence.confidence,
        "state": state,
        "reason": reason,
        "baseline_trusted": False,
        "baseline_update_status": "NOT_UPDATED",
        "trusted_history": [{"normalized_location_id": key, **value} for key, value in trusted_locations.items()],
    }


def finalize_location_baseline(
    location: dict[str, object | None],
    *,
    authentication_method: str,
    security_gate_passed: bool,
    accepted: bool,
    engine_mode: str,
    proposed_action: str,
    actual_decision: str,
    now: datetime,
    step_up_completed: bool = False,
) -> bool:
    """Mark a location trusted only after the login policy/authentication is satisfied."""
    location["proposed_decision"] = proposed_action
    location["actual_decision"] = actual_decision
    allowed = should_trust_location(
        location,
        authentication_method=authentication_method,
        security_gate_passed=security_gate_passed,
        accepted=accepted,
        engine_mode=engine_mode,
        proposed_action=proposed_action,
        step_up_completed=step_up_completed,
    )
    if not allowed:
        if proposed_action == "STEP_UP" and not step_up_completed:
            location["baseline_update_status"] = "PENDING_STEP_UP"
        elif not accepted:
            location["baseline_update_status"] = "LOGIN_NOT_ACCEPTED"
        elif engine_mode == "OBSERVE" and location.get("rule_id") == "LOCATION_NEW":
            location["baseline_update_status"] = "NOT_UPDATED_OBSERVE_NEW_LOCATION"
        elif authentication_method != "passkey":
            location["baseline_update_status"] = "PASSKEY_REQUIRED"
        else:
            location["baseline_update_status"] = "NOT_UPDATED"
        return False
    location_id = str(location["normalized_location_id"])
    history = list(location.get("trusted_history") or [])
    existing = next((entry for entry in history if entry.get("normalized_location_id") == location_id), None)
    timestamp = now.isoformat()
    if existing:
        existing["last_seen_at"] = timestamp
        location["baseline_update_status"] = "LOCATION_REFRESHED"
    else:
        history.append({
            "normalized_location_id": location_id,
            "display_label": location.get("display_label") or "—",
            "first_seen_at": timestamp,
            "last_seen_at": timestamp,
        })
        location["baseline_update_status"] = "BASELINE_CREATED" if location.get("rule_id") == "LOCATION_FIRST_LOGIN" else "LOCATION_ADDED"
    location["trusted_history"] = history
    location["baseline_trusted"] = True
    location["baseline_first_seen_at"] = existing.get("first_seen_at") if existing else timestamp
    location["baseline_last_seen_at"] = timestamp
    return True


def should_trust_location(
    location: dict[str, object | None],
    *,
    authentication_method: str,
    security_gate_passed: bool,
    accepted: bool,
    engine_mode: str,
    proposed_action: str = "ALLOW",
    step_up_completed: bool = False,
) -> bool:
    """Only accepted Passkey logins can establish/extend trusted location history."""
    if (authentication_method != "passkey" or not security_gate_passed or not accepted
            or not location.get("normalized_location_id") or location.get("evidence_status") != "AVAILABLE"):
        return False
    if location.get("rule_id") == "LOCATION_FIRST_LOGIN":
        return proposed_action in {"ALLOW", "MONITOR"} or step_up_completed
    if location.get("rule_id") == "LOCATION_KNOWN":
        return proposed_action in {"ALLOW", "MONITOR"} or step_up_completed
    # OBSERVE must not turn a merely permitted new location into a trusted baseline.
    if location.get("rule_id") == "LOCATION_NEW":
        return step_up_completed or (engine_mode == "ENFORCE" and proposed_action in {"ALLOW", "MONITOR"})
    return False


class GeoIPProvider(Protocol):
    def lookup(self, address: str) -> LocationEvidence: ...


class MaxMindGeoIPProvider:
    """Optional local MMDB adapter. It never performs outbound lookups."""

    def __init__(self, database_path: str | None) -> None:
        self.database_path = database_path

    def database_status(self) -> dict[str, str | None]:
        if not self.database_path:
            return {"status": "UNAVAILABLE", "reason": "GEOIP_DATABASE_NOT_CONFIGURED", "provider": None}
        try:
            path = Path(self.database_path)
            if not path.is_file():
                return {"status": "ERROR", "reason": "GEOIP_DATABASE_FILE_MISSING", "provider": "maxmind-mmdb"}
        except (OSError, TypeError, ValueError):
            return {"status": "ERROR", "reason": "GEOIP_DATABASE_PATH_INVALID", "provider": "maxmind-mmdb"}
        try:
            import geoip2.database

            with geoip2.database.Reader(str(path)):
                pass
            return {"status": "AVAILABLE", "reason": None, "provider": "maxmind-mmdb"}
        except ImportError:
            return {"status": "ERROR", "reason": "GEOIP2_PACKAGE_NOT_INSTALLED", "provider": "maxmind-mmdb"}
        except Exception:
            return {"status": "ERROR", "reason": "GEOIP_DATABASE_INVALID", "provider": "maxmind-mmdb"}

    @staticmethod
    def _result(status: str, *, reason: str | None = None, **values) -> LocationEvidence:
        return LocationEvidence(
            status=status, source=values.get("provider"), provider=values.get("provider"),
            normalized_location_id=values.get("normalized_location_id"),
            display_label=values.get("display_label"), country_code=values.get("country_code"),
            city=values.get("city"), accuracy_radius_km=values.get("accuracy_radius_km"),
            confidence=values.get("confidence"), reason=reason,
            lookup_timestamp=datetime.now(timezone.utc).isoformat(),
        )

    def lookup(self, address: str) -> LocationEvidence:
        if not self.database_path:
            return self._result("UNAVAILABLE", provider="maxmind-mmdb", reason="GEOIP_DATABASE_NOT_CONFIGURED")
        try:
            ip = ipaddress.ip_address(address)
        except (ValueError, TypeError):
            return self._result("UNKNOWN", provider="maxmind-mmdb", reason="UNSUPPORTED_IP")
        if not ip.is_global:
            return self._result("UNAVAILABLE", provider="maxmind-mmdb", reason="NON_PUBLIC_IP")
        try:
            if not Path(self.database_path).is_file():
                return self._result("ERROR", provider="maxmind-mmdb", reason="GEOIP_DATABASE_FILE_MISSING")
        except (OSError, TypeError, ValueError):
            return self._result("ERROR", provider="maxmind-mmdb", reason="GEOIP_DATABASE_PATH_INVALID")
        try:
            import geoip2.database
        except ImportError:
            return self._result("ERROR", provider="maxmind-mmdb", reason="GEOIP2_PACKAGE_NOT_INSTALLED")
        try:
            with geoip2.database.Reader(str(self.database_path)) as reader:
                response = reader.city(str(ip))
            country = response.country.iso_code
            city = response.city.name
            location = response.location
            lat = location.latitude
            lon = location.longitude
            radius = location.accuracy_radius
            confidence_values = [
                value / 100
                for value in (getattr(response.city, "confidence", None), getattr(response.country, "confidence", None))
                if isinstance(value, int) and not isinstance(value, bool)
            ]
            confidence = min(confidence_values) if confidence_values else None
            if lat is None or lon is None:
                country_name = response.country.name or country
                return self._result(
                    "UNKNOWN", provider="maxmind-mmdb", display_label=country_name,
                    country_code=country, city=city[:100] if city else None,
                    accuracy_radius_km=int(radius) if radius is not None else None,
                    confidence=confidence, reason="LOCATION_FIELDS_MISSING",
                )
            # Round before deriving a one-way identifier; raw coordinates are discarded.
            coarse_cell = f"{round(float(lat), 1):.1f}:{round(float(lon), 1):.1f}"
            normalized_id = hashlib.sha256(f"fidoguard-location-v1:{coarse_cell}".encode()).hexdigest()
            country_name = response.country.name or country
            label = ", ".join(part for part in (city, country_name) if part)
            return self._result(
                "AVAILABLE", provider="maxmind-mmdb", normalized_location_id=normalized_id,
                display_label=label[:140] if label else country or "Resolved location",
                country_code=country, city=city[:100] if city else None,
                accuracy_radius_km=int(radius) if radius is not None else None,
                confidence=confidence,
            )
        except Exception as exc:
            try:
                import geoip2.errors

                if isinstance(exc, geoip2.errors.AddressNotFoundError):
                    return self._result("UNKNOWN", provider="maxmind-mmdb", reason="ADDRESS_NOT_FOUND")
                if isinstance(exc, geoip2.errors.InvalidDatabaseError):
                    return self._result("ERROR", provider="maxmind-mmdb", reason="GEOIP_DATABASE_INVALID")
            except ImportError:
                pass
            return self._result("ERROR", provider="maxmind-mmdb", reason="GEOIP_LOOKUP_FAILED")


@dataclass(frozen=True)
class NetworkEvidence:
    status: str
    vpn_or_proxy: bool | None = None
    asn: int | None = None
    reputation: str | None = None
    threat_confirmed: bool | None = None
    confidence: float | None = None
    source: str | None = None
    reason: str | None = None
    tor_exit: bool | None = None
    datacenter: bool | None = None
    ip_blacklisted: bool | None = None


class NetworkIntelProvider(Protocol):
    def lookup(self, address: str) -> NetworkEvidence: ...


class UnavailableNetworkIntelProvider:
    """Safe default until an explicitly configured intel source is supplied."""

    def lookup(self, address: str) -> NetworkEvidence:
        return NetworkEvidence("UNAVAILABLE", reason="NETWORK_INTEL_PROVIDER_NOT_CONFIGURED")


class HttpNetworkIntelProvider:
    """Generic JSON adapter; credentials and endpoint are supplied by environment."""

    def __init__(self, endpoint: str | None, api_key: str | None, timeout_seconds: float = 2.0) -> None:
        self.endpoint = endpoint
        self.api_key = api_key
        self.timeout_seconds = timeout_seconds

    def lookup(self, address: str) -> NetworkEvidence:
        if not self.endpoint or not self.api_key:
            return NetworkEvidence("UNAVAILABLE", reason="NETWORK_INTEL_PROVIDER_NOT_CONFIGURED")
        try:
            ip = ipaddress.ip_address(address)
            if not ip.is_global:
                return NetworkEvidence("UNAVAILABLE", reason="NON_PUBLIC_IP")
            parsed = urlsplit(self.endpoint)
            if (parsed.scheme != "https" or not parsed.hostname or parsed.username or parsed.password
                    or parsed.fragment or parsed.hostname.lower() in {"localhost", "metadata.google.internal"}
                    or parsed.hostname.lower().endswith((".localhost", ".local"))):
                return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_URL_REJECTED")
            try:
                endpoint_ip = ipaddress.ip_address(parsed.hostname)
                if not endpoint_ip.is_global:
                    return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_URL_REJECTED")
            except ValueError:
                pass
            key_fingerprint = hashlib.sha256(self.api_key.encode("utf-8")).hexdigest()[:16]
            cache_key = (f"{self.endpoint}:{key_fingerprint}", str(ip))
            cached = _network_cache_get(cache_key)
            if cached is not None:
                return cached
            if not _network_rate_limit(parsed.hostname.lower()):
                return NetworkEvidence("UNAVAILABLE", source="configured-network-intel", reason="PROVIDER_RATE_LIMITED")
            request = Request(
                self.endpoint,
                data=json.dumps({"ip": str(ip)}).encode("utf-8"),
                headers={"Authorization": f"Bearer {self.api_key}", "Content-Type": "application/json", "Accept": "application/json"},
                method="POST",
            )
            raw = None
            for attempt_number in range(2):
                try:
                    with urlopen(request, timeout=self.timeout_seconds) as response:
                        if response.status != 200:
                            return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_HTTP_ERROR")
                        raw = response.read(4097)
                    break
                except HTTPError as exc:
                    if attempt_number == 0 and exc.code in {429, 500, 502, 503, 504}:
                        continue
                    raise
                except (URLError, TimeoutError, OSError):
                    if attempt_number == 0:
                        continue
                    raise
            if raw is None:
                return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_UNAVAILABLE")
            if len(raw) > 4096:
                return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_RESPONSE_TOO_LARGE")
            payload = json.loads(raw)
            if not isinstance(payload, dict):
                raise ValueError("Provider payload must be an object")
            confidence = payload.get("confidence")
            if confidence is not None and (isinstance(confidence, bool) or not isinstance(confidence, (int, float)) or not 0 <= confidence <= 1):
                raise ValueError("Invalid confidence")
            vpn = payload.get("vpn_or_proxy")
            threat = payload.get("threat_confirmed")
            tor_exit = payload.get("tor_exit")
            datacenter = payload.get("datacenter")
            ip_blacklisted = payload.get("ip_blacklisted")
            if vpn is not None and not isinstance(vpn, bool):
                raise ValueError("Invalid vpn_or_proxy")
            if threat is not None and not isinstance(threat, bool):
                raise ValueError("Invalid threat_confirmed")
            for name, value in (("tor_exit", tor_exit), ("datacenter", datacenter), ("ip_blacklisted", ip_blacklisted)):
                if value is not None and not isinstance(value, bool):
                    raise ValueError(f"Invalid {name}")
            asn = payload.get("asn")
            if asn is not None and (isinstance(asn, bool) or not isinstance(asn, int) or not 0 < asn <= 4_294_967_295):
                raise ValueError("Invalid ASN")
            reputation = payload.get("reputation")
            if reputation is not None and reputation not in {"good", "neutral", "bad", "malicious"}:
                raise ValueError("Invalid reputation")
            result = NetworkEvidence(
                "AVAILABLE", vpn, asn, reputation, threat,
                tor_exit=tor_exit, datacenter=datacenter, ip_blacklisted=ip_blacklisted,
                confidence=float(confidence) if confidence is not None else None,
                source="configured-network-intel",
            )
            _network_cache_put(cache_key, result)
            return result
        except (URLError, TimeoutError):
            return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_UNAVAILABLE")
        except Exception:
            return NetworkEvidence("ERROR", source="configured-network-intel", reason="PROVIDER_RESPONSE_INVALID")


_network_cache_lock = Lock()
_network_cache: dict[tuple[str, str], tuple[float, NetworkEvidence]] = {}
_network_rate_lock = Lock()
_network_rate_buckets: dict[str, tuple[float, float]] = {}


def _network_rate_limit(host: str) -> bool:
    """Small process-local token bucket (burst 10, refill 5 requests/second)."""
    now = time.monotonic()
    with _network_rate_lock:
        tokens, updated = _network_rate_buckets.get(host, (10.0, now))
        tokens = min(10.0, tokens + max(0.0, now - updated) * 5.0)
        if tokens < 1.0:
            _network_rate_buckets[host] = (tokens, now)
            return False
        _network_rate_buckets[host] = (tokens - 1.0, now)
        if len(_network_rate_buckets) > 128:
            oldest = min(_network_rate_buckets, key=lambda item: _network_rate_buckets[item][1])
            _network_rate_buckets.pop(oldest, None)
        return True


def _network_cache_get(key: tuple[str, str]) -> NetworkEvidence | None:
    now = time.monotonic()
    with _network_cache_lock:
        row = _network_cache.get(key)
        if row is None:
            return None
        if row[0] <= now:
            _network_cache.pop(key, None)
            return None
        return row[1]


def _network_cache_put(key: tuple[str, str], evidence: NetworkEvidence) -> None:
    with _network_cache_lock:
        if len(_network_cache) >= 512:
            oldest = min(_network_cache, key=lambda item: _network_cache[item][0])
            _network_cache.pop(oldest, None)
        _network_cache[key] = (time.monotonic() + 60, evidence)


@lru_cache(maxsize=512)
def normalize_ip(address: str) -> str:
    return str(ipaddress.ip_address(address.strip()))
