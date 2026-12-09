from datetime import datetime, timezone
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.encoders import jsonable_encoder
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.database import get_db
from app.risk_constants import RISK_SCORE_MAX
from app.models.entities import (
    AIModel,
    AuditLog,
    Credential,
    Device,
    RiskEngineV2Policy,
    RiskEngineV2PolicyHistory,
    LoginAttempt,
    RiskAssessment,
    RiskFeedback,
    RiskPolicy,
    SecurityAlert,
    User,
    UserSession,
)
from app.schemas.admin import AIModelCreate, RiskEngineV2ConfigUpdate, RiskFeedbackCreate, RiskPolicyUpdate, UserStatusUpdate
from app.security import AuthenticatedUser, require_admin
from app.utils.request import client_ip
from app.config import get_settings
from app.services.risk_evidence import MaxMindGeoIPProvider

router = APIRouter(prefix="/admin", tags=["admin"])


def _risk_engine_v2_policy_data(row: RiskEngineV2Policy) -> dict[str, object]:
    from app.services.risk_v2 import RULE_CATALOG, effective_risk_config

    config = effective_risk_config(row.config)
    return {"id": str(row.id), "name": row.name, "config": config, "risk_engine_v2_config": config, "risk_engine_v2_rule_catalog": RULE_CATALOG, "is_active": row.is_active, "updated_at": row.updated_at}


def _audit(db: Session, actor: AuthenticatedUser, action: str, entity_type: str, entity_id: str, request: Request, details: dict | None = None) -> None:
    db.add(AuditLog(actor_id=actor.user.id, action=action, entity_type=entity_type, entity_id=entity_id, ip_address=client_ip(request), details=details or {}))


def _alert_summary(db: Session, alert: SecurityAlert) -> dict[str, object]:
    return {
        "id": str(alert.id),
        "user_id": str(alert.user_id),
        "type": alert.type,
        "severity": alert.severity,
        "message": alert.message,
        "created_at": alert.created_at,
        "resolved_at": alert.resolved_at,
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
    risk_counts = {level: db.scalar(select(func.count()).select_from(RiskAssessment).where(RiskAssessment.explanation["risk_engine_v2"]["level"].as_string() == level)) or 0 for level in ("LOW", "GUARDED", "HIGH", "CRITICAL")}
    alerts = db.scalars(select(SecurityAlert).order_by(SecurityAlert.created_at.desc()).limit(8)).all()
    return {
        "users": {"total": total_users, "active": active_users, "locked": locked_users},
        "passkeys": passkeys,
        "active_sessions": sessions,
        "blocked_logins": blocked,
        "step_up_events": step_up,
        "risk_distribution": risk_counts,
        "recent_logins": [{"id": str(attempt.id), "username": attempt.username_input, "ip_address": str(attempt.ip_address), "status": attempt.status, "created_at": attempt.created_at, "score": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score") if assessment else None, "score_available": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score_available") is True if assessment else False, "score_max": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score_max", RISK_SCORE_MAX) if assessment else None, "risk_level": (assessment.explanation or {}).get("risk_engine_v2", {}).get("level") if assessment else None, "decision": (assessment.explanation or {}).get("risk_engine_v2", {}).get("effective_decision", (assessment.explanation or {}).get("risk_engine_v2", {}).get("decision")) if assessment else None, "risk_engine_v2": (assessment.explanation or {}).get("risk_engine_v2") if assessment else None} for attempt, assessment in recent],
        "recent_alerts": [_alert_summary(db, alert) for alert in alerts],
    }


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
    return [{"id": str(row.id), "name": row.name, "max_failed_attempts": row.max_failed_attempts, "lockout_minutes": row.lockout_minutes, "step_up_methods": row.step_up_methods, "otp_ttl_seconds": row.otp_ttl_seconds, "session_ttl_minutes": row.session_ttl_minutes, "is_active": row.is_active, "updated_at": row.updated_at} for row in rows]


@router.patch("/risk-policies/{policy_id}", summary="Update an existing risk policy")
def update_risk_policy(policy_id: UUID, payload: RiskPolicyUpdate, request: Request, actor: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    policy = db.get(RiskPolicy, policy_id)
    if policy is None:
        raise HTTPException(status_code=404, detail="Risk policy was not found")
    changes = payload.model_dump(exclude_unset=True)
    if changes.get("is_active") is True:
        db.query(RiskPolicy).filter(RiskPolicy.id != policy.id, RiskPolicy.is_active.is_(True)).update({"is_active": False}, synchronize_session=False)
    for field, value in changes.items():
        setattr(policy, field, value)
    policy.updated_at = datetime.now(timezone.utc)
    _audit(db, actor, "risk_policy_updated", "risk_policy", str(policy.id), request, jsonable_encoder(changes))
    db.commit()
    return {"success": True, "policy_id": str(policy.id), "updated_fields": sorted(changes)}


@router.get("/audit-logs", summary="Browse security audit events")
def list_audit_logs(limit: int = Query(default=100, ge=1, le=500), offset: int = Query(default=0, ge=0), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.scalars(select(AuditLog).order_by(AuditLog.created_at.desc()).limit(limit).offset(offset)).all()
    return [{"id": row.id, "actor_id": str(row.actor_id) if row.actor_id else None, "action": row.action, "entity_type": row.entity_type, "entity_id": row.entity_id, "ip_address": str(row.ip_address) if row.ip_address else None, "details": row.details, "created_at": row.created_at} for row in rows]


@router.get("/risk-assessments", summary="List recent risk assessments for review")
def list_risk_assessments(limit: int = Query(default=100, ge=1, le=500), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> list[dict[str, object]]:
    rows = db.execute(
        select(RiskAssessment, LoginAttempt)
        .join(LoginAttempt, LoginAttempt.id == RiskAssessment.login_attempt_id)
        .where(RiskAssessment.explanation["risk_engine_v2"].is_not(None))
        .order_by(RiskAssessment.created_at.desc())
        .limit(limit)
    ).all()
    return [{"id": str(assessment.id), "login_attempt_id": str(attempt.id), "user_id": str(attempt.user_id) if attempt.user_id else None, "username": attempt.username_input, "score": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score"), "score_available": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score_available") is True, "score_max": (assessment.explanation or {}).get("risk_engine_v2", {}).get("score_max", RISK_SCORE_MAX), "risk_engine_v2": (assessment.explanation or {}).get("risk_engine_v2"), "risk_level": (assessment.explanation or {}).get("risk_engine_v2", {}).get("level"), "decision": (assessment.explanation or {}).get("risk_engine_v2", {}).get("effective_decision", (assessment.explanation or {}).get("risk_engine_v2", {}).get("decision")), "recommended_action": (assessment.explanation or {}).get("risk_engine_v2", {}).get("recommended_action"), "is_simulated": attempt.is_simulated, "created_at": assessment.created_at} for assessment, attempt in rows]


@router.get("/risk-engine-v2/config", summary="Read active Risk Engine V2 configuration")
def get_risk_engine_v2_config(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    from app.services.risk_v2 import RULE_CATALOG, effective_risk_config

    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    if policy is None:
        raise HTTPException(status_code=503, detail="Risk Engine V2 configuration is not initialized")
    config = effective_risk_config(policy.config)
    return {"config": config, "policy": _risk_engine_v2_policy_data(policy), "rule_catalog": RULE_CATALOG}


@router.get("/risk-engine-v3/location", summary="Read GeoIP provider state and trusted location evidence")
def risk_engine_v3_location(_: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    settings = get_settings()
    database = MaxMindGeoIPProvider(settings.geoip_mmdb_path).database_status()
    rows = db.execute(
        select(RiskAssessment, LoginAttempt, User.username)
        .join(LoginAttempt, LoginAttempt.id == RiskAssessment.login_attempt_id)
        .outerjoin(User, User.id == LoginAttempt.user_id)
        .where(RiskAssessment.explanation["risk_engine_v2"].is_not(None), LoginAttempt.is_simulated.is_(False))
        .order_by(RiskAssessment.created_at.desc()).limit(500)
    ).all()
    latest: list[dict[str, object | None]] = []
    baselines: dict[tuple[str, str], dict[str, object | None]] = {}
    for assessment, attempt, username in rows:
        result = ((assessment.explanation or {}).get("risk_engine_v2") or {})
        location = result.get("location_evidence") or {}
        if not location:
            continue
        latest.append({
            "user_id": str(attempt.user_id) if attempt.user_id else None,
            "username": username or attempt.username_input,
            "state": location.get("state"),
            "rule_id": location.get("rule_id"),
            "location_score": location.get("score", 0),
            "display_label": location.get("display_label"),
            "evidence_status": location.get("evidence_status"),
            "provider": location.get("provider"),
            "lookup_timestamp": location.get("lookup_timestamp"),
            "baseline_update_status": location.get("baseline_update_status"),
            "proposed_decision": location.get("proposed_decision"),
            "actual_decision": location.get("actual_decision"),
            "created_at": assessment.created_at,
        })
        if attempt.user_id:
            for entry in location.get("trusted_history") or []:
                location_id = entry.get("normalized_location_id")
                if not location_id:
                    continue
                key = (str(attempt.user_id), str(location_id))
                baselines.setdefault(key, {
                    "user_id": str(attempt.user_id),
                    "username": username or attempt.username_input,
                    "normalized_location_id": str(location_id),
                    "display_label": entry.get("display_label"),
                    "first_seen_at": entry.get("first_seen_at"),
                    "last_seen_at": entry.get("last_seen_at"),
                })
    return {
        "provider": database.get("provider") or "maxmind-mmdb",
        "geoip_database": database,
        "location_policy": {"mode": "BINARY_KNOWN_OR_NEW", "maximum_points": 15},
        "recent_evaluations": latest[:100],
        "trusted_locations": list(baselines.values()),
    }


@router.get("/risk-engine-v2/history", summary="Read Risk Engine V2 configuration history")
def risk_engine_v2_history(limit: int = Query(100, ge=1, le=500), offset: int = Query(0, ge=0), _: AuthenticatedUser = Depends(require_admin), db: Session = Depends(get_db)) -> dict[str, object]:
    rows = db.scalars(select(RiskEngineV2PolicyHistory).order_by(RiskEngineV2PolicyHistory.created_at.desc()).offset(offset).limit(limit)).all()
    return {"items": [{"id": str(row.id), "policy_id": str(row.policy_id), "actor_id": str(row.actor_id) if row.actor_id else None, "snapshot": row.snapshot, "created_at": row.created_at} for row in rows], "limit": limit, "offset": offset}


@router.patch("/risk-engine-v2/config", summary="Update Risk Engine V2 configuration")
def update_risk_engine_v2_config(
    payload: RiskEngineV2ConfigUpdate,
    request: Request,
    actor: AuthenticatedUser = Depends(require_admin),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    from app.services.risk_v2 import RULE_CATALOG, validate_risk_config

    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).with_for_update().limit(1))
    if policy is None:
        raise HTTPException(status_code=503, detail="Risk Engine V2 configuration is not initialized")
    if (
        ("ai_enabled" in payload.config and payload.config["ai_enabled"] is not True)
        or ("ai_score_enabled" in payload.config and payload.config["ai_score_enabled"] is not True)
        or ("engine_mode" in payload.config and payload.config["engine_mode"] != "OBSERVE")
        or payload.config.get("ai_max_points", 100) != 100
    ):
        raise HTTPException(status_code=422, detail="Gemini scores logins using fixed V4.1 rules; score weights and OBSERVE mode cannot be changed")
    effective = validate_risk_config(payload.config)
    current = policy.config or {}
    try:
        major, minor, patch = (int(part) for part in str(effective.get("version", current.get("version", "risk-v4.1.0"))).removeprefix("risk-v").split("."))
        effective["version"] = f"risk-v{major}.{minor}.{patch + 1}"
    except (ValueError, TypeError):
        effective["version"] = "risk-v4.1.1"
    policy.config = validate_risk_config(effective)
    policy.updated_by = actor.user.id
    policy.updated_at = datetime.now(timezone.utc)
    snapshot = jsonable_encoder(_risk_engine_v2_policy_data(policy))
    db.add(RiskEngineV2PolicyHistory(id=uuid4(), policy_id=policy.id, actor_id=actor.user.id, snapshot=snapshot))
    _audit(db, actor, "risk_engine_v2_config_updated", "risk_engine_v2_policy", str(policy.id), request, {"version": policy.config["version"]})
    db.commit()
    return {"success": True, "config": policy.config, "rule_catalog": RULE_CATALOG, "policy": _risk_engine_v2_policy_data(policy)}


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
