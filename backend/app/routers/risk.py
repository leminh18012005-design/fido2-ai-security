import json
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import AIModel, AuditLog, Credential, Device, LoginAttempt, RiskAssessment, RiskPolicy, SecurityAlert, UserSession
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
from app.services.risk_chat_tools import RiskChatDatabaseTools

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
        user_id = auth.user.id
        now = datetime.now(timezone.utc)
        login_rows = db.execute(
            select(LoginAttempt, RiskAssessment)
            .outerjoin(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
            .where(LoginAttempt.user_id == user_id, LoginAttempt.is_simulated.is_(False))
            .order_by(LoginAttempt.created_at.desc())
            .limit(10)
        ).all()
        recent_logins = []
        latest_v2 = {}
        for attempt, assessment in login_rows:
            risk_v2 = ((assessment.explanation or {}).get("risk_engine_v2") if assessment else None) or {}
            if not latest_v2 and risk_v2:
                latest_v2 = risk_v2
            recent_logins.append({
                "at": attempt.created_at.isoformat(),
                "method": attempt.method,
                "status": attempt.status,
                "risk_score": risk_v2.get("score"),
                "risk_level": risk_v2.get("level"),
                "decision": risk_v2.get("decision"),
            })

        grounded = payload.model_copy(update={
            "score": latest_v2.get("score"),
            "risk_level": {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}.get(latest_v2.get("level")),
            "action": {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}.get(latest_v2.get("decision")),
            "explanation": latest_v2.get("explanation", "Latest Risk Engine V4 assessment") if latest_v2 else None,
            "engine": "GEMINI AI" if latest_v2 else None,
        })
        credential_counts = {
            str(status): int(count)
            for status, count in db.execute(
                select(Credential.status, func.count())
                .where(Credential.user_id == user_id)
                .group_by(Credential.status)
            ).all()
        }
        device_count = db.scalar(
            select(func.count()).select_from(Device).where(Device.user_id == user_id)
        ) or 0
        active_session_count = db.scalar(
            select(func.count()).select_from(UserSession).where(
                UserSession.user_id == user_id,
                UserSession.revoked_at.is_(None),
                UserSession.expires_at > now,
            )
        ) or 0
        recent_sessions = db.scalars(
            select(UserSession)
            .where(UserSession.user_id == user_id)
            .order_by(UserSession.created_at.desc())
            .limit(5)
        ).all()
        unread_alert_count = db.scalar(
            select(func.count()).select_from(SecurityAlert).where(
                SecurityAlert.user_id == user_id,
                SecurityAlert.is_read.is_(False),
            )
        ) or 0
        recent_alerts = db.scalars(
            select(SecurityAlert)
            .where(SecurityAlert.user_id == user_id)
            .order_by(SecurityAlert.created_at.desc())
            .limit(5)
        ).all()
        account_context = {
            "scope": "authenticated_account_only",
            "account": {
                "role": auth.user.role,
                "status": auth.user.status,
                "email_verified": auth.user.email_verified,
            },
            "passkeys": credential_counts,
            "devices": {"count": int(device_count)},
            "sessions": {
                "active_count": int(active_session_count),
                "recent": [
                    {
                        "current": session.id == auth.session.id,
                        "active": session.revoked_at is None and session.expires_at > now,
                        "risk_level": session.risk_level,
                        "step_up_completed": session.step_up_completed,
                        "created_at": session.created_at.isoformat(),
                        "last_active_at": session.last_active_at.isoformat(),
                        "expires_at": session.expires_at.isoformat(),
                    }
                    for session in recent_sessions
                ],
            },
            "recent_login_activity": recent_logins,
            "security_alerts": {
                "unread_count": int(unread_alert_count),
                "recent": [
                    {
                        "type": alert.type,
                        "severity": alert.severity,
                        "read": alert.is_read,
                        "created_at": alert.created_at.isoformat(),
                    }
                    for alert in recent_alerts
                ],
            },
        }
        grounded.history = list(grounded.history)
        chat = GeminiRiskChat(api_key, settings.gemini_model)
        tool_executor = RiskChatDatabaseTools(
            db,
            user_id=user_id,
            current_session_id=auth.session.id,
        ).execute
        if hasattr(chat, "answer_with_suggestions"):
            answer, suggested_questions = chat.answer_with_suggestions(
                grounded, account_context=account_context, tool_executor=tool_executor
            )
        else:  # Compatibility for existing integrations that provide answer() only.
            answer = chat.answer(grounded, account_context=account_context, tool_executor=tool_executor)
            suggested_questions = []
    except RiskChatUnavailable as exc:
        raise HTTPException(status_code=503, detail=exc.error_code) from exc
    db.add(AuditLog(actor_id=auth.user.id, action="ai_recommendation_generated", entity_type="security_copilot", entity_id=None, ip_address=client_ip(request), details={"provider": "gemini"}))
    db.commit()
    return RiskChatResponse(answer=answer, suggested_questions=suggested_questions)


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
        response_language=request.headers.get("accept-language", "en"),
    )
    score = int(evaluation["score"])
    level = {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}[evaluation["level"]]
    action = {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}[evaluation["effective_decision"]]
    db_risk_level = {"LOW": "low", "GUARDED": "medium", "HIGH": "medium", "CRITICAL": "high"}[evaluation["level"]]
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy = integration["risk_policy"]
    explanation = str(evaluation["explanation"])
    from app.services.risk_evidence import finalize_location_baseline
    location_evidence = evaluation.get("location_evidence") or {}
    baseline_updated = finalize_location_baseline(
        location_evidence,
        authentication_method="passkey",
        security_gate_passed=True,
        accepted=action == "ALLOW",
        engine_mode=str(evaluation.get("engine_mode", "OBSERVE")),
        proposed_action=str(evaluation.get("recommended_action", evaluation.get("decision", "ALLOW"))),
        actual_decision=action,
        now=now,
    )
    evaluation["location_evidence"] = location_evidence
    features = {"risk_engine_v2": evaluation, "signals": evaluation["signals"]}
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[action]
    attempt.completed_at = now
    assessment = RiskAssessment(
        id=uuid4(), login_attempt_id=attempt.id, model_id=active_model_id,
        policy_id=active_policy.id if active_policy else None,
        v2_score_fraction=score / 100,
        risk_level=db_risk_level, decision=ACTION_TO_DB[action],
        features=features,
        explanation={"summary": explanation, "engine": "RISK ENGINE V4.1 + GEMINI AI SCORING", "risk_engine_v2": evaluation},
    )
    db.add(assessment)
    db.add(AuditLog(actor_id=auth.user.id, action="risk_engine_v2_evaluated", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={"score": score, "decision": evaluation["decision"], "ai_status": evaluation["ai_status"], "config_version": evaluation["config_version"]}))
    if baseline_updated:
        db.add(AuditLog(
            actor_id=auth.user.id,
            action="risk_engine_v3_location_baseline_updated",
            entity_type="login_attempt",
            entity_id=str(attempt.id),
            ip_address=client_ip(request),
            details={
                "rule_id": location_evidence.get("rule_id"),
                "score": location_evidence.get("score"),
                "normalized_location_id": location_evidence.get("normalized_location_id"),
                "evidence_status": location_evidence.get("evidence_status"),
                "provider": location_evidence.get("provider"),
                "reason": location_evidence.get("reason"),
                "proposed_decision": location_evidence.get("proposed_decision"),
                "actual_decision": action,
                "baseline_update_status": location_evidence.get("baseline_update_status"),
            },
        ))
    if action in {"STEP_UP", "BLOCK"}:
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(),
                user_id=payload.user_id,
                risk_assessment_id=assessment.id,
                type="high_risk_login",
                severity="warning" if action == "STEP_UP" else "critical",
                message=f"{'Additional verification required' if action == 'STEP_UP' else 'High-risk login blocked'} by Risk Engine V4: {explanation}",
            ), notify_admins=True
        )
    db.commit()
    return RiskEvaluationResponse(
        score=score, risk_level=level, action=action,
        explanation=explanation, engine="RISK ENGINE V4.1 + GEMINI AI SCORING", risk_v2=evaluation,
    )
