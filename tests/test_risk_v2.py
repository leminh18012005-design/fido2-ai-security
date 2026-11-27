from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

import pytest

from app.services.risk_v2 import CATEGORY_CAPS, GeminiAnomalyResult, calculateFinalRiskScore, evaluateDecisionPolicy, evaluate_risk_v2, validate_risk_config
from app.services.login_risk_v2 import _minor_user_agent_change


def ai(level="NORMAL", points=0, confidence=0.9, signals=()):
    return lambda _signals, _maximum: GeminiAnomalyResult(level, points, confidence, tuple(signals), "Observed supplied signals.", "NONE")


def by_id(result):
    return {factor["rule_id"]: factor for factor in result["factors"]}


def test_new_device_gets_device_rule_and_unknown_network_is_not_scored():
    result = evaluate_risk_v2({"known_device": False}, config={"ai_enabled": False})
    assert result["score"] == 10
    assert by_id(result)["DEVICE_002"]["points"] == 10
    assert result["category_scores"]["network"]["max"] == 25
    assert result["decision"] == "ALLOW"
    assert result["effective_decision"] == "ALLOW"


def test_missing_telemetry_is_unknown_and_adds_no_points():
    result = evaluate_risk_v2({}, config={"ai_enabled": False})
    assert result["score"] == 0
    assert result["factors"] == []


@pytest.mark.parametrize(("count", "rule", "points"), [(3, "BEHAVIOR_003", 5), (5, "BEHAVIOR_003", 5), (6, "BEHAVIOR_004", 12), (10, "BEHAVIOR_004", 12), (11, "BEHAVIOR_005", 20), (50, "BEHAVIOR_005", 20)])
def test_failed_attempt_bands_are_mutually_exclusive(count, rule, points):
    result = evaluate_risk_v2({"failed_attempts_window": count}, config={"ai_enabled": False})
    assert len([factor for factor in result["factors"] if factor["category"] == "BEHAVIOR"]) == 1
    assert by_id(result)[rule]["points"] == points


def test_category_cap_and_network_rules_are_applied_deterministically():
    result = evaluate_risk_v2({"known_ip": False, "vpn_detected": True, "ip_reputation_bad": True, "ip_threat_confirmed": True}, config={"ai_enabled": False})
    assert result["category_scores"]["network"]["score"] == 25
    assert result["category_scores"]["network"]["score"] <= result["category_scores"]["network"]["max"]
    assert by_id(result)["NETWORK_005"]["points"] == 20
    assert by_id(result)["NETWORK_003"]["suppressed_reason"] == "CORRELATED_NETWORK_PROVIDER_SIGNAL"
    assert by_id(result)["NETWORK_004"]["suppressed_reason"] == "CORRELATED_NETWORK_PROVIDER_SIGNAL"


def test_new_device_suppresses_correlated_fingerprint_change():
    result = evaluate_risk_v2({"known_device": False, "fingerprint_change": "significant"}, config={"ai_enabled": False})
    assert by_id(result)["DEVICE_002"]["points"] == 10
    assert by_id(result)["DEVICE_004"]["points"] == 0
    assert by_id(result)["DEVICE_004"]["suppressed_reason"] == "CORRELATED_WITH_NEW_BROWSER"


def test_binary_new_location_scores_once_without_suppressing_new_ip():
    result = evaluate_risk_v2({
        "known_ip": False,
        "location_rule_id": "LOCATION_NEW",
        "_location_evidence": {"score": 15, "state": "NEW", "normalized_location_id": "hash"},
        "_evidence": {"location_evidence": {"status": "AVAILABLE", "source": "test"}},
    }, config={"ai_enabled": False})
    factors = by_id(result)
    assert factors["LOCATION_NEW"]["points"] == 15
    assert factors["NETWORK_002"]["points"] == 5
    assert sum(1 for factor in result["factors"] if factor["category"] == "LOCATION") == 1


def test_new_ip_is_scored_when_geoip_location_is_known():
    result = evaluate_risk_v2({"known_ip": False, "known_location": True, "location_from_ip": True}, config={"ai_enabled": False})
    assert by_id(result)["NETWORK_002"]["points"] == 5
    assert result["score"] == 5


def test_observe_mode_keeps_valid_login_allowed_with_location_evidence():
    result = evaluate_risk_v2({
        "location_rule_id": "LOCATION_NEW",
        "_location_evidence": {"score": 15, "state": "NEW", "normalized_location_id": "new"},
    }, config={"engine_mode": "OBSERVE", "ai_enabled": False})
    assert result["recommended_action"] == "ALLOW"
    assert result["effective_decision"] == "ALLOW"
    assert result["score"] == 15


def test_legacy_country_and_impossible_travel_context_is_ignored():
    result = evaluate_risk_v2({"known_location": False, "known_country": False, "impossible_travel_verified": True}, config={"ai_enabled": False})
    assert not any(factor["category"] == "LOCATION" for factor in result["factors"])
    assert result["score"] == 0


def test_hard_block_precedes_scoring_and_never_calls_ai():
    def forbidden(*_args):
        raise AssertionError("AI must be skipped for a hard block")

    result = evaluate_risk_v2({"fido_verified": False}, ai_analyzer=forbidden)
    assert result["hard_block"] is True
    assert result["score"] == 0  # Security Gate is outside the point score.
    assert result["decision"] == "BLOCK"
    assert result["effective_decision"] == "BLOCK"
    assert result["hard_block_reasons"]


@pytest.mark.parametrize("signals", [
    {"fido_verified": False}, {"challenge_expired": True}, {"challenge_replayed": True},
    {"credential_exists": False}, {"credential_revoked": True}, {"account_active": False},
    {"device_blacklisted": True}, {"session_replay_confirmed": True}, {"session_tampering_confirmed": True},
])
def test_every_hard_block_signal_returns_block(signals):
    result = evaluate_risk_v2(signals)
    assert result["hard_block"] is True
    assert result["score"] == 0
    assert result["decision"] == "BLOCK"


def test_hard_block_rules_cannot_be_disabled_in_config():
    with pytest.raises(ValueError, match="cannot be disabled"):
        validate_risk_config({"rules": {"AUTH_002": {"enabled": False, "points": 0}}})


@pytest.mark.parametrize(("score", "level", "decision"), [
    (0, "LOW", "ALLOW"), (19, "LOW", "ALLOW"), (20, "GUARDED", "MONITOR"),
    (39, "GUARDED", "MONITOR"), (40, "HIGH", "STEP_UP"), (79, "HIGH", "STEP_UP"),
    (80, "HIGH", "STEP_UP"), (100, "HIGH", "STEP_UP"),
])
def test_v3_decision_threshold_boundaries(score, level, decision):
    config = validate_risk_config({})
    assert evaluateDecisionPolicy(score, config) == (level, decision)


def test_policy_threshold_cannot_exceed_actual_95_point_maximum():
    with pytest.raises(ValueError, match="<= 95"):
        validate_risk_config({"thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 79, "block_min": 96}})


def test_block_requires_two_independent_high_confidence_signals():
    config = validate_risk_config({})
    assert evaluateDecisionPolicy(80, config, independent_high_confidence_signals=1) == ("HIGH", "STEP_UP")
    assert evaluateDecisionPolicy(80, config, independent_high_confidence_signals=2) == ("CRITICAL", "BLOCK")


@pytest.mark.parametrize(("level", "points"), [("NORMAL", 0), ("LOW", 1), ("MEDIUM", 2), ("MEDIUM", 3), ("HIGH", 4), ("HIGH", 5)])
def test_gemini_is_validated_but_advisory_only(level, points):
    result = evaluate_risk_v2({"known_device": True}, ai_analyzer=ai(level, points, 0.9, ("known_device",)))
    assert result["ai_status"] == "SUCCESS"
    assert result["ai_suggested_points"] == 0
    assert result["ai_points"] == 0
    if points:
        assert by_id(result)["AI_ANOMALY"]["suppressed_reason"] == "AI_ADVISORY_ONLY"


@pytest.mark.parametrize("ai_status", ["UNAVAILABLE", "INVALID"])
def test_ai_failure_falls_back_to_rules(ai_status):
    def unavailable(*_args):
        error = ValueError("bad response") if ai_status == "INVALID" else RuntimeError("offline")
        error.status = ai_status
        error.error_code = "AI_TEST_FAILURE"
        raise error

    result = evaluate_risk_v2({"known_device": False}, ai_analyzer=unavailable)
    assert result["score"] == 10
    assert result["ai_points"] == 0
    assert result["ai_status"] == ai_status


def test_ai_points_are_bounded_and_signal_names_must_match_inputs():
    invalid = evaluate_risk_v2({"known_device": True}, ai_analyzer=ai("HIGH", 5, 0.9, ("ip_reputation_bad",)))
    assert invalid["ai_status"] == "INVALID"
    assert invalid["ai_points"] == 0
    valid = evaluate_risk_v2({"known_device": True}, ai_analyzer=ai("MEDIUM", 3, 0.9, ("known_device",)))
    assert valid["ai_status"] == "SUCCESS"
    assert valid["ai_points"] == 0
    assert valid["ai_suggested_points"] == 0


def test_ai_non_integer_points_and_empty_reasoning_are_rejected():
    invalid_points = evaluate_risk_v2({"known_device": True}, ai_analyzer=lambda *_: GeminiAnomalyResult("HIGH", 5.0, .9, ("known_device",), "Reason", "NONE"))
    assert invalid_points["ai_status"] == "INVALID"
    assert invalid_points["ai_points"] == 0
    invalid_reason = evaluate_risk_v2({"known_device": True}, ai_analyzer=lambda *_: GeminiAnomalyResult("HIGH", 5, .9, ("known_device",), " ", "NONE"))
    assert invalid_reason["ai_status"] == "INVALID"
    assert invalid_reason["ai_points"] == 0


def test_structured_gemini_evidence_ids_must_match_supplied_signals():
    valid = GeminiAnomalyResult("MEDIUM", 0, .9, ("known_device",), "Unrecognized browser.", "MONITOR", True, ("signal_known_device",))
    result = evaluate_risk_v2({"known_device": False}, ai_analyzer=lambda *_: valid)
    assert result["ai_status"] == "SUCCESS"
    assert result["ai_anomaly_detected"] is True
    assert result["ai_supporting_evidence_ids"] == ["signal_known_device"]
    invalid = GeminiAnomalyResult("MEDIUM", 0, .9, ("known_device",), "Unrecognized browser.", "MONITOR", True, ("signal_other_user",))
    rejected = evaluate_risk_v2({"known_device": False}, ai_analyzer=lambda *_: invalid)
    assert rejected["ai_status"] == "INVALID"
    assert rejected["ai_points"] == 0


def test_legacy_policy_upgrades_in_memory_and_preserves_rule_switches():
    config = validate_risk_config({"version": "risk-v2.test", "rules": {"DEVICE_002": {"enabled": False, "points": 10}}})
    assert config["version"] == "risk-v3.0.0"
    assert config["engine_mode"] == "OBSERVE"
    assert config["category_caps"] == {"AUTHENTICATION": 0, "DEVICE": 20, "NETWORK": 25, "LOCATION": 15, "BEHAVIOR": 20, "SESSION": 15, "AI_ANOMALY": 5}
    assert config["rules"]["DEVICE_002"]["enabled"] is False
    result = evaluate_risk_v2({"known_device": False}, config=config)
    assert result["score"] == 0
    assert result["config_version"] == "risk-v3.0.0"


def test_observe_recommends_without_changing_effective_action():
    result = evaluate_risk_v2({"known_device": False, "known_ip": False, "vpn_detected": True, "failed_attempts_window": 11}, config={"ai_enabled": False})
    assert result["decision"] == "STEP_UP"
    assert result["recommended_action"] == "STEP_UP"
    assert result["effective_decision"] == "ALLOW"
    enforced = evaluate_risk_v2({"known_device": False, "known_ip": False, "vpn_detected": True, "failed_attempts_window": 11}, config={"ai_enabled": False, "engine_mode": "ENFORCE"})
    assert enforced["effective_decision"] == "STEP_UP"


def test_ai_scoring_cannot_be_enabled_during_advisory_phase():
    with pytest.raises(ValueError, match="advisory-only"):
        validate_risk_config({"ai_score_enabled": True})


def test_score_is_the_direct_sum_of_rule_points_with_a_95_point_maximum():
    result = evaluate_risk_v2({"failed_attempts_window": 11, "known_device": False, "known_ip": False, "vpn_detected": True, "ip_reputation_bad": True}, config={"ai_enabled": False})
    assert result["score_max"] == 95
    assert result["score"] == 50
    maximum = [{"score": 0 if name in {"AUTHENTICATION", "AI_ANOMALY"} else cap} for name, cap in CATEGORY_CAPS.items()]
    assert calculateFinalRiskScore(maximum, False) == 95


def test_evidence_ids_are_stable_and_scored_rule_cannot_exceed_category_cap():
    first = evaluate_risk_v2({"known_device": False, "failed_attempts_window": 11}, config={"ai_enabled": False})
    second = evaluate_risk_v2({"known_device": False, "failed_attempts_window": 11}, config={"ai_enabled": False})
    assert by_id(first)["DEVICE_002"]["evidence_id"] == by_id(second)["DEVICE_002"]["evidence_id"]
    assert first["category_scores"]["device"]["score"] <= 20
    assert first["category_scores"]["behavior"]["score"] <= 20


def test_personal_behavior_hour_rule_requires_explicit_baseline_signal():
    unknown = evaluate_risk_v2({"login_hour_unusual": None}, config={"ai_enabled": False})
    observed = evaluate_risk_v2({"login_hour_unusual": True}, config={"ai_enabled": False})
    assert unknown["category_scores"]["behavior"]["score"] == 0
    assert by_id(observed)["BEHAVIOR_006"]["points"] == 5


def test_active_session_context_is_scored_only_when_explicitly_over_threshold():
    unknown = evaluate_risk_v2({}, config={"ai_enabled": False})
    observed = evaluate_risk_v2({"session_context_unusual": True}, config={"ai_enabled": False})
    assert unknown["category_scores"]["session"]["score"] == 0
    assert by_id(observed)["SESSION_002"]["points"] == 5


def test_device_version_only_change_is_minor_and_does_not_claim_hardware_identity():
    old = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36"
    new = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/121.0.0.0 Safari/537.36"
    other = "Mozilla/5.0 (X11; Linux x86_64) Firefox/121.0"
    assert _minor_user_agent_change(old, new) is True
    assert _minor_user_agent_change(old, other) is False
    result = evaluate_risk_v2({"known_device": False, "fingerprint_change": "minor"}, config={"ai_enabled": False})
    assert by_id(result)["DEVICE_003"]["points"] == 5
    assert "DEVICE_002" not in by_id(result)

