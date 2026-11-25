import json
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import AIModel, AuditLog, Device, LoginAttempt, RiskAssessment, RiskPolicy, SecurityAlert, User, UserSession
from app.services.notifications import persist_security_alert
from app.security import AuthenticatedUser, get_current_auth
from app.utils.request import client_ip
from app.schemas.risk import (
    RiskChatRequest,
    RiskChatResponse,
    RiskEvaluationRequest,
    RiskEvaluationResponse,
)
from app.services.risk_chat import GeminiRiskChat
from app.services.risk_engine import RiskEngineUnavailable, get_risk_engine

router = APIRouter(prefix="/risk", tags=["risk"])

ACTION_TO_DB = {"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}
ACTION_TO_ATTEMPT_STATUS = {
    "ALLOW": "success",
    "STEP_UP": "step_up_required",
    "BLOCK": "blocked",
}


@router.post(
    "/chat",
    response_model=RiskChatResponse,
    summary="Answer a question about a risk assessment",
)
def risk_chat(payload: RiskChatRequest, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> RiskChatResponse:
    settings = get_settings()
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    if not api_key:
        raise HTTPException(status_code=503, detail="GEMINI_API_KEY_MISSING")
    try:
        latest = db.scalar(
            select(RiskAssessment).join(LoginAttempt).where(LoginAttempt.user_id == auth.user.id)
            .order_by(RiskAssessment.created_at.desc()).limit(1)
        )
        grounded = payload.model_copy(update={
            "risk_score": float(latest.risk_score) if latest else None,
            "risk_level": latest.risk_level.upper() if latest else None,
            "action": {"allow": "ALLOW", "step_up": "STEP_UP", "deny": "BLOCK"}.get(latest.decision) if latest else None,
            "explanation": (latest.explanation or {}).get("summary", "Latest account assessment") if latest else None,
            "engine": "GEMINI AI" if latest else None,
        })
        counts = {
            "devices": db.scalar(select(func.count()).select_from(Device).where(Device.user_id == auth.user.id)) or 0,
            "active_sessions": db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None))) or 0,
        }
        if auth.user.role == "admin":
            counts["scope"] = "authorized_admin_aggregate"
            counts["total_users"] = db.scalar(select(func.count()).select_from(User)) or 0
            counts["total_assessments"] = db.scalar(select(func.count()).select_from(RiskAssessment)) or 0
            counts["risk_level_counts"] = {
                level: db.scalar(select(func.count()).select_from(RiskAssessment).where(RiskAssessment.risk_level == level)) or 0
                for level in ("low", "medium", "high")
            }
        grounded.history = list(grounded.history)
        grounded.question = f"Account security context (backend verified): {json.dumps(counts)}. User question: {payload.question}"
        answer = GeminiRiskChat(api_key, settings.gemini_model).answer(grounded)
    except RiskEngineUnavailable as exc:
        raise HTTPException(status_code=503, detail=exc.error_code) from exc
    db.add(AuditLog(actor_id=auth.user.id, action="ai_recommendation_generated", entity_type="security_copilot", entity_id=None, ip_address=client_ip(request), details={"provider": "gemini"}))
    db.commit()
    return RiskChatResponse(answer=answer)


@router.post(
    "/evaluate",
    response_model=RiskEvaluationResponse,
    summary="Evaluate a verified login attempt",
    description="Evaluates an existing login attempt. This endpoint never creates a session.",
)
def evaluate_risk(payload: RiskEvaluationRequest, db: Session = Depends(get_db), auth: AuthenticatedUser = Depends(get_current_auth)) -> RiskEvaluationResponse:
    if payload.user_id != auth.user.id:
        raise HTTPException(status_code=404, detail="Login attempt was not found for this user")
    attempt = db.get(LoginAttempt, payload.login_attempt_id)
    if attempt is None or attempt.user_id != payload.user_id:
        raise HTTPException(status_code=404, detail="Login attempt was not found for this user")
    if attempt.completed_at is not None:
        raise HTTPException(status_code=409, detail="Login attempt has already been evaluated")

    settings = get_settings()
    now = datetime.now(timezone.utc)
    device = db.get(Device, payload.device_id) if payload.device_id else None
    failed_attempts_10m = db.scalar(
        select(func.count())
        .select_from(LoginAttempt)
        .where(
            LoginAttempt.user_id == payload.user_id,
            LoginAttempt.status == "failed",
            LoginAttempt.created_at >= now - timedelta(minutes=10),
        )
    ) or 0
    active_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    context: dict[str, object] = {
        "user_id": str(payload.user_id),
        "credential_id": str(attempt.credential_id) if attempt.credential_id else None,
        "device_id": str(attempt.device_id) if attempt.device_id else None,
        "ip_address": str(attempt.ip_address),
        "user_agent": attempt.user_agent or "unknown",
        "location": None,
        "login_time": attempt.created_at.isoformat(),
        "known_device": device is not None and device.user_id == auth.user.id and device.login_count > 1,
        "failed_attempts_10m": min(failed_attempts_10m, 100),
        "login_hour_utc": payload.login_time.astimezone(timezone.utc).hour,
        "challenge_duration_seconds": min(
            max(int((now - attempt.created_at).total_seconds()), 0),
            3600,
        ),
    }
    if active_policy is not None:
        context["allow_threshold"] = float(active_policy.allow_threshold)
        context["deny_threshold"] = float(active_policy.deny_threshold)
    try:
        result = get_risk_engine().evaluate(context)
    except RiskEngineUnavailable as exc:
        db.rollback()
        raise HTTPException(status_code=503, detail=exc.error_code) from exc
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy_id = active_policy.id if active_policy else None

    attempt.status = ACTION_TO_ATTEMPT_STATUS[result.action]
    attempt.completed_at = now
    assessment = RiskAssessment(
        id=uuid4(),
        login_attempt_id=attempt.id,
        model_id=active_model_id,
        policy_id=active_policy_id,
        risk_score=result.score,
        risk_level=result.level.lower(),
        decision=ACTION_TO_DB[result.action],
        features=context,
        explanation={"summary": result.explanation, "engine": result.engine},
    )
    db.add(assessment)
    if result.action in {"STEP_UP", "BLOCK"}:
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(),
                user_id=payload.user_id,
                risk_assessment_id=assessment.id,
                type="high_risk_login",
                severity="warning" if result.action == "STEP_UP" else "critical",
                message=f"{'Additional verification required' if result.action == 'STEP_UP' else 'High-risk login blocked'}: {result.explanation}",
            ), notify_admins=True
        )
    db.commit()

    return RiskEvaluationResponse(
        risk_score=result.score,
        risk_level=result.level,  # type: ignore[arg-type]
        action=result.action,  # type: ignore[arg-type]
        explanation=result.explanation,
        engine=result.engine,  # type: ignore[arg-type]
    )
