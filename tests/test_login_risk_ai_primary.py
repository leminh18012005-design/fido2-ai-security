import os
from datetime import datetime, timezone
from pathlib import Path
import sys
from unittest.mock import MagicMock

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://user:password@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.services import login_risk_v2
from app.services.login_risk_v2 import _build_unscored_block_evaluation, evaluate_failed_passkey_risk
from app.services.risk_v2 import build_gemini_risk_evaluation, effective_risk_config


def test_gemini_score_is_persistable_and_observe_action_is_distinct():
    ai_result = {
        "score": 32,
        "group_scores": {"DEVICE": 15, "NETWORK": 5, "LOCATION": 0, "BEHAVIOR": 12, "ACCOUNT": 0},
        "suggested_action": "STEP_UP",
        "triggered_rule_codes": ["DEVICE_002", "NETWORK_002", "BEHAVIOR_003"],
        "supporting_evidence_ids": [
            "signal_known_device",
            "signal_known_ip",
            "signal_failed_attempts_window",
        ],
        "explanation": "A new device, new IP, and repeated failed attempts raised login risk.",
        "confidence": 0.9,
    }

    result = build_gemini_risk_evaluation(
        {
            "known_device": False,
            "known_ip": False,
            "failed_attempts_window": 3,
            "_coverage": {},
        },
        ai_result,
    )

    assert result["score"] == ai_result["score"]
    assert result["score_source"] == "GEMINI_AI"
    assert result["ai_score_source"] == "GEMINI_AI"
    assert result["ai_suggested_score"] == 32
    assert result["ai_suggested_group_scores"] == ai_result["group_scores"]
    assert result["decision"] == "STEP_UP"
    assert result["recommended_action"] == "STEP_UP"
    assert result["engine_mode"] == "OBSERVE"
    assert result["effective_decision"] == "ALLOW"
    assert result["explanation"] == ai_result["explanation"]


def test_security_gate_block_has_no_risk_score():
    result = _build_unscored_block_evaluation(
        {"fido_verified": False, "_coverage": {}},
        effective_risk_config({}),
        ai_status="SKIPPED_HARD_BLOCK",
    )

    assert result["hard_block"] is True
    assert result["score_available"] is False
    assert result["score_source"] == "NOT_SCORED"
    assert result["score"] == 0
    assert result["decision"] == "BLOCK"
    assert result["effective_decision"] == "BLOCK"
    assert result["ai_score_source"] == "SECURITY_GATE"


def test_gemini_scoring_failure_blocks_without_a_server_score_fallback():
    result = _build_unscored_block_evaluation(
        {"known_device": False, "_coverage": {}},
        effective_risk_config({}),
        ai_status="GEMINI_TIMEOUT",
        ai_error="GEMINI_TIMEOUT",
        decision_reason="AI_SCORING_UNAVAILABLE",
    )
    result["ai_score_source"] = "AI_FAILURE_BLOCK"

    assert result["score_available"] is False
    assert result["score_source"] == "NOT_SCORED"
    assert result["decision_reason"] == "AI_SCORING_UNAVAILABLE"
    assert result["decision"] == "BLOCK"
    assert result["effective_decision"] == "BLOCK"
    assert result["ai_score_source"] == "AI_FAILURE_BLOCK"


def test_blacklisted_ip_and_new_location_hard_block_without_replacing_gemini_score():
    ai_result = {
        "score": 40,
        "group_scores": {"DEVICE": 0, "NETWORK": 25, "LOCATION": 15, "BEHAVIOR": 0, "ACCOUNT": 0},
        "suggested_action": "STEP_UP",
        "triggered_rule_codes": ["NETWORK_007", "LOCATION_NEW"],
        "supporting_evidence_ids": ["signal_ip_blacklisted", "signal_location_rule_id"],
        "explanation": "A blacklisted IP and new location were observed.",
        "confidence": 0.95,
    }

    result = build_gemini_risk_evaluation(
        {"ip_blacklisted": True, "location_rule_id": "LOCATION_NEW", "_coverage": {}},
        ai_result,
    )

    assert result["score"] == 40
    assert result["score_source"] == "GEMINI_AI"
    assert result["recommended_action"] == "STEP_UP"
    assert result["effective_decision"] == "BLOCK"
    assert result["hard_block"] is True
    assert result["hard_block_reasons"] == ["Confirmed blacklisted IP and new location; hard block"]


def test_blacklisted_ip_without_new_location_is_scored_but_not_hard_blocked():
    ai_result = {
        "score": 25,
        "group_scores": {"DEVICE": 0, "NETWORK": 25, "LOCATION": 0, "BEHAVIOR": 0, "ACCOUNT": 0},
        "suggested_action": "ALLOW",
        "triggered_rule_codes": ["NETWORK_007"],
        "supporting_evidence_ids": ["signal_ip_blacklisted"],
        "explanation": "The confirmed blacklist signal contributes 25 network points.",
        "confidence": 0.95,
    }

    result = build_gemini_risk_evaluation({"ip_blacklisted": True, "_coverage": {}}, ai_result)

    assert result["score"] == 25
    assert result["recommended_action"] == "ALLOW"
    assert result["effective_decision"] == "ALLOW"
    assert result["hard_block"] is False


def test_three_failed_passkey_attempts_get_gemini_points_and_remain_hard_blocked(monkeypatch):
    from types import SimpleNamespace
    from uuid import uuid4

    ai_result = {
        "score": 12,
        "group_scores": {"DEVICE": 0, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 12, "ACCOUNT": 0},
        "suggested_action": "ALLOW",
        "triggered_rule_codes": ["BEHAVIOR_003"],
        "supporting_evidence_ids": ["signal_failed_attempts_window"],
        "explanation": "Three failed Passkey attempts were recorded.",
        "confidence": 0.9,
    }
    observed = {}

    class FakeScorer:
        PROMPT_VERSION = "test"

        def __init__(self, *_args, **_kwargs):
            pass

        def __call__(self, signals):
            observed.update(signals)
            return ai_result

    class FakeSecret:
        def get_secret_value(self):
            return "test-key"

    monkeypatch.setattr(login_risk_v2, "GeminiRiskScorer", FakeScorer)
    monkeypatch.setattr(
        login_risk_v2,
        "get_settings",
        lambda: SimpleNamespace(gemini_api_key=FakeSecret(), gemini_model="gemini-test"),
    )
    db = SimpleNamespace(scalar=MagicMock(side_effect=[None, None, 3]))

    evaluation, policy, _signals = evaluate_failed_passkey_risk(
        db,
        user=SimpleNamespace(id=uuid4()),
        attempt=SimpleNamespace(id=uuid4()),
        now=datetime.now(timezone.utc),
        security_signals={"fido_verified": False},
    )

    assert policy is None
    assert observed["failed_attempts_window"] == 3
    assert evaluation["score"] == 12
    assert evaluation["score_available"] is True
    assert evaluation["hard_block"] is True
    assert evaluation["effective_decision"] == "BLOCK"
