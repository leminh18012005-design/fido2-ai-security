"""Fixed Risk Engine V4.1 rules and decision bands.

Only observed signals are evaluated. ``None`` always means unknown and does not
trigger a rule. Gemini is used only to explain an already-persisted result.
"""

from __future__ import annotations

from copy import deepcopy
from datetime import datetime, timezone
import hashlib
import json
from typing import Any

from app.risk_constants import RISK_CATEGORY_CAPS, RISK_FIXED_RULE_IDS, RISK_POLICY_VERSION, RISK_RULE_POINTS, RISK_SCORE_CATEGORIES, RISK_SCORE_MAX, RISK_THRESHOLDS


CATEGORY_CAPS = RISK_CATEGORY_CAPS

RULE_CATALOG: dict[str, dict[str, Any]] = {
    "AUTH_001": {"category": "AUTHENTICATION", "description": "FIDO/Passkey verification succeeded", "points": 0},
    "AUTH_002": {"category": "AUTHENTICATION", "description": "FIDO signature verification failed", "points": 0, "hard_block": True},
    "AUTH_003": {"category": "AUTHENTICATION", "description": "FIDO challenge expired", "points": 0, "hard_block": True},
    "AUTH_004": {"category": "AUTHENTICATION", "description": "FIDO challenge replay detected", "points": 0, "hard_block": True},
    "AUTH_005": {"category": "AUTHENTICATION", "description": "Credential does not exist", "points": 0, "hard_block": True},
    "AUTH_006": {"category": "AUTHENTICATION", "description": "Credential revoked", "points": 0, "hard_block": True},
    "AUTH_007": {"category": "AUTHENTICATION", "description": "Account disabled or locked", "points": 0, "hard_block": True},
    "HR_IP_BLACKLIST_NEW_LOCATION": {"category": "AUTHENTICATION", "description": "Deprecated combined blacklist/location rule", "points": 0, "deprecated": True},
    "DEVICE_001": {"category": "DEVICE", "description": "Recognized device", "points": 0},
    "DEVICE_002": {"category": "DEVICE", "description": "New or unrecognized browser fingerprint", "points": RISK_RULE_POINTS["DEVICE_NEW"]},
    "DEVICE_003": {"category": "DEVICE", "description": "Small device fingerprint change", "points": 0},
    "DEVICE_004": {"category": "DEVICE", "description": "Significant device fingerprint change / unfamiliar browser or OS", "points": RISK_RULE_POINTS["DEVICE_UNFAMILIAR_BROWSER_OS"]},
    "DEVICE_005": {"category": "DEVICE", "description": "Device abuse history confirmed", "points": 0},
    "DEVICE_006": {"category": "DEVICE", "description": "Deprecated device blacklist rule; not used in V4", "points": 0, "deprecated": True},
    "NETWORK_001": {"category": "NETWORK", "description": "Previously observed IP", "points": 0},
    "NETWORK_002": {"category": "NETWORK", "description": "New IP compared with recorded account history", "points": RISK_RULE_POINTS["NETWORK_NEW_IP"]},
    "NETWORK_003": {"category": "NETWORK", "description": "VPN/proxy or datacenter signal from an integrated provider", "points": RISK_RULE_POINTS["NETWORK_VPN_DATACENTER"]},
    "NETWORK_004": {"category": "NETWORK", "description": "Bad IP reputation from an integrated provider", "points": 0},
    "NETWORK_005": {"category": "NETWORK", "description": "Threat intelligence confirms dangerous IP or Tor", "points": RISK_RULE_POINTS["NETWORK_TOR"]},
    "NETWORK_006": {"category": "NETWORK", "description": "High failed-login velocity from the same IP in the configured window", "points": RISK_RULE_POINTS["NETWORK_FAILED_IP_VELOCITY"]},
    "LOCATION_KNOWN": {"category": "LOCATION", "description": "Previously trusted binary location match", "points": 0},
    "LOCATION_NEW": {"category": "LOCATION", "description": "New binary location compared with trusted history", "points": RISK_RULE_POINTS["LOCATION_NEW"]},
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
    "BEHAVIOR_002": {"category": "BEHAVIOR", "description": "Unusual login frequency", "points": RISK_RULE_POINTS["BEHAVIOR_UNUSUAL_FREQUENCY"]},
    "BEHAVIOR_003": {"category": "BEHAVIOR", "description": "At least 3 failed attempts in the configured window", "points": RISK_RULE_POINTS["BEHAVIOR_FAILED_ATTEMPTS"]},
    "BEHAVIOR_004": {"category": "BEHAVIOR", "description": "At least 3 failed attempts in the configured window", "points": RISK_RULE_POINTS["BEHAVIOR_FAILED_ATTEMPTS"]},
    "BEHAVIOR_005": {"category": "BEHAVIOR", "description": "At least 3 failed attempts in the configured window", "points": RISK_RULE_POINTS["BEHAVIOR_FAILED_ATTEMPTS"]},
    "BEHAVIOR_006": {"category": "BEHAVIOR", "description": "Login hour is outside the established personal pattern", "points": RISK_RULE_POINTS["BEHAVIOR_UNUSUAL_HOUR"]},
    "BEHAVIOR_007": {"category": "BEHAVIOR", "description": "Multiple accounts had recent failed login attempts from the same IP", "points": RISK_RULE_POINTS["BEHAVIOR_MULTI_ACCOUNT_IP"]},
    "NETWORK_008": {"category": "NETWORK", "description": "Multiple distinct accounts attempted logins from the same IP", "points": RISK_RULE_POINTS["NETWORK_MULTI_ACCOUNT_IP"]},
    "DEVICE_007": {"category": "DEVICE", "description": "Bot or automation signal detected", "points": RISK_RULE_POINTS["DEVICE_BOT"]},
    "NETWORK_007": {"category": "NETWORK", "description": "IP is on a confirmed blacklist", "points": RISK_RULE_POINTS["NETWORK_BLACKLIST"], "hard_block": True},
    "ACCOUNT_001": {"category": "ACCOUNT", "description": "Credential leak indicator (reference signal)", "points": RISK_RULE_POINTS["ACCOUNT_CREDENTIAL_LEAKED"]},
    "ACCOUNT_002": {"category": "ACCOUNT", "description": "Account was recently recovered", "points": RISK_RULE_POINTS["ACCOUNT_RECENTLY_RECOVERED"]},
    "SESSION_001": {"category": "SESSION", "description": "Session context appears normal", "points": 0},
    "SESSION_002": {"category": "SESSION", "description": "Deprecated session scoring rule; not scored in V4", "points": 0, "deprecated": True},
    "SESSION_003": {"category": "SESSION", "description": "Deprecated session replay rule; handled outside V4 scoring", "points": 0, "deprecated": True},
    "SESSION_004": {"category": "SESSION", "description": "Deprecated session tampering rule; handled outside V4 scoring", "points": 0, "deprecated": True},
    "AI_ANOMALY": {"category": "AI_ANOMALY", "description": "Gemini anomaly contribution", "points": 0},
}
for _fixed_rule_id in RISK_FIXED_RULE_IDS:
    RULE_CATALOG[_fixed_rule_id]["fixed"] = True

DEFAULT_RISK_ENGINE_V2_CONFIG: dict[str, Any] = {
    "version": RISK_POLICY_VERSION,
    "enabled": True,
    "ai_enabled": True,
    "ai_score_enabled": True,
    "ai_max_points": RISK_SCORE_MAX,
    "ai_timeout_seconds": 8,
    "ai_min_confidence": 0.35,
    "velocity_window_seconds": 600,
    "network_failed_threshold": 5,
    "engine_mode": "OBSERVE",
    "category_caps": deepcopy(CATEGORY_CAPS),
    "thresholds": deepcopy(RISK_THRESHOLDS),
    "block_min_independent_signals": 2,
    "rules": {
        rule_id: {"enabled": True, "points": int(rule["points"])}
        for rule_id, rule in RULE_CATALOG.items()
    },
}


def validate_risk_config(config: dict[str, Any]) -> dict[str, Any]:
    """Merge a partial config into defaults and reject unsafe/incoherent values."""
    if not isinstance(config, dict):
        raise ValueError("Risk Engine V4 config must be an object")
    merged = deepcopy(DEFAULT_RISK_ENGINE_V2_CONFIG)
    # Preserve rule enablement while migrating old policies in memory.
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
        merged["version"] = RISK_POLICY_VERSION
        merged["category_caps"] = deepcopy(CATEGORY_CAPS)
        merged["thresholds"] = deepcopy(DEFAULT_RISK_ENGINE_V2_CONFIG["thresholds"])
        merged["engine_mode"] = "OBSERVE"
        merged["ai_enabled"] = True
        merged["ai_score_enabled"] = True
        merged["ai_max_points"] = RISK_SCORE_MAX
        merged["block_min_independent_signals"] = 2
        for rule_id, defaults in DEFAULT_RISK_ENGINE_V2_CONFIG["rules"].items():
            old = (config.get("rules") or {}).get(rule_id, {})
            # Preserve rule switches while clamping to the current fixed category ceiling.
            merged["rules"][rule_id] = {
                "enabled": old.get("enabled", defaults["enabled"]),
                "points": int(defaults["points"]),
            }
    # V4 scoring caps, rule weights, and decision bands are fixed; retain only
    # explicit enable/disable switches for non-hard-block rules.
    merged["category_caps"] = deepcopy(CATEGORY_CAPS)
    merged["thresholds"] = deepcopy(RISK_THRESHOLDS)
    merged["version"] = RISK_POLICY_VERSION
    merged["ai_enabled"] = True
    merged["ai_score_enabled"] = True
    merged["ai_max_points"] = RISK_SCORE_MAX
    merged["engine_mode"] = "OBSERVE"
    unknown_top_level = set(config) - {
        "version", "enabled", "ai_enabled", "ai_score_enabled", "ai_max_points", "ai_timeout_seconds",
        "ai_min_confidence", "velocity_window_seconds", "network_failed_threshold", "engine_mode", "block_min_independent_signals",
        "category_caps", "thresholds", "rules",
    }
    if unknown_top_level:
        raise ValueError(f"Unknown Risk Engine V4 config keys: {', '.join(sorted(unknown_top_level))}")
    if not isinstance(merged["version"], str) or not merged["version"].strip() or len(merged["version"]) > 40:
        raise ValueError("version must be a non-empty string of at most 40 characters")
    for name in ("enabled", "ai_enabled", "ai_score_enabled"):
        if not isinstance(merged[name], bool):
            raise ValueError(f"{name} must be boolean")
    if not merged["enabled"]:
        raise ValueError("Risk Engine V4 must remain enabled as the server-side decision source")
    for name, low, high in (("ai_max_points", 0, RISK_SCORE_MAX), ("ai_timeout_seconds", 1, 10), ("velocity_window_seconds", 60, 86400), ("network_failed_threshold", 1, 1000)):
        value = merged[name]
        if isinstance(value, bool) or not isinstance(value, int) or not low <= value <= high:
            raise ValueError(f"{name} must be an integer between {low} and {high}")
    confidence = merged["ai_min_confidence"]
    if isinstance(confidence, bool) or not isinstance(confidence, (int, float)) or not 0 <= confidence <= 1:
        raise ValueError("ai_min_confidence must be between 0 and 1")
    unknown_categories = set(merged["category_caps"]) - set(CATEGORY_CAPS)
    if unknown_categories:
        raise ValueError(f"Unknown risk categories: {', '.join(sorted(unknown_categories))}")
    unknown_thresholds = set(merged["thresholds"]) - set(RISK_THRESHOLDS)
    if unknown_thresholds:
        raise ValueError(f"Unknown risk thresholds: {', '.join(sorted(unknown_thresholds))}")
    for category, default_cap in CATEGORY_CAPS.items():
        cap = merged["category_caps"].get(category)
        if isinstance(cap, bool) or not isinstance(cap, int) or not 0 <= cap <= default_cap:
            raise ValueError(f"category_caps.{category} must be between 0 and {default_cap}")
    if merged["category_caps"]["LOCATION"] != RISK_CATEGORY_CAPS["LOCATION"]:
        raise ValueError(f"LOCATION category cap is fixed at {RISK_CATEGORY_CAPS['LOCATION']} points")
    if merged["category_caps"]["AUTHENTICATION"] != 0:
        raise ValueError("Authentication is handled by Security Gate and must have a zero-point cap")
    if sum(merged["category_caps"][name] for name in RISK_SCORE_CATEGORIES) != RISK_SCORE_MAX:
        raise ValueError(f"scored category caps must total {RISK_SCORE_MAX} points")
    if merged["engine_mode"] not in {"OBSERVE", "ENFORCE"}:
        raise ValueError("engine_mode must be OBSERVE or ENFORCE")
    independent_count = merged["block_min_independent_signals"]
    if isinstance(independent_count, bool) or not isinstance(independent_count, int) or not 1 <= independent_count <= 6:
        raise ValueError("block_min_independent_signals must be between 1 and 6")
    threshold_values = merged["thresholds"]
    names = tuple(RISK_THRESHOLDS)
    if any(isinstance(threshold_values.get(name), bool) or not isinstance(threshold_values.get(name), int) for name in names):
        raise ValueError("all risk thresholds must be integers")
    allow_max, step_up_max, block_min = (threshold_values[name] for name in names)
    expected_thresholds = (RISK_THRESHOLDS["allow_max"], RISK_THRESHOLDS["step_up_max"], RISK_THRESHOLDS["block_min"])
    if (allow_max, step_up_max, block_min) != expected_thresholds:
        raise ValueError(f"thresholds are fixed at 0-29 ALLOW, 30-64 STEP_UP, and 65-{RISK_SCORE_MAX} BLOCK")
    for rule_id, rule_default in RULE_CATALOG.items():
        entry = merged["rules"].get(rule_id, {"enabled": True, "points": int(rule_default["points"])})
        if not isinstance(entry, dict) or not isinstance(entry.get("enabled", True), bool):
            raise ValueError(f"rules.{rule_id} must include a boolean enabled flag")
        if rule_default.get("hard_block") and entry.get("enabled", True) is not True:
            raise ValueError(f"Hard-block rule {rule_id} cannot be disabled")
        # The V4 catalog is authoritative: API clients cannot change a rule's
        # fixed weight by submitting a custom config.
        merged["rules"][rule_id] = {
            "enabled": True if rule_id in RISK_FIXED_RULE_IDS else entry.get("enabled", True),
            "points": int(rule_default["points"]),
        }
        if rule_default.get("deprecated"):
            merged["rules"][rule_id] = {"enabled": False, "points": 0}
    for rule_id, points in {
        "LOCATION_KNOWN": 0, "LOCATION_NEW": RISK_RULE_POINTS["LOCATION_NEW"], "LOCATION_FIRST_LOGIN": 0,
        "LOCATION_UNKNOWN": 0, "LOCATION_UNAVAILABLE": 0, "LOCATION_ERROR": 0,
    }.items():
        merged["rules"][rule_id] = {"enabled": True, "points": points}
    unknown_rules = set(merged["rules"]) - set(RULE_CATALOG)
    if unknown_rules:
        raise ValueError(f"Unknown risk rule IDs: {', '.join(sorted(unknown_rules))}")
    return merged


def effective_risk_config(config: dict[str, Any] | None) -> dict[str, Any]:
    """Validate and normalize the V4 policy while preserving the v2 API shape."""
    return validate_risk_config(config or {})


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
        "NETWORK_007": (
            context.get("ip_blacklisted") is True and context.get("location_rule_id") == "LOCATION_NEW",
            "Confirmed blacklisted IP and new location; hard block",
        ),
    }
    evidence_meta = context.get("_evidence", {})
    return [
        _rule_factor(rule_id, evidence={"verified_signal": True}, reason=reason, metadata=evidence_meta.get(rule_id, {"source": "server_authentication", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "security_gate"}))
        for rule_id, (triggered, reason) in checks.items()
        if triggered and (rule_id not in config["rules"] or config["rules"][rule_id]["enabled"])
    ]


def applyCorrelationRules(context: dict[str, Any], factors: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Preserve triggered V4 evidence; category caps handle accumulated points."""
    return [dict(factor) for factor in factors]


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
    # Group scores are capped during aggregation; enforce the overall ceiling too.
    return min(RISK_SCORE_MAX, sum(int(category["score"]) for category in categories))


def evaluateDecisionPolicy(
    score: int,
    config: dict[str, Any],
    hard_block: bool = False,
    independent_high_confidence_signals: int = 0,
) -> tuple[str, str]:
    if hard_block:
        return "CRITICAL", "BLOCK"
    if score >= config["thresholds"]["block_min"]:
        return "CRITICAL", "BLOCK"
    if score > RISK_THRESHOLDS["allow_max"]:
        return "HIGH", "STEP_UP"
    return "LOW", "ALLOW"


def build_gemini_risk_evaluation(
    context: dict[str, Any],
    ai_result: dict[str, Any],
    *,
    config: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Shape a validated Gemini score for persistence without re-scoring it."""
    effective = validate_risk_config(config or {})
    if not effective["enabled"]:
        raise ValueError("Risk Engine V4 is disabled; refusing to bypass server-side risk policy")

    score = int(ai_result["score"])
    group_scores = ai_result["group_scores"]
    recommended_action = str(ai_result["suggested_action"])
    hard_factors = evaluateHardRules(context, effective)
    hard_block = bool(hard_factors)
    evidence_ids = dict(zip(ai_result["triggered_rule_codes"], ai_result["supporting_evidence_ids"]))
    remaining = {name: RISK_CATEGORY_CAPS[name] for name in RISK_SCORE_CATEGORIES}
    factors_by_category: dict[str, list[dict[str, Any]]] = {name: [] for name in CATEGORY_CAPS}

    for rule_id in ai_result["triggered_rule_codes"]:
        definition = RULE_CATALOG[rule_id]
        category = str(definition["category"])
        evidence_id = evidence_ids[rule_id]
        signal_key = evidence_id.removeprefix("signal_")
        points = int(definition["points"])
        applied_points = min(points, remaining.get(category, 0))
        if category in remaining:
            remaining[category] -= applied_points
        factor = _rule_factor(
            rule_id,
            points=points,
            evidence={signal_key: context.get(signal_key)},
            reason=str(definition["description"]),
            metadata=context.get("_evidence", {}).get(signal_key),
        )
        factor.update({
            "points": applied_points,
            "applied": applied_points > 0,
            "suppressed_reason": "CATEGORY_CAP_REACHED" if points > 0 and applied_points == 0 else None,
            "confidence": ai_result["confidence"],
        })
        factors_by_category[category].append(factor)

    for factor in hard_factors:
        category = str(factor["category"])
        if not any(item["rule_id"] == factor["rule_id"] for item in factors_by_category.get(category, [])):
            factors_by_category.setdefault(category, []).append(factor)

    coverage = context.get("_coverage", {})
    categories = [
        {
            "category": category,
            "score": group_scores.get(category, 0),
            "max_score": cap,
            "status": coverage.get(category, "UNKNOWN"),
            "factors": factors_by_category.get(category, []),
        }
        for category, cap in CATEGORY_CAPS.items()
    ]
    factor_list = [factor for category in categories for factor in category["factors"]]
    decision = "BLOCK" if hard_block else recommended_action
    level = (
        "CRITICAL" if hard_block or score >= RISK_THRESHOLDS["block_min"]
        else "HIGH" if score > RISK_THRESHOLDS["allow_max"]
        else "LOW"
    )
    mode = effective["engine_mode"]
    effective_decision = "BLOCK" if hard_block else (
        "ALLOW" if mode == "OBSERVE" else recommended_action
    )
    observed_signals = {
        key: context[key]
        for key in (
            "known_device", "known_browser", "fingerprint_change", "unfamiliar_browser_os",
            "bot_detected", "known_ip", "vpn_datacenter_detected", "tor_detected",
            "ip_blacklisted", "ip_failed_velocity_high", "multi_account_same_ip",
            "multi_account_failed_same_ip", "location_rule_id", "failed_attempts_window",
            "login_frequency_unusual", "passkey_logins_10m", "login_hour_utc", "login_hour_unusual",
            "behavior_baseline", "recently_recovered_sensitive_action", "credential_leaked",
            "challenge_duration_seconds", "active_session_count",
        )
        if context.get(key) is not None
    }
    independent_keys = {
        str(factor["independence_key"])
        for factor in factor_list
        if factor.get("applied") and factor.get("confidence") is not None
        and float(factor["confidence"]) >= 0.8 and factor.get("independence_key")
    }
    reason = str(ai_result["explanation"])
    return {
        "score": score,
        "score_max": RISK_SCORE_MAX,
        "level": level,
        "decision": decision,
        "recommended_action": recommended_action,
        "effective_decision": effective_decision,
        "actual_action": effective_decision,
        "engine_mode": mode,
        "decision_reason": "SECURITY_GATE" if hard_block else ("OBSERVE_ONLY" if mode == "OBSERVE" else "RISK_POLICY"),
        "score_available": True,
        "score_source": "GEMINI_AI",
        "requires_step_up": recommended_action == "STEP_UP",
        "hard_block": hard_block,
        "hard_block_reasons": [factor["reason"] for factor in hard_factors],
        "categories": categories,
        "category_scores": {
            item["category"].lower(): {
                "score": item["score"],
                "max": item["max_score"],
                "status": item["status"],
            }
            for item in categories
        },
        "factors": factor_list,
        "ai_status": "SUCCESS",
        "ai_points": score,
        "ai_suggested_points": score,
        "ai_score": score,
        "ai_suggested_score": score,
        "ai_suggested_group_scores": group_scores,
        "ai_suggested_rule_codes": ai_result["triggered_rule_codes"],
        "ai_suggested_action": recommended_action,
        "ai_score_source": "GEMINI_AI",
        "ai_anomaly_detected": score > RISK_THRESHOLDS["allow_max"],
        "ai_severity": level,
        "ai_supporting_evidence_ids": ai_result["supporting_evidence_ids"],
        "ai_explanation": reason,
        "ai_score_enabled": True,
        "ai_max_points": RISK_SCORE_MAX,
        "ai_confidence": ai_result["confidence"],
        "ai_reasoning": reason,
        "ai_signals": ai_result["triggered_rule_codes"],
        "ai_recommendation": recommended_action,
        "ai_error": None,
        "explanation": reason,
        "config_version": effective["version"],
        "evaluated_at": datetime.now(timezone.utc).isoformat(),
        "signals": observed_signals,
        "evidence_coverage": coverage,
        "evidence_coverage_details": context.get("_coverage_details", {}),
        "telemetry": {"geoip": context.get("geoip_evidence"), "network": context.get("network_evidence")},
        "location_evidence": context.get("_location_evidence"),
        "high_confidence_independent_signal_count": len(independent_keys),
    }


def evaluate_risk_v2(
    context: dict[str, Any],
    *,
    config: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Legacy deterministic evaluator retained for compatibility tests.

    Production login assessments use ``GeminiRiskScorer`` and
    ``build_gemini_risk_evaluation`` instead.
    """
    effective = validate_risk_config(config or {})
    if not effective["enabled"]:
        raise ValueError("Risk Engine V4 is disabled; refusing to silently bypass server-side risk policy")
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
        ("DEVICE_004", "unfamiliar_browser_os", True, "Browser or operating system is unfamiliar"),
        ("DEVICE_005", "device_abuse_history", True, "Prior abuse history is available for this device"),
        ("NETWORK_001", "known_ip", True, "IP was observed in prior account login history"),
        ("NETWORK_002", "known_ip", False, "IP differs from available prior account login history"),
        ("NETWORK_003", "vpn_datacenter_detected", True, "VPN or datacenter was reported by an integrated provider"),
        ("NETWORK_004", "ip_reputation_bad", True, "An integrated provider reported bad IP reputation"),
        ("NETWORK_005", "tor_detected", True, "IP was identified as a Tor exit node"),
        ("NETWORK_006", "ip_failed_velocity_high", True, "High IP/subnet failure velocity was observed"),
        ("NETWORK_007", "ip_blacklisted", True, "IP is on the configured blacklist"),
        ("DEVICE_007", "bot_detected", True, "A bot or automation signal was observed"),
        ("NETWORK_008", "multi_account_same_ip", True, "Multiple distinct accounts attempted logins from the same IP"),
        ("BEHAVIOR_007", "multi_account_failed_same_ip", True, "Multiple accounts had recent failed login attempts from the same IP"),
        ("ACCOUNT_001", "credential_leaked", True, "Credential leak signal is advisory account evidence"),
        ("ACCOUNT_002", "recently_recovered_sensitive_action", True, "Sensitive action followed recent account recovery"),
        ("BEHAVIOR_002", "login_frequency_unusual", True, "Login frequency is outside the observed account norm"),
        ("BEHAVIOR_006", "login_hour_unusual", True, "Login hour is outside the established personal pattern"),
        ("SESSION_002", "session_context_unusual", True, "Session context is explicitly marked unusual"),
    ):
        if rule_id == "DEVICE_002" and context.get("fingerprint_change") == "minor":
            # A version-only browser signature change is a lower-risk variant,
            # not an additional new-device event.
            continue
        if context.get(signal_key) == signal_value and effective["rules"][rule_id]["enabled"] and not any(factor["rule_id"] == rule_id for factor in factors):
            # Keep scoring-only evidence for hard-block-capable rules when the
            # separate hard-block condition did not trigger.
            if RULE_CATALOG[rule_id].get("hard_block") and any(
                factor["rule_id"] == rule_id for factor in factors
            ):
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
        band = "BEHAVIOR_003"
        if effective["rules"][band]["enabled"]:
            factors.append(_rule_factor(band, points=effective["rules"][band]["points"], evidence={"failed_attempts": failed_count, "window_seconds": effective["velocity_window_seconds"]}, metadata=context.get("_evidence", {}).get("failed_attempts_window")))
    if context.get("login_behavior_normal") is True and effective["rules"]["BEHAVIOR_001"]["enabled"]:
        factors.append(_rule_factor("BEHAVIOR_001", points=0, evidence={"login_behavior_normal": True}, metadata=context.get("_evidence", {}).get("login_behavior_normal")))
    # Emit an explicit zero-point factor for a verified Passkey success so the
    # authentication category remains visible in the audit breakdown.
    if context.get("fido_verified") is True and effective["rules"]["AUTH_001"]["enabled"] and not hard_block:
        factors.append(_rule_factor("AUTH_001", points=0, evidence={"fido_verified": True}, metadata={"source": "webauthn_verifier", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "authentication"}))

    observed_signals = {
        key: context[key]
        for key in (
            "known_device", "known_browser", "fingerprint_change", "unfamiliar_browser_os",
            "bot_detected", "known_ip", "vpn_datacenter_detected", "tor_detected",
            "ip_blacklisted", "ip_failed_velocity_high", "multi_account_same_ip",
            "multi_account_failed_same_ip",
            "location_rule_id", "failed_attempts_window", "login_frequency_unusual",
            "login_hour_utc", "login_hour_unusual", "behavior_baseline",
            "recently_recovered_sensitive_action", "credential_leaked",
            "challenge_duration_seconds", "active_session_count",
        )
        if context.get(key) is not None
    }
    factors = applyCorrelationRules(context, factors)
    categories = aggregateCategoryScores(factors, effective)
    score_max = sum(CATEGORY_CAPS[name] for name in RISK_SCORE_CATEGORIES)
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
        "score_available": True,
        "score_source": "FIXED_RULES",
        "requires_step_up": decision == "STEP_UP",
        "hard_block": hard_block,
        "hard_block_reasons": [factor["reason"] for factor in hard_factors],
        "categories": categories,
        "category_scores": {item["category"].lower(): {"score": item["score"], "max": item["max_score"], "status": item["status"]} for item in categories},
        "factors": factor_list,
        "ai_status": "PENDING_EXPLANATION",
        "ai_points": 0,
        "ai_suggested_points": 0,
        "ai_suggested_score": None,
        "ai_suggested_group_scores": {},
        "ai_suggested_rule_codes": [],
        "ai_suggested_action": None,
        "ai_score_source": "FIXED_RULES",
        "ai_anomaly_detected": None,
        "ai_severity": None,
        "ai_supporting_evidence_ids": [],
        "ai_explanation": None,
        "ai_score_enabled": False,
        "ai_max_points": 0,
        "ai_confidence": None,
        "ai_reasoning": None,
        "ai_signals": [],
        "ai_recommendation": None,
        "ai_error": None,
        "explanation": explanation,
        "config_version": effective["version"],
        "evaluated_at": evaluated_at,
        "signals": observed_signals,
        "evidence_coverage": context.get("_coverage", {}),
        "evidence_coverage_details": context.get("_coverage_details", {}),
        "telemetry": {"geoip": context.get("geoip_evidence"), "network": context.get("network_evidence")},
        "location_evidence": context.get("_location_evidence"),
        "high_confidence_independent_signal_count": len(independent_keys),
    }


def risk_v2_api_result(result: dict[str, Any]) -> dict[str, Any]:
    """Return a detached JSON-safe response/persistence snapshot."""
    return deepcopy(result)
