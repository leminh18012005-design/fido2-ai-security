from datetime import datetime, timezone
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.risk_constants import RISK_SCORE_MAX
from app.models.entities import AuditLog, Credential, Device, DeviceSecurityEvent, LoginAttempt, RiskAssessment, RiskEngineV2Policy, RiskPolicy, SecurityAlert, UserSession
from app.services.notifications import persist_security_alert
from app.security import AuthenticatedUser, clear_auth_cookie, get_current_auth
from app.schemas.admin import LockdownRequest
from app.utils.request import client_ip
from app.models.entities import AuditLog

router = APIRouter(prefix="/security", tags=["security center"])


class DeviceRename(BaseModel):
    device_name: str = Field(min_length=1, max_length=100)


@router.get("/overview")
def overview(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    devices = db.scalars(select(Device).where(Device.user_id == auth.user.id).order_by(Device.last_seen_at.desc())).all()
    now = datetime.now(timezone.utc)
    rows = []
    total_assessments = 0
    flagged_devices = 0
    for device in devices:
        recognized = db.scalar(select(LoginAttempt.id).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id, LoginAttempt.status == "success").limit(1)) is not None
        assessments = db.execute(
            select(LoginAttempt, RiskAssessment)
            .join(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
            .where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id, LoginAttempt.is_simulated.is_(False), RiskAssessment.explanation["risk_engine_v2"].is_not(None))
            .order_by(RiskAssessment.created_at.desc())
            .limit(10)
        ).all()
        total_assessments += len(assessments)
        risk_history = []
        for attempt, assessment in assessments:
            v2 = (assessment.explanation or {}).get("risk_engine_v2") or {}
            risk_history.append({"id": str(assessment.id), "score": v2.get("score"), "score_available": v2.get("score_available") is True, "score_max": v2.get("score_max", RISK_SCORE_MAX), "level": v2.get("level"), "decision": v2.get("effective_decision", v2.get("decision")), "recommended_action": v2.get("recommended_action", v2.get("decision")), "ai_status": v2.get("ai_status", "UNAVAILABLE"), "ai_suggested_score": v2.get("ai_suggested_score"), "ai_suggested_group_scores": v2.get("ai_suggested_group_scores", {}), "ai_suggested_action": v2.get("ai_suggested_action"), "ai_score_source": v2.get("ai_score_source"), "ai_reasoning": v2.get("ai_reasoning"), "config_version": v2.get("config_version"), "factors": v2.get("factors", []), "signals": v2.get("signals", {}), "created_at": assessment.created_at, "status": attempt.status})
        latest_risk = risk_history[0] if risk_history else None
        needs_review = bool(latest_risk and latest_risk["recommended_action"] in {"STEP_UP", "BLOCK"})
        flagged_devices += int(needs_review)
        inactive = (now - device.last_seen_at).total_seconds() > 30 * 86400
        rows.append({"id": str(device.id), "name": device.device_name, "os": device.os, "browser": device.browser, "device_type": device.device_type, "identity_method": "Per-account User-Agent digest; browsers may share this signature, so it is not an exact physical-device identity.", "last_ip": str(device.last_ip) if device.last_ip else None, "first_seen_at": device.first_seen_at, "last_seen_at": device.last_seen_at, "login_count": device.login_count, "recognized": recognized, "inactive": inactive, "needs_review": needs_review, "last_risk": latest_risk, "risk_history": risk_history})
    active_sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None), UserSession.expires_at > now)) or 0
    account_assessments = db.execute(select(LoginAttempt, RiskAssessment).join(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.is_simulated.is_(False), RiskAssessment.explanation["risk_engine_v2"].is_not(None)).order_by(RiskAssessment.created_at.desc()).limit(10)).all()
    recent_risk = []
    for attempt, assessment in account_assessments:
        v2 = (assessment.explanation or {}).get("risk_engine_v2") or {}
        user_risk = dict(v2)
        user_visible_ai_fields = (
            "ai_status",
            "ai_model",
            "ai_prompt_version",
            "ai_explanation",
            "ai_reasoning",
            "ai_confidence",
            "ai_suggested_score",
            "ai_suggested_group_scores",
            "ai_suggested_rule_codes",
            "ai_suggested_action",
            "ai_score_source",
        )
        for key in tuple(user_risk):
            if key.startswith("ai_") and key not in user_visible_ai_fields:
                user_risk.pop(key, None)
        for key in user_visible_ai_fields:
            if key in v2:
                user_risk[key] = v2[key]
        recent_risk.append({"id": str(assessment.id), "created_at": assessment.created_at, "method": attempt.method, "status": attempt.status, "score": v2.get("score"), "score_available": v2.get("score_available") is True, "level": v2.get("level"), "decision": v2.get("effective_decision", v2.get("decision")), "recommended_action": v2.get("recommended_action", v2.get("decision")), "risk_v2": user_risk, "config_version": v2.get("config_version")})
    return {"devices": rows, "active_sessions": active_sessions, "risk_assessment_count": total_assessments, "flagged_devices": flagged_devices, "recent_risk_assessments": recent_risk}


@router.get("/scoring-methodology")
def scoring_methodology(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    from app.services.risk_v2 import RULE_CATALOG, effective_risk_config
    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    config = effective_risk_config(policy.config if policy else {})
    return {"risk_engine_v2_config": config, "risk_engine_v2_rule_catalog": RULE_CATALOG, "source": "backend"}


@router.get("/behavioral-analysis")
def behavioral_analysis(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    attempts = db.scalars(select(LoginAttempt).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.is_simulated.is_(False)).order_by(LoginAttempt.created_at.desc()).limit(500)).all()
    successful = [a for a in attempts if a.status == "success"]
    failed = [a for a in attempts if a.status == "failed"]
    hours = {}
    for attempt in successful:
        hours[attempt.created_at.hour] = hours.get(attempt.created_at.hour, 0) + 1
    return {"sample_size": len(attempts), "successful": len(successful), "failed": len(failed), "usual_login_hours_utc": sorted(hours, key=hours.get, reverse=True)[:5], "confidence": round(min(1, len(attempts) / 30), 3), "note": "Derived from the most recent 500 non-simulated account login records; no geographic inference is made."}


@router.get("/recommendations")
def recommendations(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    devices = db.scalars(select(Device).where(Device.user_id == auth.user.id)).all()
    active_sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None))) or 0
    result = []
    for device in devices:
        recognized = db.scalar(select(LoginAttempt.id).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id, LoginAttempt.status == "success").limit(1)) is not None
        latest = db.execute(select(RiskAssessment.explanation, LoginAttempt.status).join(LoginAttempt, LoginAttempt.id == RiskAssessment.login_attempt_id).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id, LoginAttempt.is_simulated.is_(False), RiskAssessment.explanation["risk_engine_v2"].is_not(None)).order_by(RiskAssessment.created_at.desc()).limit(1)).first()
        v2 = ((latest[0] or {}).get("risk_engine_v2") if latest else None) or {}
        if v2.get("decision") in {"STEP_UP", "BLOCK"}:
            result.append({"kind": "review_risk", "device_id": str(device.id), "message": f"Recent Risk Engine V4 assessment: {v2.get('level')} ({v2.get('score')}/{v2.get('score_max', RISK_SCORE_MAX)} points), decision {v2.get('decision')}."})
        elif not recognized:
            result.append({"kind": "review_device", "device_id": str(device.id), "message": "Review this newly observed device."})
    if active_sessions > 5:
        result.append({"kind": "review_sessions", "message": f"Review {active_sessions} active sessions for devices you no longer use."})
    return {"items": result}


@router.get("/audit-logs")
def audit_logs(limit: int = Query(50, ge=1, le=100), offset: int = Query(0, ge=0), auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    from app.models.entities import AuditLog
    rows = db.scalars(select(AuditLog).where(AuditLog.actor_id == auth.user.id).order_by(AuditLog.created_at.desc()).offset(offset).limit(limit)).all()
    return {"items": [{"id": row.id, "action": row.action, "entity_type": row.entity_type, "entity_id": row.entity_id, "details": row.details, "created_at": row.created_at} for row in rows], "limit": limit, "offset": offset}


@router.get("/devices/{device_id}")
def device_details(device_id: UUID, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device not found")
    events = db.scalars(select(DeviceSecurityEvent).where(DeviceSecurityEvent.user_id == auth.user.id, DeviceSecurityEvent.device_id == device.id).order_by(DeviceSecurityEvent.occurred_at.desc()).limit(100)).all()
    attempts = db.scalars(select(LoginAttempt).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id).order_by(LoginAttempt.created_at.desc()).limit(100)).all()
    credentials = db.scalars(select(Credential).where(Credential.user_id == auth.user.id, Credential.registered_device_id == device.id)).all()
    sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.device_id == device.id, UserSession.revoked_at.is_(None))) or 0
    recognized = db.scalar(select(LoginAttempt.id).where(LoginAttempt.user_id == auth.user.id, LoginAttempt.device_id == device.id, LoginAttempt.status == "success").limit(1)) is not None
    return {"id": str(device.id), "name": device.device_name, "os": device.os, "browser": device.browser, "device_type": device.device_type, "identity_method": "Per-account User-Agent digest; browsers may share this signature, so it is not an exact physical-device identity.", "last_ip": str(device.last_ip) if device.last_ip else None, "first_seen_at": device.first_seen_at, "last_seen_at": device.last_seen_at, "login_count": device.login_count, "recognized": recognized, "user_agents": list(dict.fromkeys(a.user_agent for a in attempts if a.user_agent)), "ip_history": list(dict.fromkeys(str(a.ip_address) for a in attempts)), "credentials": [{"id": str(c.id), "nickname": c.nickname, "status": c.status, "created_at": c.created_at, "last_used_at": c.last_used_at} for c in credentials], "active_sessions": sessions, "events": [{"type": e.event_type, "details": e.details, "occurred_at": e.occurred_at} for e in events]}


@router.patch("/devices/{device_id}")
def rename_device(device_id: UUID, payload: DeviceRename, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device not found")
    device.device_name = payload.device_name.strip()
    db.add(DeviceSecurityEvent(id=uuid4(), user_id=auth.user.id, device_id=device.id, event_type="renamed", details={"name": device.device_name}))
    db.add(AuditLog(actor_id=auth.user.id, action="device_renamed", entity_type="device", entity_id=str(device.id), ip_address=client_ip(request), details={}))
    db.commit()
    return {"success": True, "device_id": str(device.id), "device_name": device.device_name}


@router.post("/lockdown", summary="Emergency revoke device or account credentials and sessions")
def emergency_lockdown(payload: LockdownRequest, request: Request, response: Response, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    if payload.scope == "device":
        devices = db.scalars(select(Device).where(Device.id == payload.device_id, Device.user_id == auth.user.id).with_for_update()).all()
        if not devices:
            raise HTTPException(status_code=404, detail="Device not found")
    else:
        devices = db.scalars(select(Device).where(Device.user_id == auth.user.id).with_for_update()).all()
    device_ids = [device.id for device in devices]
    now = datetime.now(timezone.utc)
    credential_query = select(Credential).where(Credential.user_id == auth.user.id, Credential.status == "active")
    session_query = select(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None))
    if payload.scope == "device":
        credential_query = credential_query.where(Credential.registered_device_id == payload.device_id)
        session_query = session_query.where(UserSession.device_id == payload.device_id)
    credentials = db.scalars(credential_query.with_for_update()).all()
    sessions = db.scalars(session_query.with_for_update()).all()
    for credential in credentials:
        credential.status = "revoked"
        credential.revoked_at = now
    for session in sessions:
        session.revoked_at = now
        session.revoked_reason = "emergency_lockdown"
    for device in devices:
        db.add(DeviceSecurityEvent(id=uuid4(), user_id=auth.user.id, device_id=device.id, event_type="emergency_lockdown", details={"scope": payload.scope, "reason": payload.reason}))
    persist_security_alert(db, SecurityAlert(id=uuid4(), user_id=auth.user.id, type="account_locked", severity="critical", message=f"Emergency {payload.scope} lockdown completed."), notify_admins=False)
    db.add(AuditLog(actor_id=auth.user.id, action="emergency_lockdown", entity_type="device" if payload.scope == "device" else "user", entity_id=str(payload.device_id) if payload.device_id else str(auth.user.id), ip_address=client_ip(request), details={"scope": payload.scope, "device_ids": [str(value) for value in device_ids], "sessions_revoked": len(sessions), "credentials_revoked": len(credentials), "reason": payload.reason}))
    db.commit()
    if payload.scope == "account" or auth.session.device_id in device_ids:
        clear_auth_cookie(response)
    return {"success": True, "scope": payload.scope, "devices_affected": len(devices), "sessions_revoked": len(sessions), "credentials_revoked": len(credentials), "reauthentication_required": payload.scope == "account" or auth.session.device_id in device_ids}
