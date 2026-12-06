import os
from pathlib import Path
import sys

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://user:password@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

import pytest

from app.services.risk_v2 import CATEGORY_CAPS, aggregateCategoryScores, calculateFinalRiskScore, evaluateDecisionPolicy, evaluate_risk_v2, validate_risk_config
from app.services.login_risk_v2 import _minor_user_agent_change


def by_id(result):
    return {factor["rule_id"]: factor for factor in result["factors"]}


def test_new_device_gets_device_rule_and_unknown_network_is_not_scored():
    result = evaluate_risk_v2({"known_device": False}, config={"ai_enabled": False})
    assert result["score"] == 15
    assert by_id(result)["DEVICE_002"]["points"] == 15
    assert result["category_scores"]["network"]["max"] == 25
    assert result["decision"] == "ALLOW"
    assert result["effective_decision"] == "ALLOW"


def test_missing_telemetry_is_unknown_and_adds_no_points():
    result = evaluate_risk_v2({}, config={"ai_enabled": False})
    assert result["score"] == 0
    assert result["factors"] == []


@pytest.mark.parametrize(("count", "rule", "points"), [(3, "BEHAVIOR_003", 12), (5, "BEHAVIOR_003", 12), (6, "BEHAVIOR_003", 12), (10, "BEHAVIOR_003", 12), (11, "BEHAVIOR_003", 12), (50, "BEHAVIOR_003", 12)])
def test_failed_attempt_bands_are_mutually_exclusive(count, rule, points):
    result = evaluate_risk_v2({"failed_attempts_window": count}, config={"ai_enabled": False})
    assert len([factor for factor in result["factors"] if factor["category"] == "BEHAVIOR"]) == 1
    assert by_id(result)[rule]["points"] == points


def test_category_cap_and_network_rules_are_applied_deterministically():
    result = evaluate_risk_v2({"known_ip": False, "vpn_datacenter_detected": True, "tor_detected": True, "ip_blacklisted": True}, config={"ai_enabled": False})
    assert result["category_scores"]["network"]["score"] == 25
    assert result["category_scores"]["network"]["score"] <= result["category_scores"]["network"]["max"]
    assert by_id(result)["NETWORK_005"]["configured_points"] == 20
    assert by_id(result)["NETWORK_007"]["configured_points"] == 25


def test_network_findings_accumulate_before_the_group_cap():
    result = evaluate_risk_v2({"vpn_datacenter_detected": True, "tor_detected": True}, config={"ai_enabled": False})
    assert result["category_scores"]["network"]["score"] == 25
    assert by_id(result)["NETWORK_005"]["points"] == 20
    assert by_id(result)["NETWORK_003"]["points"] == 5


def test_high_failed_ip_velocity_uses_the_fixed_network_rule_weight():
    result = evaluate_risk_v2({"ip_failed_velocity_high": True}, config={"ai_enabled": False})
    assert by_id(result)["NETWORK_006"]["configured_points"] == 20
    assert result["category_scores"]["network"]["score"] == 20


def test_new_device_and_unfamiliar_browser_os_are_both_scored_then_clamped():
    result = evaluate_risk_v2({"known_device": False, "fingerprint_change": "significant"}, config={"ai_enabled": False})
    assert by_id(result)["DEVICE_002"]["points"] == 15
    assert by_id(result)["DEVICE_004"]["points"] == 5
    assert result["category_scores"]["device"]["score"] == 20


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


def test_policy_configuration_cannot_disable_observe_mode():
    result = evaluate_risk_v2({
        "location_rule_id": "LOCATION_NEW",
        "_location_evidence": {"score": 15, "state": "NEW", "normalized_location_id": "new"},
    }, config={"engine_mode": "OBSERVE", "ai_enabled": False})
    assert result["engine_mode"] == "OBSERVE"
    assert result["recommended_action"] == "ALLOW"
    assert result["effective_decision"] == "ALLOW"
    assert result["score"] == 15


def test_legacy_country_and_impossible_travel_context_is_ignored():
    result = evaluate_risk_v2({"known_location": False, "known_country": False, "impossible_travel_verified": True}, config={"ai_enabled": False})
    assert not any(factor["category"] == "LOCATION" for factor in result["factors"])
    assert result["score"] == 0


def test_hard_block_precedes_scoring_and_never_calls_ai():
    result = evaluate_risk_v2({"fido_verified": False})
    assert result["hard_block"] is True
    assert result["score"] == 0  # Security Gate is outside the point score.
    assert result["decision"] == "BLOCK"
    assert result["effective_decision"] == "BLOCK"
    assert result["hard_block_reasons"]


@pytest.mark.parametrize("signals", [
    {"fido_verified": False}, {"challenge_expired": True}, {"challenge_replayed": True},
    {"credential_exists": False}, {"credential_revoked": True}, {"account_active": False},
])
def test_every_hard_block_signal_returns_block(signals):
    result = evaluate_risk_v2(signals)
    assert result["hard_block"] is True
    assert result["score"] == 0
    assert result["decision"] == "BLOCK"


def test_deprecated_device_and_session_rules_do_not_add_v4_hard_blocks():
    result = evaluate_risk_v2({
        "device_blacklisted": True,
        "session_replay_confirmed": True,
        "session_tampering_confirmed": True,
        "known_ip": False,
    })
    assert result["hard_block"] is False
    assert result["score"] == 5
    assert result["decision"] == "ALLOW"


def test_blacklisted_ip_and_new_location_are_hard_blocked():
    result = evaluate_risk_v2({
        "ip_blacklisted": True,
        "location_rule_id": "LOCATION_NEW",
        "_location_evidence": {"score": 15, "state": "NEW"},
    })
    assert result["hard_block"] is True
    assert "Confirmed blacklisted IP and new location; hard block" in result["hard_block_reasons"]
    assert by_id(result)["NETWORK_007"]["configured_points"] == 25


def test_locked_account_is_hard_blocked_regardless_of_risk_score():
    result = evaluate_risk_v2({"account_active": False, "known_device": False, "ip_blacklisted": True})
    assert result["score"] >= 25
    assert result["decision"] == "BLOCK"
    assert result["hard_block"] is True


def test_known_device_ip_and_location_score_zero():
    result = evaluate_risk_v2({
        "known_device": True, "known_ip": True, "location_rule_id": "LOCATION_KNOWN",
        "_location_evidence": {"score": 0, "state": "KNOWN"},
    })
    assert result["score"] == 0
    assert result["decision"] == "ALLOW"


def test_hard_block_rules_cannot_be_disabled_in_config():
    with pytest.raises(ValueError, match="cannot be disabled"):
        validate_risk_config({"rules": {"AUTH_002": {"enabled": False, "points": 0}}})


@pytest.mark.parametrize(("score", "level", "decision"), [
    (0, "LOW", "ALLOW"), (29, "LOW", "ALLOW"), (30, "HIGH", "STEP_UP"),
    (64, "HIGH", "STEP_UP"), (65, "CRITICAL", "BLOCK"), (100, "CRITICAL", "BLOCK"),
])
def test_risk_decision_threshold_boundaries(score, level, decision):
    config = validate_risk_config({})
    assert evaluateDecisionPolicy(score, config) == (level, decision)


def test_fixed_policy_scale_upgrades_legacy_caps_and_thresholds_in_memory():
    config = validate_risk_config({
        "version": "risk-v3.0.0",
        "category_caps": {"AUTHENTICATION": 0, "DEVICE": 20, "NETWORK": 25, "LOCATION": 15, "BEHAVIOR": 20, "SESSION": 15, "AI_ANOMALY": 5},
        "thresholds": {"allow_max": 19, "monitor_max": 39, "step_up_max": 79, "block_min": 80},
    })
    assert config["category_caps"] == CATEGORY_CAPS
    assert config["thresholds"] == {"allow_max": 29, "step_up_max": 64, "block_min": 65}


def test_block_threshold_applies_without_an_additional_signal_quorum():
    config = validate_risk_config({})
    assert evaluateDecisionPolicy(65, config, independent_high_confidence_signals=0) == ("CRITICAL", "BLOCK")


def test_legacy_policy_upgrades_in_memory_and_preserves_rule_switches():
    config = validate_risk_config({"version": "risk-v2.test", "rules": {"DEVICE_002": {"enabled": False, "points": 10}}})
    assert config["version"] == "risk-v4.1.0"
    assert config["engine_mode"] == "OBSERVE"
    assert config["ai_enabled"] is True
    assert config["ai_score_enabled"] is True
    assert config["ai_max_points"] == 100
    assert config["category_caps"] == {"AUTHENTICATION": 0, "DEVICE": 20, "NETWORK": 25, "LOCATION": 15, "BEHAVIOR": 25, "ACCOUNT": 15, "SESSION": 0, "AI_ANOMALY": 0}
    assert config["rules"]["DEVICE_002"]["enabled"] is True
    result = evaluate_risk_v2({"known_device": False}, config=config)
    assert result["score"] == 15
    assert result["config_version"] == "risk-v4.1.0"


def test_observe_keeps_recommendation_separate_from_actual_action():
    result = evaluate_risk_v2({"known_device": False, "known_ip": False, "vpn_detected": True, "failed_attempts_window": 11}, config={"ai_enabled": False})
    assert result["decision"] == "STEP_UP"
    assert result["recommended_action"] == "STEP_UP"
    assert result["engine_mode"] == "OBSERVE"
    assert result["effective_decision"] == "ALLOW"


def test_gemini_scoring_and_observe_mode_cannot_be_disabled_by_policy_config():
    config = validate_risk_config({"ai_enabled": False, "ai_score_enabled": False, "engine_mode": "OBSERVE"})
    assert config["ai_enabled"] is True
    assert config["ai_score_enabled"] is True
    assert config["engine_mode"] == "OBSERVE"
    assert config["ai_max_points"] == 100


def test_score_is_the_direct_sum_of_five_scoring_groups_with_a_100_point_maximum():
    result = evaluate_risk_v2({
        "known_device": False, "bot_detected": True, "unfamiliar_browser_os": True,
        "known_ip": False, "ip_blacklisted": True, "tor_detected": True, "vpn_datacenter_detected": True,
        "location_rule_id": "LOCATION_NEW", "_location_evidence": {"score": 15},
        "multi_account_same_ip": True, "multi_account_failed_same_ip": True, "failed_attempts_window": 3,
        "login_frequency_unusual": True, "login_hour_unusual": True,
        "credential_leaked": True, "recently_recovered_sensitive_action": True,
    })
    assert result["score_max"] == 100
    assert result["score"] == 100
    assert result["category_scores"]["device"]["score"] == 20
    assert result["category_scores"]["network"]["score"] == 25
    assert result["category_scores"]["location"]["score"] == 15
    assert result["category_scores"]["behavior"]["score"] == 25
    assert result["category_scores"]["account"]["score"] == 15
    maximum = [{"score": 0 if name not in {"DEVICE", "NETWORK", "LOCATION", "BEHAVIOR", "ACCOUNT"} else cap} for name, cap in CATEGORY_CAPS.items()]
    assert calculateFinalRiskScore(maximum, False) == 100
    from app.schemas.risk import RiskEvaluationResponse
    from app.schemas.auth import LoginVerifyResponse
    response = RiskEvaluationResponse(score=100, risk_level="CRITICAL", action="BLOCK", explanation="Maximum risk score")
    assert response.score == 100
    assert LoginVerifyResponse.model_json_schema()["properties"]["score"]["maximum"] == 100
    assert "CRITICAL" in LoginVerifyResponse.model_json_schema()["properties"]["risk_level"]["enum"]


def test_reference_step_up_scenario_is_47_points_with_default_weights():
    result = evaluate_risk_v2({
        "known_device": False,
        "known_ip": False,
        "failed_attempts_window": 3,
        "location_rule_id": "LOCATION_NEW",
        "_location_evidence": {"score": 15, "state": "NEW", "normalized_location_id": "demo-new"},
    })
    assert result["category_scores"]["device"]["score"] == 15
    assert result["category_scores"]["network"]["score"] == 5
    assert result["category_scores"]["location"]["score"] == 15
    assert result["category_scores"]["behavior"]["score"] == 12
    assert result["score"] == 47
    assert result["decision"] == "STEP_UP"
    assert result["effective_decision"] == "ALLOW"


def test_behavior_group_input_is_clamped_to_25():
    config = validate_risk_config({})
    categories = aggregateCategoryScores([{
        "category": "BEHAVIOR",
        "configured_points": 40,
        "rule_id": "TEST_BEHAVIOR",
        "hard_block": False,
    }], config)
    behavior = next(category for category in categories if category["category"] == "BEHAVIOR")
    assert behavior["score"] == 25
    assert behavior["factors"][0]["points"] == 25


def test_evidence_ids_are_stable_and_scored_rule_cannot_exceed_category_cap():
    first = evaluate_risk_v2({"known_device": False, "failed_attempts_window": 11}, config={"ai_enabled": False})
    second = evaluate_risk_v2({"known_device": False, "failed_attempts_window": 11}, config={"ai_enabled": False})
    assert by_id(first)["DEVICE_002"]["evidence_id"] == by_id(second)["DEVICE_002"]["evidence_id"]
    assert first["category_scores"]["device"]["score"] <= 20
    assert first["category_scores"]["behavior"]["score"] <= 25


def test_personal_behavior_hour_rule_requires_explicit_baseline_signal():
    unknown = evaluate_risk_v2({"login_hour_unusual": None}, config={"ai_enabled": False})
    observed = evaluate_risk_v2({"login_hour_unusual": True}, config={"ai_enabled": False})
    assert unknown["category_scores"]["behavior"]["score"] == 0
    assert by_id(observed)["BEHAVIOR_006"]["points"] == 4


def test_active_session_context_is_scored_only_when_explicitly_over_threshold():
    unknown = evaluate_risk_v2({}, config={"ai_enabled": False})
    observed = evaluate_risk_v2({"session_context_unusual": True}, config={"ai_enabled": False})
    assert unknown["category_scores"]["session"]["score"] == 0
    assert "SESSION_002" not in by_id(observed)


def test_device_version_only_change_is_minor_and_does_not_claim_hardware_identity():
    old = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/120.0.0.0 Safari/537.36"
    new = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/121.0.0.0 Safari/537.36"
    other = "Mozilla/5.0 (X11; Linux x86_64) Firefox/121.0"
    assert _minor_user_agent_change(old, new) is True
    assert _minor_user_agent_change(old, other) is False
    result = evaluate_risk_v2({"known_device": False, "fingerprint_change": "minor"}, config={"ai_enabled": False})
    assert by_id(result)["DEVICE_003"]["points"] == 0
    assert "DEVICE_002" not in by_id(result)

