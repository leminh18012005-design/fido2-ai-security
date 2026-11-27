"""Deterministic, auditable hybrid login risk scoring.

Only observed signals are evaluated. ``None`` always means unknown and does not
trigger a rule. Gemini is deliberately an optional, capped anomaly contribution.
"""

from __future__ import annotations

from copy import deepcopy
from dataclasses import dataclass
from datetime import datetime, timezone
import hashlib
import json
from typing import Any, Callable


CATEGORY_CAPS = {
    "AUTHENTICATION": 0,
    "DEVICE": 20,
    "NETWORK": 25,
    "LOCATION": 15,
    "BEHAVIOR": 20,
    "SESSION": 15,
    "AI_ANOMALY": 5,
}

RULE_CATALOG: dict[str, dict[str, Any]] = {
    "AUTH_001": {"category": "AUTHENTICATION", "description": "FIDO/Passkey verification succeeded", "points": 0},
    "AUTH_002": {"category": "AUTHENTICATION", "description": "FIDO signature verification failed", "points": 0, "hard_block": True},
    "AUTH_003": {"category": "AUTHENTICATION", "description": "FIDO challenge expired", "points": 0, "hard_block": True},
    "AUTH_004": {"category": "AUTHENTICATION", "description": "FIDO challenge replay detected", "points": 0, "hard_block": True},
    "AUTH_005": {"category": "AUTHENTICATION", "description": "Credential does not exist", "points": 0, "hard_block": True},
    "AUTH_006": {"category": "AUTHENTICATION", "description": "Credential revoked", "points": 0, "hard_block": True},
    "AUTH_007": {"category": "AUTHENTICATION", "description": "Account disabled or locked", "points": 0, "hard_block": True},
    "DEVICE_001": {"category": "DEVICE", "description": "Recognized device", "points": 0},
    "DEVICE_002": {"category": "DEVICE", "description": "New or unrecognized browser fingerprint", "points": 10},
    "DEVICE_003": {"category": "DEVICE", "description": "Small device fingerprint change", "points": 5},
    "DEVICE_004": {"category": "DEVICE", "description": "Significant device fingerprint change", "points": 15},
    "DEVICE_005": {"category": "DEVICE", "description": "Device abuse history confirmed", "points": 20},
    "DEVICE_006": {"category": "DEVICE", "description": "Device is on an authenticated blacklist", "points": 0, "hard_block": True},
    "NETWORK_001": {"category": "NETWORK", "description": "Previously observed IP", "points": 0},
    "NETWORK_002": {"category": "NETWORK", "description": "New IP compared with recorded account history", "points": 5},
    "NETWORK_003": {"category": "NETWORK", "description": "VPN/proxy signal from an integrated provider", "points": 5},
    "NETWORK_004": {"category": "NETWORK", "description": "Bad IP reputation from an integrated provider", "points": 15},
    "NETWORK_005": {"category": "NETWORK", "description": "Threat intelligence confirms dangerous IP", "points": 20},
    "NETWORK_006": {"category": "NETWORK", "description": "High failed-login velocity for IP/subnet", "points": 10},
    "LOCATION_KNOWN": {"category": "LOCATION", "description": "Previously trusted binary location match", "points": 0},
    "LOCATION_NEW": {"category": "LOCATION", "description": "New binary location compared with trusted history", "points": 15},
    "LOCATION_FIRST_LOGIN": {"category": "LOCATION", "description": "First resolvable login; baseline pending successful Passkey authentication", "points": 0},
    "LOCATION_UNKNOWN": {"category": "LOCATION", "description": "Location evidence could not be resolved", "points": 0},
    "LOCATION_UNAVAILABLE": {"category": "LOCATION", "description": "GeoIP provider or database unavailable", "points": 0},
    "LOCATION_ERROR": {"category": "LOCATION", "description": "GeoIP lookup failed", "points": 0},
    # Retained only so old stored admin configs can be read; these rules are never scored.
    "LOCATION_001": {"category": "LOCATION", "description": "Deprecated location rule; not scored", "points": 0, "deprecated": True},
    "LOCATION_002": {"category": "LOCATION", "description": "Deprecated country/distance rule; not scored", "points": 0, "deprecated": True},
    "LOCATION_003": {"category": "LOCATION", "description": "Deprecated country rule; not scored", "points": 0, "deprecated": True},
    "LOCATION_004": {"category": "LOCATION", "description": "Deprecated impossible-travel rule; not scored", "points": 0, "deprecated": True},
    "BEHAVIOR_001": {"category": "BEHAVIOR", "description": "Login behavior within observed norm", "points": 0},
    "BEHAVIOR_002": {"category": "BEHAVIOR", "description": "Unusual login frequency", "points": 5},
    "BEHAVIOR_003": {"category": "BEHAVIOR", "description": "3–5 failed attempts in the configured window", "points": 5},
    "BEHAVIOR_004": {"category": "BEHAVIOR", "description": "6–10 failed attempts in the configured window", "points": 12},
    "BEHAVIOR_005": {"category": "BEHAVIOR", "description": "More than 10 failed attempts in the configured window", "points": 20},
    "BEHAVIOR_006": {"category": "BEHAVIOR", "description": "Login hour is outside the established personal pattern", "points": 5},
    "SESSION_001": {"category": "SESSION", "description": "Session context appears normal", "points": 0},
    "SESSION_002": {"category": "SESSION", "description": "Unusual session context", "points": 5},
    "SESSION_003": {"category": "SESSION", "description": "Session replay is confirmed", "points": 0, "hard_block": True},
    "SESSION_004": {"category": "SESSION", "description": "Token/session tampering is confirmed", "points": 0, "hard_block": True},
    "AI_ANOMALY": {"category": "AI_ANOMALY", "description": "Gemini anomaly contribution", "points": 0},
}

DEFAULT_RISK_ENGINE_V2_CONFIG: dict[str, Any] = {
    "version": "risk-v3.0.0",
    "enabled": True,
    "ai_enabled": True,
    "ai_score_enabled": False,
    "ai_max_points": 5,
    "ai_timeout_seconds": 4,
    "ai_min_confidence": 0.35,
    "velocity_window_seconds": 600,
    "network_failed_threshold": 5,
    "engine_mode": "OBSERVE",
    "category_caps": deepcopy(CATEGORY_CAPS),
    "thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 79, "block_min": 80},
    "block_min_independent_signals": 2,
    "rules": {
        rule_id: {"enabled": True, "points": int(rule["points"])}
        for rule_id, rule in RULE_CATALOG.items()
    },
}


def validate_risk_config(config: dict[str, Any]) -> dict[str, Any]:
    """Merge a partial config into defaults and reject unsafe/incoherent values."""
    if not isinstance(config, dict):
        raise ValueError("Risk Engine V2 config must be an object")
    merged = deepcopy(DEFAULT_RISK_ENGINE_V2_CONFIG)
    # Upgrade persisted V2 policies in memory. Preserve operator rule enablement,
    # but install the reviewed V3 caps and bands without writing to the database.
    stored_version = str(config.get("version", ""))
    is_legacy_v2 = stored_version.startswith("risk-v2")
    for key in ("version", "enabled", "ai_enabled", "ai_score_enabled", "ai_max_points", "ai_timeout_seconds", "ai_min_confidence", "velocity_window_seconds", "network_failed_threshold", "engine_mode", "block_min_independent_signals"):
        if key in config:
            merged[key] = config[key]
    for key in ("category_caps", "thresholds", "rules"):
        if key in config:
            if not isinstance(config[key], dict):
                raise ValueError(f"{key} must be an object")
            merged[key].update(config[key])
    if is_legacy_v2:
        merged["version"] = "risk-v3.0.0"
        merged["category_caps"] = deepcopy(CATEGORY_CAPS)
        merged["thresholds"] = deepcopy(DEFAULT_RISK_ENGINE_V2_CONFIG["thresholds"])
        merged["engine_mode"] = "OBSERVE"
        merged["ai_score_enabled"] = False
        merged["block_min_independent_signals"] = 2
        for rule_id, defaults in DEFAULT_RISK_ENGINE_V2_CONFIG["rules"].items():
            old = (config.get("rules") or {}).get(rule_id, {})
            # Caps may shrink. Clamp existing values to the V3 category ceiling.
            merged["rules"][rule_id] = {
                "enabled": old.get("enabled", defaults["enabled"]),
                "points": min(int(old.get("points", defaults["points"])), CATEGORY_CAPS[RULE_CATALOG[rule_id]["category"]]),
            }
    if merged["ai_score_enabled"]:
        raise ValueError("Gemini remains advisory-only in Risk Engine V3; ai_score_enabled must be false")
    unknown_top_level = set(config) - {
        "version", "enabled", "ai_enabled", "ai_score_enabled", "ai_max_points", "ai_timeout_seconds",
        "ai_min_confidence", "velocity_window_seconds", "network_failed_threshold", "engine_mode", "block_min_independent_signals",
        "category_caps", "thresholds", "rules",
    }
    if unknown_top_level:
        raise ValueError(f"Unknown Risk Engine V2 config keys: {', '.join(sorted(unknown_top_level))}")
    if not isinstance(merged["version"], str) or not merged["version"].strip() or len(merged["version"]) > 40:
        raise ValueError("version must be a non-empty string of at most 40 characters")
    for name in ("enabled", "ai_enabled", "ai_score_enabled"):
        if not isinstance(merged[name], bool):
            raise ValueError(f"{name} must be boolean")
    if not merged["enabled"]:
        raise ValueError("Risk Engine V2 must remain enabled as the server-side decision source")
    for name, low, high in (("ai_max_points", 0, 5), ("ai_timeout_seconds", 1, 10), ("velocity_window_seconds", 60, 86400), ("network_failed_threshold", 1, 1000)):
        value = merged[name]
        if isinstance(value, bool) or not isinstance(value, int) or not low <= value <= high:
            raise ValueError(f"{name} must be an integer between {low} and {high}")
    confidence = merged["ai_min_confidence"]
    if isinstance(confidence, bool) or not isinstance(confidence, (int, float)) or not 0 <= confidence <= 1:
        raise ValueError("ai_min_confidence must be between 0 and 1")
    unknown_categories = set(merged["category_caps"]) - set(CATEGORY_CAPS)
    if unknown_categories:
        raise ValueError(f"Unknown risk categories: {', '.join(sorted(unknown_categories))}")
    unknown_thresholds = set(merged["thresholds"]) - {"allow_max", "monitor_max", "step_up_max", "block_min"}
    if unknown_thresholds:
        raise ValueError(f"Unknown risk thresholds: {', '.join(sorted(unknown_thresholds))}")
    for category, default_cap in CATEGORY_CAPS.items():
        cap = merged["category_caps"].get(category)
        if isinstance(cap, bool) or not isinstance(cap, int) or not 0 <= cap <= default_cap:
            raise ValueError(f"category_caps.{category} must be between 0 and {default_cap}")
    if merged["category_caps"]["LOCATION"] != 15:
        raise ValueError("LOCATION category cap is fixed at 15 points")
    if merged["category_caps"]["AUTHENTICATION"] != 0:
        raise ValueError("Authentication is handled by Security Gate and must have a zero-point cap")
    if sum(merged["category_caps"].values()) != 100:
        raise ValueError("category caps must total 100 points")
    if merged["engine_mode"] not in {"OBSERVE", "ENFORCE"}:
        raise ValueError("engine_mode must be OBSERVE or ENFORCE")
    independent_count = merged["block_min_independent_signals"]
    if isinstance(independent_count, bool) or not isinstance(independent_count, int) or not 1 <= independent_count <= 6:
        raise ValueError("block_min_independent_signals must be between 1 and 6")
    threshold_values = merged["thresholds"]
    names = ("allow_max", "monitor_max", "step_up_max", "block_min")
    if any(isinstance(threshold_values.get(name), bool) or not isinstance(threshold_values.get(name), int) for name in names):
        raise ValueError("all risk thresholds must be integers")
    allow_max, monitor_max, step_up_max, block_min = (threshold_values[name] for name in names)
    if not (0 <= allow_max < monitor_max < step_up_max < block_min <= 95):
        raise ValueError("thresholds must satisfy 0 <= allow_max < monitor_max < step_up_max < block_min <= 95")
    if (allow_max, monitor_max, step_up_max, block_min) != (19, 39, 79, 80):
        # V3's initial decision bands are reviewed defaults. Admins may tune them later.
        pass
    for rule_id, rule_default in RULE_CATALOG.items():
        entry = merged["rules"].get(rule_id, {"enabled": True, "points": int(rule_default["points"])})
        if not isinstance(entry, dict) or not isinstance(entry.get("enabled", True), bool):
            raise ValueError(f"rules.{rule_id} must include a boolean enabled flag")
        if rule_default.get("hard_block") and entry.get("enabled", True) is not True:
            raise ValueError(f"Hard-block rule {rule_id} cannot be disabled")
        points = entry.get("points", int(rule_default["points"]))
        if isinstance(points, bool) or not isinstance(points, int) or not 0 <= points <= CATEGORY_CAPS[rule_default["category"]]:
            raise ValueError(f"rules.{rule_id}.points is outside its category cap")
        merged["rules"][rule_id] = {"enabled": entry.get("enabled", True), "points": points}
        if rule_default.get("deprecated"):
            merged["rules"][rule_id] = {"enabled": False, "points": 0}
    for rule_id, points in {
        "LOCATION_KNOWN": 0, "LOCATION_NEW": 15, "LOCATION_FIRST_LOGIN": 0,
        "LOCATION_UNKNOWN": 0, "LOCATION_UNAVAILABLE": 0, "LOCATION_ERROR": 0,
    }.items():
        merged["rules"][rule_id] = {"enabled": True, "points": points}
    unknown_rules = set(merged["rules"]) - set(RULE_CATALOG)
    if unknown_rules:
        raise ValueError(f"Unknown risk rule IDs: {', '.join(sorted(unknown_rules))}")
    return merged


def effective_risk_config(config: dict[str, Any] | None) -> dict[str, Any]:
    """Validate the standalone V2 configuration object."""
    return validate_risk_config(config or {})


@dataclass(frozen=True)
class GeminiAnomalyResult:
    anomaly_level: str
    risk_points: int
    confidence: float
    signals: tuple[str, ...]
    reasoning: str
    recommendation: str
    anomaly_detected: bool | None = None
    supporting_evidence_ids: tuple[str, ...] = ()


def _rule_factor(
    rule_id: str,
    *,
    points: int | None = None,
    evidence: dict[str, Any] | None = None,
    reason: str | None = None,
    metadata: dict[str, Any] | None = None,
) -> dict[str, Any]:
    definition = RULE_CATALOG[rule_id]
    meta = metadata or {}
    configured = int(points if points is not None else DEFAULT_RISK_ENGINE_V2_CONFIG["rules"][rule_id]["points"])
    return {
        "rule_id": rule_id,
        "evidence_id": f"{rule_id.lower()}:{hashlib.sha256(json.dumps(evidence or {}, sort_keys=True, default=str, separators=(',', ':')).encode()).hexdigest()[:12]}",
        "category": definition["category"],
        "points": 0,
        "configured_points": configured,
        "max_points": CATEGORY_CAPS[definition["category"]],
        "triggered": True,
        "applied": False,
        "suppressed_reason": None,
        "reason": reason or definition["description"],
        "evidence": evidence or {},
        "source": meta.get("source"),
        "observed_at": meta.get("observed_at") or (datetime.now(timezone.utc).isoformat() if meta.get("status") not in {None, "UNKNOWN"} else None),
        "confidence": meta.get("confidence"),
        "evidence_status": meta.get("status", "UNKNOWN"),
        "independence_key": meta.get("independence_key"),
        "hard_block": bool(definition.get("hard_block")),
    }


def evaluateHardRules(context: dict[str, Any], config: dict[str, Any]) -> list[dict[str, Any]]:
    checks = {
        "AUTH_002": (context.get("fido_verified") is False, "FIDO signature verification failed"),
        "AUTH_003": (context.get("challenge_expired") is True, "FIDO challenge expired"),
        "AUTH_004": (context.get("challenge_replayed") is True, "FIDO challenge replay detected"),
        "AUTH_005": (context.get("credential_exists") is False, "Credential does not exist"),
        "AUTH_006": (context.get("credential_revoked") is True, "Credential is revoked"),
        "AUTH_007": (context.get("account_active") is False, "Account is disabled or locked"),
        "DEVICE_006": (context.get("device_blacklisted") is True, "Device blacklist match was explicitly confirmed"),
        "SESSION_003": (context.get("session_replay_confirmed") is True, "Session replay was explicitly confirmed"),
        "SESSION_004": (context.get("session_tampering_confirmed") is True, "Session/token tampering was explicitly confirmed"),
    }
    evidence_meta = context.get("_evidence", {})
    return [
        _rule_factor(rule_id, evidence={"verified_signal": True}, reason=reason, metadata=evidence_meta.get(rule_id, {"source": "server_authentication", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "security_gate"}))
        for rule_id, (triggered, reason) in checks.items()
        if triggered and config["rules"][rule_id]["enabled"]
    ]


def applyCorrelationRules(context: dict[str, Any], factors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keep every triggered rule in the audit, marking correlated evidence as suppressed."""
    out = [dict(factor) for factor in factors]
    ids = {factor["rule_id"] for factor in out}
    suppress: dict[str, str] = {}
    if "DEVICE_002" in ids:
        suppress.update({"DEVICE_003": "CORRELATED_WITH_NEW_BROWSER", "DEVICE_004": "CORRELATED_WITH_NEW_BROWSER"})
    # These provider findings often describe the same IP reputation event.
    provider_findings = [factor for factor in out if factor["rule_id"] in {"NETWORK_003", "NETWORK_004", "NETWORK_005"}]
    if len(provider_findings) > 1:
        strongest = max(provider_findings, key=lambda item: (item["configured_points"], item["rule_id"]))
        for factor in provider_findings:
            if factor is not strongest:
                suppress[factor["rule_id"]] = "CORRELATED_NETWORK_PROVIDER_SIGNAL"
    for factor in out:
        reason = suppress.get(factor["rule_id"])
        if reason and int(factor["configured_points"]) > 0:
            factor["suppressed_reason"] = reason
    return out


def aggregateCategoryScores(factors: list[dict[str, Any]], config: dict[str, Any]) -> list[dict[str, Any]]:
    categories = []
    for category, default_cap in CATEGORY_CAPS.items():
        cap = int(config["category_caps"][category])
        category_factors = [factor for factor in factors if factor["category"] == category]
        # Stable priority: explicit hard blocks first, then larger configured factors, then rule ID.
        category_factors.sort(key=lambda item: (not item["hard_block"], -item["configured_points"], item["rule_id"]))
        remaining = cap
        awarded = []
        for factor in category_factors:
            actual = 0 if factor.get("suppressed_reason") else min(int(factor["configured_points"]), remaining)
            remaining -= actual
            suppression = factor.get("suppressed_reason")
            if actual == 0 and not suppression and int(factor["configured_points"]) > 0:
                suppression = "CATEGORY_CAP_REACHED"
            awarded.append({**factor, "points": actual, "applied": actual > 0, "suppressed_reason": suppression})
        coverage = (config.get("coverage") or {}).get(category, "UNKNOWN")
        categories.append({"category": category, "score": cap - remaining, "max_score": cap, "status": coverage, "factors": awarded})
    return categories


def calculateFinalRiskScore(categories: list[dict[str, Any]], hard_block: bool) -> int:
    # Return awarded rule points as-is. Security Gate and Gemini are excluded;
    # the deterministic categories therefore have a maximum of 95 points.
    return min(95, sum(int(category["score"]) for category in categories))


def evaluateDecisionPolicy(
    score: int,
    config: dict[str, Any],
    hard_block: bool = False,
    independent_high_confidence_signals: int = 0,
) -> tuple[str, str]:
    if hard_block:
        return "CRITICAL", "BLOCK"
    if score >= config["thresholds"]["block_min"] and independent_high_confidence_signals >= config["block_min_independent_signals"]:
        return "CRITICAL", "BLOCK"
    if score > config["thresholds"]["step_up_max"] or score >= config["thresholds"]["block_min"]:
        return "HIGH", "STEP_UP"
    if score > config["thresholds"]["monitor_max"]:
        return "HIGH", "STEP_UP"
    if score > config["thresholds"]["allow_max"]:
        return "GUARDED", "MONITOR"
    return "LOW", "ALLOW"


def evaluate_risk_v2(
    context: dict[str, Any],
    *,
    config: dict[str, Any] | None = None,
    ai_analyzer: Callable[[dict[str, Any], int], GeminiAnomalyResult] | None = None,
    ai_status_on_error: str = "UNAVAILABLE",
) -> dict[str, Any]:
    effective = validate_risk_config(config or {})
    if not effective["enabled"]:
        raise ValueError("Risk Engine V2 is disabled; refusing to silently bypass server-side risk policy")
    effective["coverage"] = context.get("_coverage", {})
    evaluated_at = datetime.now(timezone.utc).isoformat()
    hard_factors = evaluateHardRules(context, effective)
    hard_block = bool(hard_factors)
    factors = list(hard_factors)
    for rule_id, signal_key, signal_value, reason in (
        ("DEVICE_001", "known_device", True, "Device is recognized from account history"),
        ("DEVICE_002", "known_device", False, "Device is not recognized from account history"),
        ("DEVICE_003", "fingerprint_change", "minor", "Device fingerprint changed slightly"),
        ("DEVICE_004", "fingerprint_change", "significant", "Device fingerprint changed significantly"),
        ("DEVICE_005", "device_abuse_history", True, "Prior abuse history is available for this device"),
        ("NETWORK_001", "known_ip", True, "IP was observed in prior account login history"),
        ("NETWORK_002", "known_ip", False, "IP differs from available prior account login history"),
        ("NETWORK_003", "vpn_detected", True, "VPN/proxy was reported by an integrated provider"),
        ("NETWORK_004", "ip_reputation_bad", True, "An integrated provider reported bad IP reputation"),
        ("NETWORK_005", "ip_threat_confirmed", True, "Threat intelligence explicitly confirmed a dangerous IP"),
        ("NETWORK_006", "ip_failed_velocity_high", True, "High IP/subnet failure velocity was observed"),
        ("BEHAVIOR_002", "login_frequency_unusual", True, "Login frequency is outside the observed account norm"),
        ("BEHAVIOR_006", "login_hour_unusual", True, "Login hour is outside the established personal pattern"),
        ("SESSION_002", "session_context_unusual", True, "Session context is explicitly marked unusual"),
        ("SESSION_003", "session_replay_confirmed", True, "Session replay was explicitly confirmed"),
        ("SESSION_004", "session_tampering_confirmed", True, "Session/token tampering was explicitly confirmed"),
    ):
        if rule_id == "DEVICE_002" and context.get("fingerprint_change") == "minor":
            # A version-only browser signature change is a lower-risk variant,
            # not an additional new-device event.
            continue
        if context.get(signal_key) == signal_value and effective["rules"][rule_id]["enabled"]:
            # Hard-rule factors are emitted by evaluateHardRules, not duplicated here.
            if RULE_CATALOG[rule_id].get("hard_block"):
                continue
            factors.append(_rule_factor(rule_id, points=effective["rules"][rule_id]["points"], evidence={signal_key: signal_value}, reason=reason, metadata=context.get("_evidence", {}).get(signal_key)))
    location_rule_id = context.get("location_rule_id")
    if location_rule_id in {"LOCATION_KNOWN", "LOCATION_NEW", "LOCATION_FIRST_LOGIN", "LOCATION_UNKNOWN", "LOCATION_UNAVAILABLE", "LOCATION_ERROR"}:
        location = context.get("_location_evidence") or {}
        # Exactly one rule per login; category aggregation remains an additional cap.
        factors.append(_rule_factor(
            location_rule_id,
            points=int(location.get("score", 0)),
            evidence={key: location.get(key) for key in (
                "state", "normalized_location_id", "evidence_status", "previous_known_location_match",
                "provider", "lookup_timestamp", "accuracy_radius_km", "confidence",
            )},
            reason=str(location.get("reason") or RULE_CATALOG[location_rule_id]["description"]),
            metadata=context.get("_evidence", {}).get("location_evidence"),
        ))
    failed_count = context.get("failed_attempts_window")
    if isinstance(failed_count, int) and not isinstance(failed_count, bool) and failed_count >= 3:
        band = "BEHAVIOR_005" if failed_count > 10 else "BEHAVIOR_004" if failed_count >= 6 else "BEHAVIOR_003"
        if effective["rules"][band]["enabled"]:
            factors.append(_rule_factor(band, points=effective["rules"][band]["points"], evidence={"failed_attempts": failed_count, "window_seconds": effective["velocity_window_seconds"]}, metadata=context.get("_evidence", {}).get("failed_attempts_window")))
    if context.get("login_behavior_normal") is True and effective["rules"]["BEHAVIOR_001"]["enabled"]:
        factors.append(_rule_factor("BEHAVIOR_001", points=0, evidence={"login_behavior_normal": True}, metadata=context.get("_evidence", {}).get("login_behavior_normal")))
    if context.get("session_replay_confirmed") is True and effective["rules"]["SESSION_003"]["enabled"]:
        # Added by evaluateHardRules; avoid scoring duplicate.
        pass
    # Emit an explicit zero-point factor for a verified Passkey success so the
    # authentication category remains visible in the audit breakdown.
    if context.get("fido_verified") is True and effective["rules"]["AUTH_001"]["enabled"] and not hard_block:
        factors.append(_rule_factor("AUTH_001", points=0, evidence={"fido_verified": True}, metadata={"source": "webauthn_verifier", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "authentication"}))

    allowed_ai_signals = {
        key: context[key]
        for key in ("known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high", "login_frequency_unusual", "login_hour_unusual", "active_session_count")
        if context.get(key) is not None
    }
    ai_evidence_ids = {f"signal_{name}" for name in allowed_ai_signals}
    ai_enabled = bool(effective["ai_enabled"] and effective["rules"]["AI_ANOMALY"]["enabled"])
    ai_status = "DISABLED" if not ai_enabled or hard_block else "UNAVAILABLE"
    ai_result: GeminiAnomalyResult | None = None
    ai_error: str | None = None
    if ai_enabled and ai_analyzer is not None and not hard_block:
        try:
            ai_result = ai_analyzer(allowed_ai_signals, int(effective["ai_max_points"]))
            point_ranges = {"NORMAL": {0}, "LOW": {1}, "MEDIUM": {2, 3}, "HIGH": {4, 5}}
            if (
                ai_result.anomaly_level not in point_ranges
                or isinstance(ai_result.risk_points, bool)
                or not isinstance(ai_result.risk_points, int)
                or (ai_result.anomaly_detected is None and ai_result.risk_points not in point_ranges.get(ai_result.anomaly_level, set()))
                or (ai_result.anomaly_detected is not None and ai_result.risk_points != 0)
                or ai_result.risk_points > int(effective["ai_max_points"])
                or not math_is_unit_interval(ai_result.confidence)
                or ai_result.confidence < float(effective["ai_min_confidence"])
                or not isinstance(ai_result.signals, (list, tuple))
                or any(signal not in allowed_ai_signals for signal in ai_result.signals)
                or ai_result.anomaly_detected is not None and not isinstance(ai_result.anomaly_detected, bool)
                or any(evidence_id not in ai_evidence_ids for evidence_id in ai_result.supporting_evidence_ids)
                or not isinstance(ai_result.reasoning, str)
                or not ai_result.reasoning.strip()
                or len(ai_result.reasoning) > 500
                or ai_result.recommendation not in {"MONITOR", "NONE"}
            ):
                raise ValueError("AI anomaly result failed server-side validation")
            ai_status = "SUCCESS"
            if ai_result.risk_points and effective["ai_score_enabled"]:
                factors.append(_rule_factor(
                    "AI_ANOMALY",
                    points=ai_result.risk_points,
                    evidence={"anomaly_level": ai_result.anomaly_level, "confidence": ai_result.confidence, "signals": list(ai_result.signals)},
                    reason=ai_result.reasoning,
                    metadata={"source": f"gemini:{effective['version']}", "status": "AVAILABLE", "confidence": ai_result.confidence, "independence_key": "ai_advisory"},
                ))
            elif ai_result.risk_points:
                factors.append({**_rule_factor("AI_ANOMALY", points=ai_result.risk_points, evidence={"anomaly_level": ai_result.anomaly_level, "confidence": ai_result.confidence, "signals": list(ai_result.signals)}, reason=ai_result.reasoning, metadata={"source": f"gemini:{effective['version']}", "status": "AVAILABLE", "confidence": ai_result.confidence, "independence_key": "ai_advisory"}), "suppressed_reason": "AI_ADVISORY_ONLY"})
        except Exception as exc:  # AI is advisory; rule scoring continues safely.
            ai_status = getattr(exc, "status", "INVALID" if isinstance(exc, ValueError) else ai_status_on_error)
            ai_error = getattr(exc, "error_code", "AI_ANALYSIS_UNAVAILABLE")

    factors = applyCorrelationRules(context, factors)
    categories = aggregateCategoryScores(factors, effective)
    score_max = sum(CATEGORY_CAPS[name] for name in CATEGORY_CAPS if name not in {"AUTHENTICATION", "AI_ANOMALY"})
    score = calculateFinalRiskScore(categories, hard_block)
    factor_list = [factor for category in categories for factor in category["factors"]]
    independent_keys = {
        str(factor["independence_key"])
        for factor in factor_list
        if factor.get("applied") and factor.get("confidence") is not None
        and float(factor["confidence"]) >= 0.8 and factor.get("independence_key")
    }
    level, decision = evaluateDecisionPolicy(score, effective, hard_block, len(independent_keys))
    mode = effective["engine_mode"]
    effective_decision = "BLOCK" if hard_block else ("ALLOW" if mode == "OBSERVE" or decision == "MONITOR" else decision)
    if hard_block:
        reasons = [factor["reason"] for factor in hard_factors]
    else:
        reasons = [factor["reason"] for factor in factor_list if factor["points"] > 0]
    explanation = "; ".join(reasons) if reasons else "No configured risk rule was triggered by available signals."
    if ai_result is not None and ai_result.reasoning.strip():
        explanation = f"{explanation} Gemini: {ai_result.reasoning.strip()}"
    return {
        "score": score,
        "score_max": score_max,
        "level": level,
        "decision": decision,
        "recommended_action": decision,
        "effective_decision": effective_decision,
        "actual_action": effective_decision,
        "engine_mode": mode,
        "decision_reason": "SECURITY_GATE" if hard_block else ("OBSERVE_ONLY" if mode == "OBSERVE" else "RISK_POLICY"),
        "requires_step_up": decision == "STEP_UP",
        "hard_block": hard_block,
        "hard_block_reasons": [factor["reason"] for factor in hard_factors],
        "categories": categories,
        "category_scores": {item["category"].lower(): {"score": item["score"], "max": item["max_score"], "status": item["status"]} for item in categories},
        "factors": factor_list,
        "ai_status": ai_status,
        "ai_points": next((factor["points"] for factor in factor_list if factor["category"] == "AI_ANOMALY"), 0),
        "ai_suggested_points": 0,
        "ai_anomaly_detected": ai_result.anomaly_detected if ai_result else None,
        "ai_severity": ai_result.anomaly_level if ai_result else None,
        "ai_supporting_evidence_ids": list(ai_result.supporting_evidence_ids) if ai_result else [],
        "ai_explanation": ai_result.reasoning if ai_result else None,
        "ai_score_enabled": effective["ai_score_enabled"],
        "ai_max_points": effective["ai_max_points"],
        "ai_confidence": ai_result.confidence if ai_result else None,
        "ai_reasoning": ai_result.reasoning if ai_result else None,
        "ai_signals": list(ai_result.signals) if ai_result else [],
        "ai_recommendation": ai_result.recommendation if ai_result else None,
        "ai_error": ai_error,
        "explanation": explanation,
        "config_version": effective["version"],
        "evaluated_at": evaluated_at,
        "signals": allowed_ai_signals,
        "evidence_coverage": context.get("_coverage", {}),
        "evidence_coverage_details": context.get("_coverage_details", {}),
        "telemetry": {"geoip": context.get("geoip_evidence"), "network": context.get("network_evidence")},
        "location_evidence": context.get("_location_evidence"),
        "high_confidence_independent_signal_count": len(independent_keys),
    }


def risk_v2_api_result(result: dict[str, Any]) -> dict[str, Any]:
    """Return a detached JSON-safe response/persistence snapshot."""
    return deepcopy(result)


def math_is_unit_interval(value: Any) -> bool:
    return not isinstance(value, bool) and isinstance(value, (int, float)) and 0 <= value <= 1
