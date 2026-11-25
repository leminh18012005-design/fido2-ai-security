"""Deterministic, auditable hybrid login risk scoring.

Only observed signals are evaluated. ``None`` always means unknown and does not
trigger a rule. Gemini is deliberately an optional, capped anomaly contribution.
"""

from __future__ import annotations

from copy import deepcopy
from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Any, Callable


CATEGORY_CAPS = {
    "AUTHENTICATION": 20,
    "DEVICE": 20,
    "NETWORK": 20,
    "LOCATION": 15,
    "BEHAVIOR": 15,
    "SESSION": 5,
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
    "DEVICE_002": {"category": "DEVICE", "description": "New or unrecognized device", "points": 10},
    "DEVICE_003": {"category": "DEVICE", "description": "Small device fingerprint change", "points": 3},
    "DEVICE_004": {"category": "DEVICE", "description": "Significant device fingerprint change", "points": 10},
    "DEVICE_005": {"category": "DEVICE", "description": "Device abuse history confirmed", "points": 20},
    "DEVICE_006": {"category": "DEVICE", "description": "Device is on an authenticated blacklist", "points": 0, "hard_block": True},
    "NETWORK_001": {"category": "NETWORK", "description": "Previously observed IP", "points": 0},
    "NETWORK_002": {"category": "NETWORK", "description": "New IP compared with recorded device history", "points": 5},
    "NETWORK_003": {"category": "NETWORK", "description": "VPN/proxy signal from an integrated provider", "points": 5},
    "NETWORK_004": {"category": "NETWORK", "description": "Bad IP reputation from an integrated provider", "points": 15},
    "NETWORK_005": {"category": "NETWORK", "description": "Threat intelligence confirms dangerous IP", "points": 20},
    "NETWORK_006": {"category": "NETWORK", "description": "High failed-login velocity for IP/subnet", "points": 10},
    "LOCATION_001": {"category": "LOCATION", "description": "Previously observed location", "points": 0},
    "LOCATION_002": {"category": "LOCATION", "description": "New location from verified location telemetry", "points": 5},
    "LOCATION_003": {"category": "LOCATION", "description": "New country from verified location telemetry", "points": 10},
    "LOCATION_004": {"category": "LOCATION", "description": "Verified impossible travel", "points": 15},
    "BEHAVIOR_001": {"category": "BEHAVIOR", "description": "Login behavior within observed norm", "points": 0},
    "BEHAVIOR_002": {"category": "BEHAVIOR", "description": "Unusual login frequency", "points": 5},
    "BEHAVIOR_003": {"category": "BEHAVIOR", "description": "3–5 failed attempts in the configured window", "points": 8},
    "BEHAVIOR_004": {"category": "BEHAVIOR", "description": "6–10 failed attempts in the configured window", "points": 12},
    "BEHAVIOR_005": {"category": "BEHAVIOR", "description": "More than 10 failed attempts in the configured window", "points": 15},
    "SESSION_001": {"category": "SESSION", "description": "Session context appears normal", "points": 0},
    "SESSION_002": {"category": "SESSION", "description": "Unusual session context", "points": 2},
    "SESSION_003": {"category": "SESSION", "description": "Session replay is confirmed", "points": 5, "hard_block": True},
    "SESSION_004": {"category": "SESSION", "description": "Token/session tampering is confirmed", "points": 0, "hard_block": True},
    "AI_ANOMALY": {"category": "AI_ANOMALY", "description": "Gemini anomaly contribution", "points": 0},
}

DEFAULT_RISK_ENGINE_V2_CONFIG: dict[str, Any] = {
    "version": "risk-v2.0.0",
    "enabled": True,
    "ai_enabled": True,
    "ai_max_points": 5,
    "ai_timeout_seconds": 4,
    "ai_min_confidence": 0.35,
    "velocity_window_seconds": 600,
    "network_failed_threshold": 5,
    "category_caps": deepcopy(CATEGORY_CAPS),
    "thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 69},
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
    for key in ("version", "enabled", "ai_enabled", "ai_max_points", "ai_timeout_seconds", "ai_min_confidence", "velocity_window_seconds", "network_failed_threshold"):
        if key in config:
            merged[key] = config[key]
    for key in ("category_caps", "thresholds", "rules"):
        if key in config:
            if not isinstance(config[key], dict):
                raise ValueError(f"{key} must be an object")
            merged[key].update(config[key])
    unknown_top_level = set(config) - {
        "version", "enabled", "ai_enabled", "ai_max_points", "ai_timeout_seconds",
        "ai_min_confidence", "velocity_window_seconds", "network_failed_threshold",
        "category_caps", "thresholds", "rules",
    }
    if unknown_top_level:
        raise ValueError(f"Unknown Risk Engine V2 config keys: {', '.join(sorted(unknown_top_level))}")
    if not isinstance(merged["version"], str) or not merged["version"].strip() or len(merged["version"]) > 40:
        raise ValueError("version must be a non-empty string of at most 40 characters")
    for name in ("enabled", "ai_enabled"):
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
    unknown_thresholds = set(merged["thresholds"]) - {"allow_max", "monitor_max", "step_up_max"}
    if unknown_thresholds:
        raise ValueError(f"Unknown risk thresholds: {', '.join(sorted(unknown_thresholds))}")
    for category, default_cap in CATEGORY_CAPS.items():
        cap = merged["category_caps"].get(category)
        if isinstance(cap, bool) or not isinstance(cap, int) or not 0 <= cap <= default_cap:
            raise ValueError(f"category_caps.{category} must be between 0 and {default_cap}")
    threshold_values = merged["thresholds"]
    names = ("allow_max", "monitor_max", "step_up_max")
    if any(isinstance(threshold_values.get(name), bool) or not isinstance(threshold_values.get(name), int) for name in names):
        raise ValueError("all risk thresholds must be integers")
    allow_max, monitor_max, step_up_max = (threshold_values[name] for name in names)
    if not (0 <= allow_max < monitor_max < step_up_max < 100):
        raise ValueError("thresholds must satisfy 0 <= allow_max < monitor_max < step_up_max < 100")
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


def _rule_factor(rule_id: str, *, points: int | None = None, evidence: dict[str, Any] | None = None, reason: str | None = None) -> dict[str, Any]:
    definition = RULE_CATALOG[rule_id]
    configured = int(points if points is not None else DEFAULT_RISK_ENGINE_V2_CONFIG["rules"][rule_id]["points"])
    return {
        "rule_id": rule_id,
        "category": definition["category"],
        "points": configured,
        "configured_points": configured,
        "max_points": CATEGORY_CAPS[definition["category"]],
        "triggered": True,
        "reason": reason or definition["description"],
        "evidence": evidence or {},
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
    return [
        _rule_factor(rule_id, evidence={"verified_signal": True}, reason=reason)
        for rule_id, (triggered, reason) in checks.items()
        if triggered and config["rules"][rule_id]["enabled"]
    ]


def applyCorrelationRules(context: dict[str, Any], factors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Remove mutually exclusive or redundant factors before category capping."""
    out = list(factors)
    ids = {factor["rule_id"] for factor in out}
    if "LOCATION_004" in ids:
        out = [factor for factor in out if factor["rule_id"] not in {"LOCATION_002", "LOCATION_003"}]
    if "DEVICE_002" in ids:
        out = [factor for factor in out if factor["rule_id"] not in {"DEVICE_003", "DEVICE_004"}]
    # AI summarizes the same normalized context and is tightly capped to five points.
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
            actual = min(int(factor["configured_points"]), remaining)
            remaining -= actual
            awarded.append({**factor, "points": actual})
        categories.append({"category": category, "score": cap - remaining, "max_score": cap, "factors": awarded})
    return categories


def calculateFinalRiskScore(categories: list[dict[str, Any]], hard_block: bool) -> int:
    if hard_block:
        return 100
    return min(100, sum(int(category["score"]) for category in categories))


def evaluateDecisionPolicy(score: int, config: dict[str, Any], hard_block: bool = False) -> tuple[str, str]:
    if hard_block or score > config["thresholds"]["step_up_max"]:
        return "CRITICAL", "BLOCK"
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
        ("LOCATION_001", "known_location", True, "Location was previously observed"),
        ("LOCATION_002", "known_location", False, "Verified telemetry indicates a new location"),
        ("LOCATION_003", "known_country", False, "Verified telemetry indicates a new country"),
        ("LOCATION_004", "impossible_travel_verified", True, "Impossible travel was verified from available history"),
        ("BEHAVIOR_002", "login_frequency_unusual", True, "Login frequency is outside the observed account norm"),
        ("SESSION_002", "session_context_unusual", True, "Session context is explicitly marked unusual"),
        ("SESSION_003", "session_replay_confirmed", True, "Session replay was explicitly confirmed"),
        ("SESSION_004", "session_tampering_confirmed", True, "Session/token tampering was explicitly confirmed"),
    ):
        if context.get(signal_key) == signal_value and effective["rules"][rule_id]["enabled"]:
            # Hard-rule factors are emitted by evaluateHardRules, not duplicated here.
            if RULE_CATALOG[rule_id].get("hard_block"):
                continue
            factors.append(_rule_factor(rule_id, points=effective["rules"][rule_id]["points"], evidence={signal_key: signal_value}, reason=reason))
    failed_count = context.get("failed_attempts_window")
    if isinstance(failed_count, int) and not isinstance(failed_count, bool) and failed_count >= 3:
        band = "BEHAVIOR_005" if failed_count > 10 else "BEHAVIOR_004" if failed_count >= 6 else "BEHAVIOR_003"
        if effective["rules"][band]["enabled"]:
            factors.append(_rule_factor(band, points=effective["rules"][band]["points"], evidence={"failed_attempts": failed_count, "window_seconds": effective["velocity_window_seconds"]}))
    if context.get("login_behavior_normal") is True and effective["rules"]["BEHAVIOR_001"]["enabled"]:
        factors.append(_rule_factor("BEHAVIOR_001", points=0, evidence={"login_behavior_normal": True}))
    if context.get("session_replay_confirmed") is True and effective["rules"]["SESSION_003"]["enabled"]:
        # Added by evaluateHardRules; avoid scoring duplicate.
        pass
    # Emit an explicit zero-point factor for a verified Passkey success so the
    # authentication category remains visible in the audit breakdown.
    if context.get("fido_verified") is True and effective["rules"]["AUTH_001"]["enabled"] and not hard_block:
        factors.append(_rule_factor("AUTH_001", points=0, evidence={"fido_verified": True}))

    allowed_ai_signals = {
        key: context[key]
        for key in ("known_device", "failed_attempts_window", "login_hour_utc", "challenge_duration_seconds", "known_ip", "ip_failed_velocity_high", "login_frequency_unusual")
        if context.get(key) is not None
    }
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
                or ai_result.risk_points not in point_ranges.get(ai_result.anomaly_level, set())
                or ai_result.risk_points > int(effective["ai_max_points"])
                or not math_is_unit_interval(ai_result.confidence)
                or ai_result.confidence < float(effective["ai_min_confidence"])
                or not isinstance(ai_result.signals, (list, tuple))
                or any(signal not in allowed_ai_signals for signal in ai_result.signals)
                or not isinstance(ai_result.reasoning, str)
                or not ai_result.reasoning.strip()
                or len(ai_result.reasoning) > 500
                or ai_result.recommendation not in {"MONITOR", "NONE"}
            ):
                raise ValueError("AI anomaly result failed server-side validation")
            ai_status = "SUCCESS"
            if ai_result.risk_points:
                factors.append(_rule_factor(
                    "AI_ANOMALY",
                    points=ai_result.risk_points,
                    evidence={"anomaly_level": ai_result.anomaly_level, "confidence": ai_result.confidence, "signals": list(ai_result.signals)},
                    reason=ai_result.reasoning,
                ))
        except Exception as exc:  # AI is advisory; rule scoring continues safely.
            ai_status = getattr(exc, "status", "INVALID" if isinstance(exc, ValueError) else ai_status_on_error)
            ai_error = getattr(exc, "error_code", "AI_ANALYSIS_UNAVAILABLE")

    factors = applyCorrelationRules(context, factors)
    categories = aggregateCategoryScores(factors, effective)
    score = calculateFinalRiskScore(categories, hard_block)
    level, decision = evaluateDecisionPolicy(score, effective, hard_block)
    factor_list = [factor for category in categories for factor in category["factors"]]
    if hard_block:
        reasons = [factor["reason"] for factor in hard_factors]
    else:
        reasons = [factor["reason"] for factor in factor_list if factor["points"] > 0]
    explanation = "; ".join(reasons) if reasons else "No configured risk rule was triggered by available signals."
    if ai_result is not None and ai_result.reasoning.strip():
        explanation = f"{explanation} Gemini: {ai_result.reasoning.strip()}"
    return {
        "score": score,
        "level": level,
        "decision": decision,
        "requires_step_up": decision == "STEP_UP",
        "hard_block": hard_block,
        "hard_block_reasons": [factor["reason"] for factor in hard_factors],
        "categories": categories,
        "category_scores": {item["category"].lower(): {"score": item["score"], "max": item["max_score"]} for item in categories},
        "factors": factor_list,
        "ai_status": ai_status,
        "ai_points": next((factor["points"] for factor in factor_list if factor["category"] == "AI_ANOMALY"), 0),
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
    }


def risk_v2_api_result(result: dict[str, Any]) -> dict[str, Any]:
    """Return a detached JSON-safe response/persistence snapshot."""
    return deepcopy(result)


def math_is_unit_interval(value: Any) -> bool:
    return not isinstance(value, bool) and isinstance(value, (int, float)) and 0 <= value <= 1
