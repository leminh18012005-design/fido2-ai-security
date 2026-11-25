from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

import pytest

from app.services.risk_v2 import GeminiAnomalyResult, evaluateDecisionPolicy, evaluate_risk_v2, validate_risk_config


def ai(level="NORMAL", points=0, confidence=0.9, signals=()):
    return lambda _signals, _maximum: GeminiAnomalyResult(level, points, confidence, tuple(signals), "Observed supplied signals.", "NONE")


def by_id(result):
    return {factor["rule_id"]: factor for factor in result["factors"]}


def test_new_device_gets_device_rule_and_unknown_network_is_not_scored():
    result = evaluate_risk_v2({"known_device": False}, config={"ai_enabled": False})
    assert result["score"] == 10
    assert by_id(result)["DEVICE_002"]["points"] == 10
    assert result["category_scores"]["network"] == {"score": 0, "max": 20}
    assert result["decision"] == "ALLOW"


def test_missing_telemetry_is_unknown_and_adds_no_points():
    result = evaluate_risk_v2({}, config={"ai_enabled": False})
    assert result["score"] == 0
    assert result["factors"] == []


@pytest.mark.parametrize(("count", "rule", "points"), [(3, "BEHAVIOR_003", 8), (5, "BEHAVIOR_003", 8), (6, "BEHAVIOR_004", 12), (10, "BEHAVIOR_004", 12), (11, "BEHAVIOR_005", 15), (50, "BEHAVIOR_005", 15)])
def test_failed_attempt_bands_are_mutually_exclusive(count, rule, points):
    result = evaluate_risk_v2({"failed_attempts_window": count}, config={"ai_enabled": False})
    assert len([factor for factor in result["factors"] if factor["category"] == "BEHAVIOR"]) == 1
    assert by_id(result)[rule]["points"] == points


def test_category_cap_and_network_rules_are_applied_deterministically():
    result = evaluate_risk_v2({"known_ip": False, "vpn_detected": True, "ip_reputation_bad": True, "ip_threat_confirmed": True}, config={"ai_enabled": False})
    assert result["category_scores"]["network"]["score"] == 20
    assert result["category_scores"]["network"]["score"] <= result["category_scores"]["network"]["max"]
    assert by_id(result)["NETWORK_005"]["points"] == 20


def test_new_device_suppresses_correlated_fingerprint_change():
    result = evaluate_risk_v2({"known_device": False, "fingerprint_change": "significant"}, config={"ai_enabled": False})
    assert "DEVICE_002" in by_id(result)
    assert "DEVICE_004" not in by_id(result)


def test_verified_impossible_travel_suppresses_new_location_rules():
    result = evaluate_risk_v2({"known_location": False, "known_country": False, "impossible_travel_verified": True}, config={"ai_enabled": False})
    assert "LOCATION_004" in by_id(result)
    assert "LOCATION_002" not in by_id(result)
    assert "LOCATION_003" not in by_id(result)
    assert result["score"] == 15


def test_hard_block_precedes_scoring_and_never_calls_ai():
    def forbidden(*_args):
        raise AssertionError("AI must be skipped for a hard block")

    result = evaluate_risk_v2({"fido_verified": False}, ai_analyzer=forbidden)
    assert result["hard_block"] is True
    assert result["score"] == 100
    assert result["decision"] == "BLOCK"
    assert result["hard_block_reasons"]


@pytest.mark.parametrize("signals", [
    {"fido_verified": False},
    {"challenge_expired": True},
    {"challenge_replayed": True},
    {"credential_exists": False},
    {"credential_revoked": True},
    {"account_active": False},
    {"device_blacklisted": True},
    {"session_replay_confirmed": True},
    {"session_tampering_confirmed": True},
])
def test_every_hard_block_signal_returns_block(signals):
    result = evaluate_risk_v2(signals)
    assert result["hard_block"] is True
    assert result["score"] == 100
    assert result["decision"] == "BLOCK"


def test_hard_block_rules_cannot_be_disabled_in_config():
    with pytest.raises(ValueError, match="cannot be disabled"):
        validate_risk_config({"rules": {"AUTH_002": {"enabled": False, "points": 0}}})


@pytest.mark.parametrize(("score", "level", "decision"), [(19, "LOW", "ALLOW"), (20, "GUARDED", "MONITOR"), (39, "GUARDED", "MONITOR"), (40, "HIGH", "STEP_UP"), (69, "HIGH", "STEP_UP"), (70, "CRITICAL", "BLOCK"), (100, "CRITICAL", "BLOCK")])
def test_decision_threshold_boundaries(score, level, decision):
    config = validate_risk_config({})
    assert evaluateDecisionPolicy(score, config) == (level, decision)


@pytest.mark.parametrize(("level", "points"), [("NORMAL", 0), ("LOW", 1), ("MEDIUM", 2), ("MEDIUM", 3), ("HIGH", 4), ("HIGH", 5)])
def test_ai_anomaly_levels_have_only_bounded_point_ranges(level, points):
    result = evaluate_risk_v2({"known_device": True}, ai_analyzer=ai(level, points, 0.9, ("known_device",)))
    assert result["ai_status"] == "SUCCESS"
    assert result["ai_points"] == points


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
    assert valid["ai_points"] == 3


def test_ai_non_integer_points_and_empty_reasoning_are_rejected():
    invalid_points = evaluate_risk_v2({"known_device": True}, ai_analyzer=lambda *_: GeminiAnomalyResult("HIGH", 5.0, .9, ("known_device",), "Reason", "NONE"))
    assert invalid_points["ai_status"] == "INVALID"
    assert invalid_points["ai_points"] == 0
    invalid_reason = evaluate_risk_v2({"known_device": True}, ai_analyzer=lambda *_: GeminiAnomalyResult("HIGH", 5, .9, ("known_device",), " ", "NONE"))
    assert invalid_reason["ai_status"] == "INVALID"
    assert invalid_reason["ai_points"] == 0


def test_disabled_rule_does_not_trigger_and_config_is_versioned():
    result = evaluate_risk_v2({"known_device": False}, config={"ai_enabled": False, "rules": {"DEVICE_002": {"enabled": False, "points": 10}}, "version": "risk-v2.test"})
    assert result["score"] == 0
    assert result["config_version"] == "risk-v2.test"

