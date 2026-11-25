from datetime import datetime, timezone
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.entities import AuditLog, Credential, Device, DeviceSecurityEvent, DeviceTrustPolicy, DeviceTrustScore, LoginAttempt, SecurityAlert, UserSession
from app.services.notifications import persist_security_alert
from app.security import AuthenticatedUser, clear_auth_cookie, get_current_auth
from app.schemas.admin import LockdownRequest
from app.services.device_trust import calculate_device_trust
from app.services.device_lifecycle import lifecycle_assessment
from app.utils.request import client_ip
from app.models.entities import AuditLog

router = APIRouter(prefix="/security", tags=["security center"])


class DeviceRename(BaseModel):
    device_name: str = Field(min_length=1, max_length=100)


@router.get("/overview")
def overview(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    devices = db.scalars(select(Device).where(Device.user_id == auth.user.id).order_by(Device.last_seen_at.desc())).all()
    policy = db.scalar(select(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True)).limit(1))
    rows = []
    now = datetime.now(timezone.utc)
    for device in devices:
        history_rows = db.scalars(select(DeviceTrustScore).where(DeviceTrustScore.user_id == auth.user.id, DeviceTrustScore.device_id == device.id).order_by(DeviceTrustScore.calculated_at.desc()).limit(2)).all()
        latest = history_rows[0] if history_rows else None
        if latest is None:
            score = calculate_device_trust(db, device)
            snapshot = {"score": score["score"], "level": score["level"], "confidence": score["confidence"], "factors": score["factors"], "calculated_at": None}
        else:
            snapshot = {"score": latest.score, "level": latest.level, "confidence": float(latest.confidence), "factors": latest.factors, "calculated_at": latest.calculated_at}
        lifecycle = lifecycle_assessment(
            last_seen_at=device.last_seen_at,
            trust_score=int(snapshot["score"]),
            latest_score=latest.score if latest else None,
            previous_score=history_rows[1].score if len(history_rows) > 1 else None,
            inactive_after_days=policy.inactive_after_days if policy else 30,
            suspicious_drop_points=policy.suspicious_drop_points if policy else 20,
            min_trust_score=policy.min_device_trust_score if policy else 40,
            now=now,
        )
        rows.append({"id": str(device.id), "name": device.device_name, "os": device.os, "browser": device.browser, "device_type": device.device_type, "identity_method": "Per-account User-Agent digest; browsers may share this signature, so it is not an exact physical-device identity.", "last_ip": str(device.last_ip) if device.last_ip else None, "first_seen_at": device.first_seen_at, "last_seen_at": device.last_seen_at, "login_count": device.login_count, "trusted": device.is_trusted, "trust": snapshot, "lifecycle": lifecycle})
    return {"devices": rows, "active_sessions": db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None), UserSession.expires_at > now)) or 0}


@router.get("/trust-graph")
def trust_graph(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    devices = db.scalars(select(Device).where(Device.user_id == auth.user.id)).all()
    return {"nodes": [{"id": str(d.id), "label": d.device_name or d.device_type or "Device", "kind": "device", "trusted": d.is_trusted} for d in devices], "edges": []}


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
    policy = db.scalar(select(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True)).limit(1))
    active_sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None))) or 0
    result = []
    for d in devices:
        scores = db.scalars(select(DeviceTrustScore).where(DeviceTrustScore.user_id == auth.user.id, DeviceTrustScore.device_id == d.id).order_by(DeviceTrustScore.calculated_at.desc()).limit(2)).all()
        current = int(scores[0].score) if scores else int(calculate_device_trust(db, d)["score"])
        lifecycle = lifecycle_assessment(last_seen_at=d.last_seen_at, trust_score=current, latest_score=scores[0].score if scores else None, previous_score=scores[1].score if len(scores) > 1 else None, inactive_after_days=policy.inactive_after_days if policy else 30, suspicious_drop_points=policy.suspicious_drop_points if policy else 20, min_trust_score=policy.min_device_trust_score if policy else 40)
        if lifecycle["recommendation"]:
            result.append({"kind": lifecycle["state"], "device_id": str(d.id), "message": lifecycle["recommendation"]})
        elif not d.is_trusted and d.login_count > 0:
            result.append({"kind": "review_device", "device_id": str(d.id), "message": "Review this recognized device and mark it trusted only if you recognize it."})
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
    return {"id": str(device.id), "name": device.device_name, "os": device.os, "browser": device.browser, "device_type": device.device_type, "identity_method": "Per-account User-Agent digest; browsers may share this signature, so it is not an exact physical-device identity.", "last_ip": str(device.last_ip) if device.last_ip else None, "first_seen_at": device.first_seen_at, "last_seen_at": device.last_seen_at, "login_count": device.login_count, "trusted": device.is_trusted, "user_agents": list(dict.fromkeys(a.user_agent for a in attempts if a.user_agent)), "ip_history": list(dict.fromkeys(str(a.ip_address) for a in attempts)), "credentials": [{"id": str(c.id), "nickname": c.nickname, "status": c.status, "created_at": c.created_at, "last_used_at": c.last_used_at} for c in credentials], "active_sessions": sessions, "events": [{"type": e.event_type, "details": e.details, "occurred_at": e.occurred_at} for e in events]}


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


@router.get("/devices/{device_id}/trust-score")
def trust_score(device_id: UUID, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device not found")
    return calculate_device_trust(db, device)


@router.get("/devices/{device_id}/trust-history")
def trust_history(device_id: UUID, limit: int = Query(100, ge=1, le=500), auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    if db.scalar(select(Device.id).where(Device.id == device_id, Device.user_id == auth.user.id)) is None:
        raise HTTPException(status_code=404, detail="Device not found")
    rows = db.scalars(select(DeviceTrustScore).where(DeviceTrustScore.user_id == auth.user.id, DeviceTrustScore.device_id == device_id).order_by(DeviceTrustScore.calculated_at.desc()).limit(limit)).all()
    return {"items": [{"score": r.score, "level": r.level, "confidence": float(r.confidence), "factors": r.factors, "calculated_at": r.calculated_at} for r in reversed(rows)]}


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
        device.is_trusted = False
        db.add(DeviceSecurityEvent(id=uuid4(), user_id=auth.user.id, device_id=device.id, event_type="emergency_lockdown", details={"scope": payload.scope, "reason": payload.reason}))
    persist_security_alert(db, SecurityAlert(id=uuid4(), user_id=auth.user.id, type="account_locked", severity="critical", message=f"Emergency {payload.scope} lockdown completed."), notify_admins=False)
    db.add(AuditLog(actor_id=auth.user.id, action="emergency_lockdown", entity_type="device" if payload.scope == "device" else "user", entity_id=str(payload.device_id) if payload.device_id else str(auth.user.id), ip_address=client_ip(request), details={"scope": payload.scope, "device_ids": [str(value) for value in device_ids], "sessions_revoked": len(sessions), "credentials_revoked": len(credentials), "reason": payload.reason}))
    db.commit()
    if payload.scope == "account" or auth.session.device_id in device_ids:
        clear_auth_cookie(response)
    return {"success": True, "scope": payload.scope, "devices_affected": len(devices), "sessions_revoked": len(sessions), "credentials_revoked": len(credentials), "reauthentication_required": payload.scope == "account" or auth.session.device_id in device_ids}
