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
from app.services.risk_chat import GeminiRiskChat, RiskChatUnavailable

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
            select(RiskAssessment).join(LoginAttempt).where(LoginAttempt.user_id == auth.user.id, RiskAssessment.explanation["risk_engine_v2"].is_not(None))
            .order_by(RiskAssessment.created_at.desc()).limit(1)
        )
        latest_v2 = ((latest.explanation or {}).get("risk_engine_v2") if latest else None) or {}
        grounded = payload.model_copy(update={
            "score": latest_v2.get("score"),
            "risk_level": {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}.get(latest_v2.get("level")),
            "action": {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}.get(latest_v2.get("decision")),
            "explanation": latest_v2.get("explanation", "Latest Risk Engine V2 assessment") if latest_v2 else None,
            "engine": "HYBRID RULE + AI" if latest_v2 else None,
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
    except RiskChatUnavailable as exc:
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
def evaluate_risk(payload: RiskEvaluationRequest, request: Request, db: Session = Depends(get_db), auth: AuthenticatedUser = Depends(get_current_auth)) -> RiskEvaluationResponse:
    if payload.user_id != auth.user.id:
        raise HTTPException(status_code=404, detail="Login attempt was not found for this user")
    attempt = db.get(LoginAttempt, payload.login_attempt_id)
    if attempt is None or attempt.user_id != payload.user_id:
        raise HTTPException(status_code=404, detail="Login attempt was not found for this user")
    if attempt.completed_at is not None or attempt.status != "pending":
        raise HTTPException(status_code=409, detail="Login attempt has already been evaluated or is not pending")
    if attempt.device_id is None:
        raise HTTPException(status_code=409, detail="A server-recognized device is required for risk evaluation")
    # This legacy endpoint accepts telemetry fields for compatibility, but must
    # never trust them over the attempt already persisted by the backend.
    if attempt.ip_address is None or str(attempt.ip_address) != str(payload.ip_address):
        raise HTTPException(status_code=409, detail="Risk telemetry does not match the server-recorded login attempt")
    if attempt.user_agent != payload.user_agent or attempt.method != "passkey":
        raise HTTPException(status_code=409, detail="Risk telemetry does not match the verified authentication attempt")
    if attempt.completed_at is not None or attempt.status != "pending":
        raise HTTPException(status_code=409, detail="Login attempt has already been evaluated or is not pending")
    device = db.scalar(select(Device).where(Device.id == attempt.device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Login device was not found for this user")

    now = datetime.now(timezone.utc)
    from app.services.login_risk_v2 import evaluate_login_risk_v2

    evaluation, _v2_policy, integration = evaluate_login_risk_v2(
        db, user=auth.user, device=device, attempt=attempt, now=now,
        authentication_method="passkey",
    )
    if evaluation["hard_block"]:
        raise HTTPException(status_code=403, detail="Authentication hard-block rule triggered")
    score = int(evaluation["score"])
    level = {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}[evaluation["level"]]
    action = {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}[evaluation["decision"]]
    db_risk_level = {"LOW": "low", "GUARDED": "medium", "HIGH": "medium", "CRITICAL": "high"}[evaluation["level"]]
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy = integration["risk_policy"]
    explanation = str(evaluation["explanation"])
    if evaluation.get("ai_reasoning"):
        explanation = f"{explanation} Gemini: {evaluation['ai_reasoning']}"
    elif evaluation["ai_status"] != "SUCCESS":
        explanation = f"{explanation} AI status: {evaluation['ai_status']}; deterministic rules continued without AI points."
    evaluation["effective_decision"] = evaluation["decision"]
    features = {"risk_engine_v2": evaluation, "signals": evaluation["signals"]}
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[action]
    attempt.completed_at = now
    assessment = RiskAssessment(
        id=uuid4(), login_attempt_id=attempt.id, model_id=active_model_id,
        policy_id=active_policy.id if active_policy else None,
        v2_score_fraction=score / 100,
        risk_level=db_risk_level, decision=ACTION_TO_DB[action],
        features=features,
        explanation={"summary": explanation, "engine": "HYBRID RULE + AI", "risk_engine_v2": evaluation},
    )
    db.add(assessment)
    db.add(AuditLog(actor_id=auth.user.id, action="risk_engine_v2_evaluated", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={"score": score, "decision": evaluation["decision"], "ai_status": evaluation["ai_status"], "config_version": evaluation["config_version"]}))
    if action in {"STEP_UP", "BLOCK"}:
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(),
                user_id=payload.user_id,
                risk_assessment_id=assessment.id,
                type="high_risk_login",
                severity="warning" if action == "STEP_UP" else "critical",
                message=f"{'Additional verification required' if action == 'STEP_UP' else 'High-risk login blocked'} by Risk Engine V2: {explanation}",
            ), notify_admins=True
        )
    db.commit()
    return RiskEvaluationResponse(
        score=score, risk_level=level, action=action,
        explanation=explanation, engine="HYBRID RULE + AI", risk_v2=evaluation,
    )
