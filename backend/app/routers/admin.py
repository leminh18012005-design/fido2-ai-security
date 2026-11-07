from datetime import datetime, timezone
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.encoders import jsonable_encoder
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.models.entities import (
    AIModel,
    AuditLog,
    Credential,
    Device,
    DeviceTrustPolicy,
    DeviceTrustScore,
    LoginAttempt,
    RiskAssessment,
    RiskFeedback,
    RiskPolicy,
    SecurityPolicyHistory,
    SecurityAlert,
    User,
    UserSession,
)
from app.schemas.admin import AIModelCreate, DeviceTrustPolicyUpdate, RiskFeedbackCreate, RiskPolicyUpdate, UserStatusUpdate
from app.security import AuthenticatedUser, require_admin
from app.utils.request import client_ip
from app.services.device_lifecycle import lifecycle_assessment

router = APIRouter(prefix="/admin", tags=["admin"])


def _adaptive_policy_data(row: DeviceTrustPolicy) -> dict[str, object]:
    return {"id": str(row.id), "name": row.name, "min_device_trust_score": row.min_device_trust_score, "low_trust_action": row.low_trust_action, "high_login_risk_threshold": float(row.high_login_risk_threshold), "high_risk_action": row.high_risk_action, "inactive_after_days": row.inactive_after_days, "suspicious_drop_points": row.suspicious_drop_points, "is_active": row.is_active, "updated_at": row.updated_at}


def _device_security_metrics(db: Session, policy: DeviceTrustPolicy | None = None) -> dict[str, int]:
    now = datetime.now(timezone.utc)
    policy = policy or db.scalar(select(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True)).limit(1))
    inactive_days = policy.inactive_after_days if policy else 30
    drop_points = policy.suspicious_drop_points if policy else 20
    min_score = policy.min_device_trust_score if policy else 40
    devices = db.scalars(select(Device)).all()
    ranked_scores = select(
        DeviceTrustScore.device_id.label("device_id"),
        DeviceTrustScore.score.label("score"),
        func.row_number().over(
            partition_by=DeviceTrustScore.device_id,
            order_by=DeviceTrustScore.calculated_at.desc(),
        ).label("position"),
    ).subquery()
    trust_rows = db.execute(
        select(ranked_scores.c.device_id, ranked_scores.c.score)
        .where(ranked_scores.c.position <= 2)
        .order_by(ranked_scores.c.device_id, ranked_scores.c.position)
    ).all()
    history: dict[UUID, list[int]] = {}
    for device_id, score_value in trust_rows:
        values = history.setdefault(device_id, [])
        if len(values) < 2:
            values.append(score_value)
    suspicious = inactive = trusted = 0
    for device in devices:
        scores = history.get(device.id, [])
        score = scores[0] if scores else 50
        lifecycle = lifecycle_assessment(
            last_seen_at=device.last_seen_at,
            trust_score=score,
            latest_score=scores[0] if scores else None,
            previous_score=scores[1] if len(scores) > 1 else None,
            inactive_after_days=inactive_days,
            suspicious_drop_points=drop_points,
            min_trust_score=min_score,
            now=now,
        )
        suspicious += int(lifecycle["suspicious"])
        inactive += int(lifecycle["inactive"])
        trusted += int(device.is_trusted)
    return {"total_devices": len(devices), "trusted_devices": trusted, "suspicious_devices": suspicious, "inactive_devices": inactive}


def _audit(db: Session, actor: AuthenticatedUser, action: str, entity_type: str, entity_id: str, request: Request, details: dict | None = None) -> None:
    db.add(AuditLog(actor_id=actor.user.id, action=action, entity_type=entity_type, entity_id=entity_id, ip_address=client_ip(request), details=details or {}))


def _alert_summary(db: Session, alert: SecurityAlert) -> dict[str, object]:
    approval_available = False
    if (
        alert.type == "high_risk_login"
        and alert.severity == "warning"
        and alert.resolved_at is None
        and alert.risk_assessment_id
    ):
        assessment = db.get(RiskAssessment, alert.risk_assessment_id)
        if assessment is not None and assessment.explanation and assessment.explanation.get("engine") == "GEMINI AI":
            attempt = db.get(LoginAttempt, assessment.login_attempt_id)
            approval_available = bool(
                attempt
                and not attempt.is_simulated
                and attempt.status == "step_up_required"
                and attempt.device_id
            )
    return {
        "id": str(alert.id),
        "user_id": str(alert.user_id),
        "type": alert.type,
        "severity": alert.severity,
        "message": alert.message,
        "created_at": alert.created_at,
        "resolved_at": alert.resolved_at,
        "approval_available": approval_available,
    }


@router.get("/dashboard", summary="Get live security dashboard metrics")
def dashboard(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    now = datetime.now(timezone.utc)
    total_users = db.scalar(select(func.count()).select_from(User)) or 0
    active_users = db.scalar(select(func.count()).select_from(User).where(User.status == "active")) or 0
    locked_users = db.scalar(select(func.count()).select_from(User).where(User.status == "locked")) or 0
    passkeys = db.scalar(select(func.count()).select_from(Credential).where(Credential.status == "active")) or 0
    sessions = db.scalar(select(func.count()).select_from(UserSession).where(UserSession.revoked_at.is_(None), UserSession.expires_at > now)) or 0
    blocked = db.scalar(select(func.count()).select_from(LoginAttempt).where(LoginAttempt.status == "blocked")) or 0
    step_up = db.scalar(select(func.count()).select_from(LoginAttempt).where(LoginAttempt.status == "step_up_required")) or 0
    recent = db.execute(select(LoginAttempt, RiskAssessment).outerjoin(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id).order_by(LoginAttempt.created_at.desc()).limit(15)).all()
    risk_counts = {level: db.scalar(select(func.count()).select_from(RiskAssessment).where(RiskAssessment.risk_level == level)) or 0 for level in ("low", "medium", "high")}
    alerts = db.scalars(select(SecurityAlert).order_by(SecurityAlert.created_at.desc()).limit(8)).all()
    return {
        "users": {"total": total_users, "active": active_users, "locked": locked_users},
        "passkeys": passkeys,
        "active_sessions": sessions,
        "blocked_logins": blocked,
        "step_up_events": step_up,
        "risk_distribution": risk_counts,
        "device_security": _device_security_metrics(db),
        "recent_logins": [{"id": str(attempt.id), "username": attempt.username_input, "ip_address": str(attempt.ip_address), "status": attempt.status, "created_at": attempt.created_at, "risk_level": assessment.risk_level if assessment else None, "decision": assessment.decision if assessment else None} for attempt, assessment in recent],
        "recent_alerts": [_alert_summary(db, alert) for alert in alerts],
    }


@router.get("/security-dashboard", summary="Get aggregated device trust and lifecycle metrics")
def security_dashboard(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    policy = db.scalar(select(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True)).limit(1))
    return {"generated_at": datetime.now(timezone.utc), "devices": _device_security_metrics(db, policy)}


@router.get("/users", summary="Search and list users")
def list_users(
    search: str | None = Query(default=None, max_length=100),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _: AuthenticatedUser = Depends(require_admin),
    db: Session = Depends(get_db),
) -> list[dict[str, object]]:
    query = select(User).order_by(User.created_at.desc()).limit(limit).offset(offset)
    if search:
        pattern = f"%{search.strip()}%"
        query = query.where((User.username.ilike(pattern)) | (User.email.ilike(pattern)) | (User.display_name.ilike(pattern)))
    rows = db.scalars(query).all()
    return [{"id": str(user.id), "username": user.username, "email": user.email, "display_name": user.display_name, "role": user.role, "status": user.status, "email_verified": user.email_verified, "failed_attempts": user.failed_attempts, "last_login_at": user.last_login_at, "created_at": user.created_at} for user in rows]


@router.patch("/users/{user_id}/status", summary="Change a user's account status")
def update_user_status(user_id: UUID, payload: UserStatusUpdate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    user = db.get(User, user_id)
    if user is None:
        raise HTTPException(status_code=404, detail="User was not found")
    if user.id == actor.user.id and payload.status in {"locked", "disabled"}:
        raise HTTPException(status_code=409, detail="You cannot lock or disable your own admin account")
    previous = user.status
    user.status = payload.status
    if payload.status in {"locked", "disabled"}:
        now = datetime.now(timezone.utc)
        db.query(UserSession).filter(UserSession.user_id == user.id, UserSession.revoked_at.is_(None)).update({"revoked_at": now, "revoked_reason": "account_status_changed"}, synchronize_session=False)
    _audit(db, actor, "user_status_changed", "user", str(user.id), request, {"from": previous, "to": payload.status})
    db.commit()
    return {"success": True, "user_id": str(user.id), "status": user.status}


@router.get("/risk-policies", summary="List risk policies")
def list_risk_policies(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(RiskPolicy).order_by(RiskPolicy.created_at.desc())).all()
    return [{"id": str(row.id), "name": row.name, "allow_threshold": float(row.allow_threshold), "deny_threshold": float(row.deny_threshold), "max_failed_attempts": row.max_failed_attempts, "lockout_minutes": row.lockout_minutes, "step_up_methods": row.step_up_methods, "otp_ttl_seconds": row.otp_ttl_seconds, "session_ttl_minutes": row.session_ttl_minutes, "blocked_countries": row.blocked_countries, "is_active": row.is_active, "updated_at": row.updated_at} for row in rows]


@router.patch("/risk-policies/{policy_id}", summary="Update an existing risk policy")
def update_risk_policy(policy_id: UUID, payload: RiskPolicyUpdate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    policy = db.get(RiskPolicy, policy_id)
    if policy is None:
        raise HTTPException(status_code=404, detail="Risk policy was not found")
    changes = payload.model_dump(exclude_unset=True)
    allow = changes.get("allow_threshold", policy.allow_threshold)
    deny = changes.get("deny_threshold", policy.deny_threshold)
    if allow >= deny:
        raise HTTPException(status_code=422, detail="allow_threshold must be lower than deny_threshold")
    if changes.get("is_active") is True:
        db.query(RiskPolicy).filter(RiskPolicy.id != policy.id, RiskPolicy.is_active.is_(True)).update({"is_active": False}, synchronize_session=False)
    for field, value in changes.items():
        setattr(policy, field, value)
    policy.updated_at = datetime.now(timezone.utc)
    _audit(db, actor, "risk_policy_updated", "risk_policy", str(policy.id), request, jsonable_encoder(changes))
    db.commit()
    return {"success": True, "policy_id": str(policy.id), "updated_fields": sorted(changes)}


@router.get("/device-trust-policies", summary="List adaptive device trust policies")
def list_device_trust_policies(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(DeviceTrustPolicy).order_by(DeviceTrustPolicy.created_at.desc())).all()
    return [_adaptive_policy_data(row) for row in rows]


@router.patch("/device-trust-policies/{policy_id}", summary="Update adaptive device trust policy")
def update_device_trust_policy(policy_id: UUID, payload: DeviceTrustPolicyUpdate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    policy = db.get(DeviceTrustPolicy, policy_id)
    if policy is None:
        raise HTTPException(status_code=404, detail="Device trust policy was not found")
    changes = payload.model_dump(exclude_unset=True)
    if policy.is_active and changes.get("is_active") is False:
        active_count = db.scalar(select(func.count()).select_from(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True))) or 0
        if active_count <= 1:
            raise HTTPException(status_code=409, detail="At least one adaptive device trust policy must remain active")
    if changes.get("is_active") is True:
        db.query(DeviceTrustPolicy).filter(DeviceTrustPolicy.id != policy.id, DeviceTrustPolicy.is_active.is_(True)).update({"is_active": False}, synchronize_session=False)
    for field, value in changes.items():
        setattr(policy, field, value)
    policy.updated_by = actor.user.id
    policy.updated_at = datetime.now(timezone.utc)
    snapshot = jsonable_encoder(_adaptive_policy_data(policy))
    db.add(SecurityPolicyHistory(id=uuid4(), policy_id=policy.id, actor_id=actor.user.id, snapshot=snapshot))
    _audit(db, actor, "device_trust_policy_updated", "device_trust_policy", str(policy.id), request, {"changed_fields": sorted(changes)})
    db.commit()
    return {"success": True, "policy": _adaptive_policy_data(policy)}


@router.get("/device-trust-policies/history", summary="Read adaptive policy history")
def device_trust_policy_history(limit: int = Query(100, ge=1, le=500), offset: int = Query(0, ge=0), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    rows = db.scalars(select(SecurityPolicyHistory).order_by(SecurityPolicyHistory.created_at.desc()).offset(offset).limit(limit)).all()
    return {"items": [{"id": str(row.id), "policy_id": str(row.policy_id), "actor_id": str(row.actor_id) if row.actor_id else None, "snapshot": row.snapshot, "created_at": row.created_at} for row in rows], "limit": limit, "offset": offset}


@router.get("/audit-logs", summary="Browse security audit events")
def list_audit_logs(limit: int = Query(default=100, ge=1, le=500), offset: int = Query(default=0, ge=0), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(AuditLog).order_by(AuditLog.created_at.desc()).limit(limit).offset(offset)).all()
    return [{"id": row.id, "actor_id": str(row.actor_id) if row.actor_id else None, "action": row.action, "entity_type": row.entity_type, "entity_id": row.entity_id, "ip_address": str(row.ip_address) if row.ip_address else None, "details": row.details, "created_at": row.created_at} for row in rows]


@router.get("/risk-assessments", summary="List recent risk assessments for review")
def list_risk_assessments(limit: int = Query(default=100, ge=1, le=500), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.execute(
        select(RiskAssessment, LoginAttempt)
        .join(LoginAttempt, LoginAttempt.id == RiskAssessment.login_attempt_id)
        .order_by(RiskAssessment.created_at.desc())
        .limit(limit)
    ).all()
    return [{"id": str(assessment.id), "login_attempt_id": str(attempt.id), "user_id": str(attempt.user_id) if attempt.user_id else None, "username": attempt.username_input, "risk_score": float(assessment.risk_score), "risk_level": assessment.risk_level, "decision": assessment.decision, "is_simulated": attempt.is_simulated, "created_at": assessment.created_at} for assessment, attempt in rows]


@router.post("/security-alerts/{alert_id}/approve-device", summary="Approve a flagged device for a future login retry")
def approve_flagged_device(
    alert_id: UUID,
    request: Request,
    actor: AuthenticatedUser = Depends(require_admin),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    alert = db.get(SecurityAlert, alert_id)
    if alert is None:
        raise HTTPException(status_code=404, detail="Security alert was not found")
    if alert.type != "high_risk_login" or alert.severity != "warning" or alert.resolved_at is not None:
        raise HTTPException(status_code=409, detail="This alert is not awaiting device review")
    if alert.risk_assessment_id is None:
        raise HTTPException(status_code=409, detail="The alert has no linked risk assessment")
    assessment = db.get(RiskAssessment, alert.risk_assessment_id)
    if assessment is None or assessment.explanation is None or assessment.explanation.get("engine") != "GEMINI AI":
        raise HTTPException(status_code=409, detail="Only Gemini risk alerts can be approved here")
    attempt = db.get(LoginAttempt, assessment.login_attempt_id)
    if attempt is None or attempt.is_simulated or attempt.status != "step_up_required" or attempt.device_id is None:
        raise HTTPException(status_code=409, detail="This alert has no eligible login device")
    device = db.get(Device, attempt.device_id)
    if device is None or device.user_id != alert.user_id:
        raise HTTPException(status_code=409, detail="The login device is unavailable")

    device.is_trusted = True
    alert.is_read = True
    alert.resolved_at = datetime.now(timezone.utc)
    _audit(
        db,
        actor,
        "gemini_risk_device_approved",
        "security_alert",
        str(alert.id),
        request,
        {"device_id": str(device.id), "login_attempt_id": str(attempt.id)},
    )
    db.commit()
    return {
        "success": True,
        "message": "Device approved. The user must retry Passkey login.",
        "device_id": str(device.id),
    }


@router.post("/risk-feedback", summary="Label an assessment as legitimate or fraud")
def create_feedback(payload: RiskFeedbackCreate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    assessment = db.get(RiskAssessment, payload.risk_assessment_id)
    if assessment is None:
        raise HTTPException(status_code=404, detail="Risk assessment was not found")
    existing = db.scalar(select(RiskFeedback).where(RiskFeedback.risk_assessment_id == assessment.id, RiskFeedback.labeled_by == actor.user.id))
    if existing is not None:
        existing.label = payload.label
        existing.note = payload.note
        feedback = existing
    else:
        feedback = RiskFeedback(id=uuid4(), risk_assessment_id=assessment.id, labeled_by=actor.user.id, label=payload.label, note=payload.note)
        db.add(feedback)
    _audit(db, actor, "risk_feedback_submitted", "risk_assessment", str(assessment.id), request, {"label": payload.label})
    db.commit()
    return {"success": True, "feedback_id": str(feedback.id), "label": feedback.label}


@router.get("/ai-models", summary="List model metadata")
def list_ai_models(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(AIModel).order_by(AIModel.created_at.desc())).all()
    return [{"id": str(row.id), "name": row.name, "version": row.version, "algorithm": row.algorithm, "artifact_path": row.artifact_path, "feature_schema": row.feature_schema, "metrics": row.metrics, "training_samples": row.training_samples, "status": row.status, "trained_at": row.trained_at, "activated_at": row.activated_at, "created_at": row.created_at} for row in rows]


@router.post("/ai-models", summary="Register model metadata")
def create_ai_model(payload: AIModelCreate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    duplicate = db.scalar(select(AIModel.id).where(AIModel.name == payload.name, AIModel.version == payload.version))
    if duplicate:
        raise HTTPException(status_code=409, detail="That model name and version already exist")
    if payload.status == "active":
        db.query(AIModel).filter(AIModel.status == "active").update({"status": "archived"}, synchronize_session=False)
    model = AIModel(id=uuid4(), **payload.model_dump(), activated_at=datetime.now(timezone.utc) if payload.status == "active" else None)
    db.add(model)
    _audit(db, actor, "ai_model_created", "ai_model", str(model.id), request, {"name": model.name, "version": model.version, "status": model.status})
    db.commit()
    return {"success": True, "model_id": str(model.id), "status": model.status}
