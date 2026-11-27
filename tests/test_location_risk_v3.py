from datetime import datetime, timezone
from pathlib import Path
from types import ModuleType, SimpleNamespace
import sys

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.services.risk_evidence import (
    LocationEvidence,
    MaxMindGeoIPProvider,
    assess_location_evidence,
    finalize_location_baseline,
    should_trust_location,
)
from app.services.risk_v2 import evaluate_risk_v2


def evidence(status="AVAILABLE", location_id="loc-a", **kwargs):
    return LocationEvidence(
        status=status,
        provider="test-mmdb",
        normalized_location_id=location_id if status == "AVAILABLE" else None,
        display_label="Test location" if status == "AVAILABLE" else None,
        lookup_timestamp="2026-11-28T00:00:00+00:00",
        **kwargs,
    )


def test_first_login_creates_baseline_only_after_accepted_passkey():
    location = assess_location_evidence(evidence(), {})
    assert location["rule_id"] == "LOCATION_FIRST_LOGIN"
    assert location["score"] == 0
    assert finalize_location_baseline(
        location, authentication_method="passkey", security_gate_passed=True,
        accepted=True, engine_mode="OBSERVE", proposed_action="ALLOW",
        actual_decision="ALLOW", now=datetime(2026, 11, 28, tzinfo=timezone.utc),
    ) is True
    assert location["baseline_trusted"] is True
    assert location["baseline_update_status"] == "BASELINE_CREATED"


def test_known_location_scores_zero():
    result = assess_location_evidence(evidence(), {"loc-a": {"display_label": "Test location"}})
    assert (result["rule_id"], result["score"], result["previous_known_location_match"]) == ("LOCATION_KNOWN", 0, True)


def test_new_location_scores_fifteen():
    result = assess_location_evidence(evidence("AVAILABLE", "loc-b"), {"loc-a": {}})
    assert (result["rule_id"], result["score"], result["previous_known_location_match"]) == ("LOCATION_NEW", 15, False)


@pytest.mark.parametrize("status,rule", [("UNKNOWN", "LOCATION_UNKNOWN"), ("UNAVAILABLE", "LOCATION_UNAVAILABLE"), ("ERROR", "LOCATION_ERROR")])
def test_unknown_unavailable_and_error_score_zero(status, rule):
    result = assess_location_evidence(evidence(status), {})
    assert result["rule_id"] == rule
    assert result["score"] == 0


def install_fake_geoip(monkeypatch, reader_cls):
    database = ModuleType("geoip2.database")
    database.Reader = reader_cls
    errors = ModuleType("geoip2.errors")
    class AddressNotFoundError(Exception): pass
    class InvalidDatabaseError(Exception): pass
    errors.AddressNotFoundError = AddressNotFoundError
    errors.InvalidDatabaseError = InvalidDatabaseError
    package = ModuleType("geoip2")
    package.database = database
    package.errors = errors
    monkeypatch.setitem(sys.modules, "geoip2", package)
    monkeypatch.setitem(sys.modules, "geoip2.database", database)
    monkeypatch.setitem(sys.modules, "geoip2.errors", errors)
    return errors


class FakeReader:
    def __init__(self, _path): pass
    def __enter__(self): return self
    def __exit__(self, *_args): return None
    def city(self, ip):
        return SimpleNamespace(
            country=SimpleNamespace(iso_code="VN", name="Vietnam", confidence=90),
            city=SimpleNamespace(name="Hanoi", confidence=80),
            location=SimpleNamespace(latitude=21.0285, longitude=105.8542, accuracy_radius=15),
        )


def test_missing_geoip_database_is_graceful():
    assert MaxMindGeoIPProvider(None).lookup("8.8.8.8").status == "UNAVAILABLE"
    assert MaxMindGeoIPProvider("missing.mmdb").lookup("8.8.8.8").status == "ERROR"


def test_invalid_mmdb_is_error(tmp_path, monkeypatch):
    path = tmp_path / "bad.mmdb"
    path.write_bytes(b"not an mmdb")
    errors = install_fake_geoip(monkeypatch, lambda _path: (_ for _ in ()).throw(errors.InvalidDatabaseError()))
    result = MaxMindGeoIPProvider(str(path)).lookup("8.8.8.8")
    assert result.status == "ERROR"
    assert result.reason == "GEOIP_DATABASE_INVALID"


def test_private_ip_is_unavailable_without_geoip_lookup():
    result = MaxMindGeoIPProvider("missing.mmdb").lookup("192.168.1.20")
    assert result.status == "UNAVAILABLE"
    assert result.reason == "NON_PUBLIC_IP"


@pytest.mark.parametrize("address", ["8.8.8.8", "2001:4860:4860::8888"])
def test_ipv4_and_ipv6_lookup_return_normalized_metadata(tmp_path, monkeypatch, address):
    path = tmp_path / "fake.mmdb"
    path.write_bytes(b"fake")
    install_fake_geoip(monkeypatch, FakeReader)
    result = MaxMindGeoIPProvider(str(path)).lookup(address)
    assert result.status == "AVAILABLE"
    assert result.normalized_location_id
    assert result.display_label == "Hanoi, Vietnam"
    assert result.provider == "maxmind-mmdb"
    assert result.lookup_timestamp
    assert result.confidence == 0.8
    assert not hasattr(result, "latitude") and not hasattr(result, "longitude")


def test_unsupported_ip_is_unknown():
    assert MaxMindGeoIPProvider(None).lookup("not-an-ip").status == "UNAVAILABLE"
    path = Path(__file__).resolve()
    # Configured provider parses the address before attempting to read the file.
    assert MaxMindGeoIPProvider(str(path)).lookup("not-an-ip").status == "UNKNOWN"


def test_provider_exception_does_not_raise_login_error(tmp_path, monkeypatch):
    path = tmp_path / "fake.mmdb"
    path.write_bytes(b"fake")
    install_fake_geoip(monkeypatch, lambda _path: (_ for _ in ()).throw(RuntimeError("provider failed")))
    result = MaxMindGeoIPProvider(str(path)).lookup("8.8.8.8")
    assert result.status == "ERROR"
    assert result.reason == "GEOIP_LOOKUP_FAILED"


def test_location_rule_fixed_cap_and_duplicate_scoring_prevention():
    location = {"score": 99, "state": "NEW", "normalized_location_id": "hash"}
    result = evaluate_risk_v2({"location_rule_id": "LOCATION_NEW", "_location_evidence": location}, config={"ai_enabled": False})
    factors = [factor for factor in result["factors"] if factor["category"] == "LOCATION"]
    assert len(factors) == 1
    assert factors[0]["points"] == 15
    assert result["category_scores"]["location"]["score"] == 15


def test_observe_does_not_poison_new_location_baseline():
    location = assess_location_evidence(evidence("AVAILABLE", "loc-new"), {"loc-old": {}})
    assert not should_trust_location(location, authentication_method="passkey", security_gate_passed=True,
        accepted=True, engine_mode="OBSERVE", proposed_action="ALLOW")


def test_suspicious_login_cannot_poison_location_history():
    location = assess_location_evidence(evidence("AVAILABLE", "loc-new"), {"loc-old": {}})
    assert not finalize_location_baseline(
        location, authentication_method="passkey", security_gate_passed=True,
        accepted=False, engine_mode="OBSERVE", proposed_action="STEP_UP",
        actual_decision="STEP_UP", now=datetime(2026, 11, 28, tzinfo=timezone.utc),
    )
    assert location["baseline_trusted"] is False
    assert location["baseline_update_status"] == "PENDING_STEP_UP"


def test_security_gate_failure_cannot_update_baseline():
    location = assess_location_evidence(evidence(), {})
    assert not should_trust_location(location, authentication_method="passkey", security_gate_passed=False,
        accepted=True, engine_mode="ENFORCE")


def test_new_location_requires_enforce_acceptance_or_passkey_stepup():
    location = assess_location_evidence(evidence("AVAILABLE", "loc-new"), {"loc-old": {}})
    assert should_trust_location(location, authentication_method="passkey", security_gate_passed=True,
        accepted=True, engine_mode="ENFORCE", proposed_action="ALLOW")
    assert should_trust_location(location, authentication_method="passkey", security_gate_passed=True,
        accepted=True, engine_mode="OBSERVE", proposed_action="STEP_UP", step_up_completed=True)
    assert not should_trust_location(location, authentication_method="passkey", security_gate_passed=True,
        accepted=False, engine_mode="ENFORCE", proposed_action="ALLOW")


def test_password_login_cannot_update_location_baseline():
    location = assess_location_evidence(evidence(), {})
    assert not should_trust_location(location, authentication_method="password", security_gate_passed=True,
        accepted=True, engine_mode="ENFORCE")
