from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.services.adaptive_policy import decide_adaptive_response
from app.services.device_lifecycle import lifecycle_assessment
from datetime import datetime, timedelta, timezone


def test_low_trust_forces_step_up_even_when_risk_would_allow() -> None:
    result = decide_adaptive_response(
        trust_score=39, login_risk_score=0.2, current_action="ALLOW",
        min_device_trust_score=40, low_trust_action="step_up",
        high_login_risk_threshold=0.7, high_risk_action="block",
    )
    assert result.action == "STEP_UP"
    assert result.triggers == ("low_device_trust",)
    assert not result.revoke_device_sessions


def test_policy_can_revoke_sessions_for_low_trust() -> None:
    result = decide_adaptive_response(
        trust_score=10, login_risk_score=0.2, current_action="ALLOW",
        min_device_trust_score=40, low_trust_action="revoke_sessions",
        high_login_risk_threshold=0.7, high_risk_action="block",
    )
    assert (result.action, result.revoke_device_sessions) == ("BLOCK", True)


def test_high_risk_policy_is_applied_outside_gemini_decision() -> None:
    result = decide_adaptive_response(
        trust_score=80, login_risk_score=0.8, current_action="BLOCK",
        min_device_trust_score=40, low_trust_action="step_up",
        high_login_risk_threshold=0.7, high_risk_action="step_up",
    )
    assert result.action == "STEP_UP"
    assert result.triggers == ("high_login_risk",)


def test_inactive_and_suspicious_lifecycle_rules() -> None:
    now = datetime.now(timezone.utc)
    inactive = lifecycle_assessment(
        last_seen_at=now - timedelta(days=31), trust_score=80,
        latest_score=80, previous_score=90, now=now,
    )
    suspicious = lifecycle_assessment(
        last_seen_at=now - timedelta(days=1), trust_score=70,
        latest_score=70, previous_score=95, now=now,
    )
    assert inactive["state"] == "inactive"
    assert suspicious["state"] == "suspicious"
    assert suspicious["sudden_drop"] is True
