"""Build the small, server-derived signal set used by Risk Engine V2."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.entities import AuditLog, Device, LoginAttempt, RiskAssessment, RiskEngineV2Policy, RiskPolicy, User
from app.services.gemini_anomaly import GeminiAnomalyAnalyst, GeminiAnomalyError
from app.services.risk_v2 import effective_risk_config, evaluate_risk_v2


def evaluate_login_risk_v2(
    db: Session,
    *,
    user: User,
    device: Device,
    attempt: LoginAttempt,
    now: datetime,
    authentication_method: str,
    challenge_duration_seconds: int | None = None,
) -> tuple[dict[str, Any], RiskEngineV2Policy | None, dict[str, Any]]:
    """Evaluate a verified login while treating unavailable telemetry as unknown."""
    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    scoring_config = policy.config if policy else {}
    risk_config = effective_risk_config(scoring_config)
    risk_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))

    failed_since = now - timedelta(seconds=int(risk_config["velocity_window_seconds"]))
    failed_count = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == user.id,
        LoginAttempt.status.in_(("failed", "blocked")),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0

    previous_ip = db.scalar(
        select(LoginAttempt.ip_address)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.device_id == device.id,
            LoginAttempt.status == "success",
            LoginAttempt.id != attempt.id,
        )
        .order_by(LoginAttempt.created_at.desc())
        .limit(1)
    )
    current_ip = str(attempt.ip_address)
    ip_failures = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.ip_address == attempt.ip_address,
        LoginAttempt.status.in_(("failed", "blocked")),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0
    if risk_policy is not None and attempt.method == "passkey":
        velocity_window = int(risk_config["velocity_window_seconds"])
        velocity_limit = int(risk_policy.max_failed_attempts)
        account_ip_velocity = db.scalar(select(func.count()).select_from(LoginAttempt).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.status.in_(("failed", "blocked")),
            LoginAttempt.created_at >= failed_since,
            LoginAttempt.id != attempt.id,
        )) or 0
        if account_ip_velocity >= velocity_limit:
            from uuid import uuid4

            attempt.status = "blocked"
            attempt.completed_at = now
            limited_result = evaluate_risk_v2({"account_active": False}, config=risk_config)
            db.add(RiskAssessment(
                id=uuid4(), login_attempt_id=attempt.id, policy_id=risk_policy.id,
                v2_score_fraction=1, risk_level="high", decision="deny",
                features={"risk_engine_v2": limited_result, "signals": {"account_active": False}},
                explanation={"summary": limited_result["explanation"], "engine": "HYBRID RULE + AI", "risk_engine_v2": limited_result},
            ))
            db.add(AuditLog(actor_id=user.id, action="passkey_login_rate_limited", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=str(attempt.ip_address), details={"window_seconds": velocity_window, "failed_attempts": int(account_ip_velocity), "threshold": velocity_limit, "decision": "BLOCK"}))
            db.commit()
            context = {"limited": True, "window_seconds": velocity_window}
            raise LoginRateLimitExceeded(context)
    context: dict[str, Any] = {
        # Credential/challenge authentication was already verified by the existing login route.
        "fido_verified": True if authentication_method == "passkey" else None,
        "account_active": user.status == "active",
        "known_device": previous_ip is not None,
        "failed_attempts_window": min(failed_count, 100),
        "login_hour_utc": now.astimezone(timezone.utc).hour,
        "known_ip": None if previous_ip is None else str(previous_ip) == current_ip,
        "ip_failed_velocity_high": ip_failures >= int(risk_config["network_failed_threshold"]),
    }
    if challenge_duration_seconds is not None:
        context["challenge_duration_seconds"] = min(max(int(challenge_duration_seconds), 0), 3600)
    # Never infer VPN, reputation, country, location, impossible travel, fingerprint changes,
    # device blacklist, or subnet velocity when no trusted telemetry provider supplies it.
    settings = get_settings()
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    ai_status_on_error = "UNAVAILABLE"
    analyzer = None
    if risk_config["ai_enabled"] and api_key:
        analyzer = GeminiAnomalyAnalyst(
            api_key,
            settings.gemini_model,
            timeout_seconds=risk_config["ai_timeout_seconds"],
            min_confidence=float(risk_config["ai_min_confidence"]),
        )
    elif risk_config["ai_enabled"]:
        ai_status_on_error = "UNAVAILABLE"

    def analyze(signals: dict[str, Any], maximum: int):
        assert analyzer is not None
        try:
            return analyzer(signals, maximum)
        except GeminiAnomalyError:
            raise

    evaluation = evaluate_risk_v2(
        context,
        config=risk_config,
        ai_analyzer=analyze if analyzer is not None else None,
        ai_status_on_error=ai_status_on_error,
    )
    return evaluation, policy, {"risk_policy": risk_policy, "signals": context}


class LoginRateLimitExceeded(RuntimeError):
    """Raised after the blocked attempt and audit snapshot have been committed."""

    status_code = 429
