from datetime import datetime, timezone
from datetime import date
from pathlib import Path
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Request, UploadFile, File, Response
from fastapi.responses import FileResponse
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.entities import (
    AuditLog,
    Credential,
    Device,
    LoginAttempt,
    RiskAssessment,
    SecurityAlert,
    UserSession,
)
from app.services.notifications import persist_security_alert
from app.security import AuthenticatedUser, get_current_auth
from app.utils.request import client_ip
from app.models.entities import UserAccountExtension
from app.schemas.account import ProfileUpdateRequest
from app.services.account_schema import require_account_schema, requires_password_setup
from app.services.avatar_storage import InvalidAvatar, avatar_path, delete_avatar, save_avatar
from app.config import get_settings

router = APIRouter(tags=["user security"])


def _audit(db: Session, actor_id: UUID, action: str, entity_type: str, entity_id: str, request: Request) -> None:
    db.add(
        AuditLog(
            actor_id=actor_id,
            action=action,
            entity_type=entity_type,
            entity_id=entity_id,
            ip_address=client_ip(request),
            details={},
        )
    )


@router.get("/auth/me", summary="Get the authenticated user profile")
def current_user(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    user = auth.user
    return {
        "id": str(user.id),
        "username": user.username,
        "email": user.email,
        "display_name": user.display_name,
        "role": user.role,
        "status": user.status,
        "session_id": str(auth.session.id),
        "requires_password_setup": requires_password_setup(db, user.id),
    }


def _age(birth_date: date | None) -> int | None:
    if birth_date is None:
        return None
    today = date.today()
    return today.year - birth_date.year - ((today.month, today.day) < (birth_date.month, birth_date.day))


def _profile_data(user, extension: UserAccountExtension | None) -> dict[str, object]:
    return {
        "id": str(user.id), "username": user.username, "email": user.email,
        "display_name": user.display_name, "role": user.role,
        "contact_email": extension.contact_email if extension else None,
        "birth_date": extension.birth_date.isoformat() if extension and extension.birth_date else None,
        "age": _age(extension.birth_date if extension else None),
        "gender": extension.gender if extension else None,
        "country": extension.country if extension else None,
        "city": extension.city if extension else None, "bio": extension.bio if extension else None,
        "phone": extension.phone if extension else None,
        "phone_verified": bool(extension.phone_verified) if extension else False,
        "avatar_url": "/profile/avatar" if extension and extension.avatar_key else None,
        "google_linked": bool(extension and extension.google_sub),
    }


@router.get("/profile")
def get_profile(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    require_account_schema(db)
    extension = db.get(UserAccountExtension, auth.user.id)
    data = _profile_data(auth.user, extension)
    data["requires_password_setup"] = requires_password_setup(db, auth.user.id)
    return data


@router.patch("/profile")
def update_profile(payload: ProfileUpdateRequest, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    require_account_schema(db)
    extension = db.get(UserAccountExtension, auth.user.id)
    if extension is None:
        extension = UserAccountExtension(user_id=auth.user.id)
        db.add(extension)
    values = payload.model_dump(exclude_unset=True)
    if "display_name" in values:
        auth.user.display_name = values.pop("display_name").strip()
    if "contact_email" in values and values["contact_email"] is not None:
        values["contact_email"] = str(values["contact_email"]).lower()
    if "phone" in values and values["phone"] != extension.phone:
        extension.phone_verified = False
    for key, value in values.items():
        setattr(extension, key, value)
    extension.updated_at = datetime.now(timezone.utc)
    _audit(db, auth.user.id, "profile_updated", "user", str(auth.user.id), request)
    db.commit()
    return _profile_data(auth.user, extension)


@router.post("/profile/avatar")
async def upload_profile_avatar(request: Request, file: UploadFile = File(...), auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    require_account_schema(db)
    raw = await file.read(get_settings().avatar_max_size_bytes + 1)
    await file.close()
    try:
        new_key = save_avatar(raw)
    except InvalidAvatar as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    extension = db.get(UserAccountExtension, auth.user.id)
    if extension is None:
        extension = UserAccountExtension(user_id=auth.user.id)
        db.add(extension)
    old_key = extension.avatar_key
    extension.avatar_key = new_key
    extension.updated_at = datetime.now(timezone.utc)
    try:
        db.commit()
    except Exception:
        db.rollback()
        delete_avatar(new_key)
        raise
    delete_avatar(old_key)
    return {"success": True, "avatar_url": "/profile/avatar"}


@router.get("/profile/avatar")
def get_profile_avatar(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    require_account_schema(db)
    extension = db.get(UserAccountExtension, auth.user.id)
    path = avatar_path(extension.avatar_key if extension else None)
    if path is None or not path.is_file():
        raise HTTPException(status_code=404, detail="AVATAR_NOT_FOUND")
    return FileResponse(path, media_type="image/webp", headers={"Cache-Control": "private, max-age=300"})


@router.delete("/profile/avatar")
def remove_profile_avatar(request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, bool]:
    require_account_schema(db)
    extension = db.get(UserAccountExtension, auth.user.id)
    if extension is None or extension.avatar_key is None:
        return {"success": True}
    old_key = extension.avatar_key
    extension.avatar_key = None
    extension.updated_at = datetime.now(timezone.utc)
    _audit(db, auth.user.id, "profile_avatar_removed", "user", str(auth.user.id), request)
    db.commit()
    delete_avatar(old_key)
    return {"success": True}


@router.get("/dashboard", summary="Get summary counts for the current user")
def user_dashboard(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    user_id = auth.user.id
    passkeys = db.scalar(select(func.count()).select_from(Credential).where(Credential.user_id == user_id, Credential.status == "active")) or 0
    devices = db.scalar(select(func.count()).select_from(Device).where(Device.user_id == user_id)) or 0
    sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.user_id == user_id, UserSession.revoked_at.is_(None), UserSession.expires_at > datetime.now(timezone.utc))) or 0
    latest_login = db.scalar(select(LoginAttempt.created_at).where(LoginAttempt.user_id == user_id, LoginAttempt.status == "success").order_by(LoginAttempt.created_at.desc()).limit(1))
    alerts = db.scalar(select(func.count()).select_from(SecurityAlert).where(SecurityAlert.user_id == user_id, SecurityAlert.is_read.is_(False))) or 0
    return {"passkeys": passkeys, "devices": devices, "active_sessions": sessions, "last_successful_login": latest_login, "unread_alerts": alerts}


@router.get("/auth/passkeys", summary="List the current user's passkeys")
def list_passkeys(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.execute(
        select(Credential, Device.device_name)
        .outerjoin(Device, Device.id == Credential.registered_device_id)
        .where(Credential.user_id == auth.user.id)
        .order_by(Credential.created_at.desc())
    ).all()
    return [
        {
            "id": str(row.id),
            "nickname": row.nickname,
            "device": device_name,
            "created_at": row.created_at,
            "last_used_at": row.last_used_at,
            "status": row.status,
            "attachment": row.attachment,
            "device_type": row.credential_device_type,
            "backup_eligible": row.backup_eligible,
        }
        for row, device_name in rows
    ]


@router.patch("/auth/passkeys/{credential_id}", summary="Rename a passkey")
def rename_passkey(credential_id: UUID, payload: dict[str, str], auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    name = payload.get("nickname", "").strip()
    if not name or len(name) > 100:
        raise HTTPException(status_code=422, detail="Passkey name must contain 1 to 100 characters")
    row = db.scalar(select(Credential).where(Credential.id == credential_id, Credential.user_id == auth.user.id))
    if row is None:
        raise HTTPException(status_code=404, detail="Passkey was not found")
    row.nickname = name
    db.commit()
    return {"success": True, "id": str(row.id), "nickname": row.nickname}


@router.delete("/auth/passkeys/{credential_id}", summary="Revoke a passkey")
def revoke_passkey(credential_id: UUID, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    row = db.scalar(select(Credential).where(Credential.id == credential_id, Credential.user_id == auth.user.id, Credential.status == "active"))
    if row is None:
        raise HTTPException(status_code=404, detail="Active passkey was not found")
    active_count = db.scalar(select(func.count()).select_from(Credential).where(Credential.user_id == auth.user.id, Credential.status == "active")) or 0
    if active_count <= 1:
        raise HTTPException(status_code=409, detail="Register another passkey before revoking the last one")
    row.status = "revoked"
    row.revoked_at = datetime.now(timezone.utc)
    persist_security_alert(db, SecurityAlert(id=uuid4(), user_id=auth.user.id, type="passkey_revoked", severity="warning", message="A passkey was revoked."), notify_admins=False)
    _audit(db, auth.user.id, "passkey_revoked", "credential", str(row.id), request)
    db.commit()
    return {"success": True, "message": "Passkey revoked"}


@router.get("/devices", summary="List the current user's devices")
def list_devices(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(Device).where(Device.user_id == auth.user.id).order_by(Device.last_seen_at.desc())).all()
    return [{"id": str(row.id), "device_name": row.device_name, "device_type": row.device_type, "os": row.os, "browser": row.browser, "is_trusted": row.is_trusted, "last_ip": str(row.last_ip) if row.last_ip else None, "last_seen_at": row.last_seen_at, "login_count": row.login_count} for row in rows]


@router.patch("/devices/{device_id}/trust", summary="Trust or untrust a device")
def set_device_trust(device_id: UUID, payload: dict[str, bool], request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device was not found")
    device.is_trusted = bool(payload.get("is_trusted", False))
    _audit(db, auth.user.id, "device_trust_changed", "device", str(device.id), request)
    db.commit()
    return {"success": True, "device_id": str(device.id), "is_trusted": device.is_trusted}


@router.delete("/devices/{device_id}", summary="Revoke device sessions")
def revoke_device(device_id: UUID, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == auth.user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device was not found")
    now = datetime.now(timezone.utc)
    db.query(UserSession).filter(UserSession.device_id == device.id, UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None)).update({"revoked_at": now, "revoked_reason": "device_revoked"}, synchronize_session=False)
    device.is_trusted = False
    _audit(db, auth.user.id, "device_sessions_revoked", "device", str(device.id), request)
    db.commit()
    return {"success": True, "message": "Active sessions for this device were revoked"}


@router.get("/sessions", summary="List the current user's sessions")
def list_sessions(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(UserSession).where(UserSession.user_id == auth.user.id).order_by(UserSession.created_at.desc())).all()
    now = datetime.now(timezone.utc)
    return [{"id": str(row.id), "ip_address": str(row.ip_address) if row.ip_address else None, "user_agent": row.user_agent, "risk_level": row.risk_level, "step_up_completed": row.step_up_completed, "created_at": row.created_at, "last_active_at": row.last_active_at, "expires_at": row.expires_at, "active": row.revoked_at is None and row.expires_at > now, "current": row.id == auth.session.id} for row in rows]


@router.delete("/sessions/{session_id}", summary="Revoke one of the current user's sessions")
def revoke_session(session_id: UUID, request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    row = db.scalar(select(UserSession).where(UserSession.id == session_id, UserSession.user_id == auth.user.id))
    if row is None:
        raise HTTPException(status_code=404, detail="Session was not found")
    row.revoked_at = datetime.now(timezone.utc)
    row.revoked_reason = "user_revoked"
    _audit(db, auth.user.id, "session_revoked", "session", str(row.id), request)
    db.commit()
    return {"success": True, "message": "Session revoked"}


@router.post("/sessions/logout-all", summary="Revoke every session for the current user")
def revoke_all_sessions(request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    now = datetime.now(timezone.utc)
    db.query(UserSession).filter(UserSession.user_id == auth.user.id, UserSession.revoked_at.is_(None)).update({"revoked_at": now, "revoked_reason": "logout_all"}, synchronize_session=False)
    _audit(db, auth.user.id, "sessions_revoked_all", "user", str(auth.user.id), request)
    db.commit()
    return {"success": True, "message": "All sessions were revoked"}


@router.get("/security/login-history", summary="List the current user's login history")
def login_history(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.execute(
        select(LoginAttempt, RiskAssessment)
        .outerjoin(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
        .where(LoginAttempt.user_id == auth.user.id)
        .order_by(LoginAttempt.created_at.desc())
        .limit(100)
    ).all()
    return [{"id": str(attempt.id), "created_at": attempt.created_at, "ip_address": str(attempt.ip_address), "user_agent": attempt.user_agent, "city": attempt.city, "country_code": attempt.country_code, "method": attempt.method, "status": attempt.status, "is_simulated": attempt.is_simulated, "risk_score": float(assessment.risk_score) if assessment else None, "risk_level": assessment.risk_level.upper() if assessment else None, "decision": {"allow": "ALLOW", "step_up": "STEP_UP", "deny": "BLOCK"}.get(assessment.decision) if assessment else None} for attempt, assessment in rows]


@router.get("/security/alerts", summary="List the current user's security alerts")
def list_alerts(auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(SecurityAlert).where(SecurityAlert.user_id == auth.user.id).order_by(SecurityAlert.created_at.desc()).limit(100)).all()
    return [{"id": str(row.id), "type": row.type, "severity": row.severity, "message": row.message, "is_read": row.is_read, "created_at": row.created_at, "resolved_at": row.resolved_at} for row in rows]


@router.patch("/security/alerts/{alert_id}/read", summary="Mark a security alert as read")
def mark_alert_read(alert_id: UUID, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, object]:
    alert = db.scalar(select(SecurityAlert).where(SecurityAlert.id == alert_id, SecurityAlert.user_id == auth.user.id))
    if alert is None:
        raise HTTPException(status_code=404, detail="Alert was not found")
    alert.is_read = True
    db.commit()
    return {"success": True, "alert_id": str(alert.id), "is_read": alert.is_read}
