from datetime import datetime, timedelta, timezone
import secrets
import json
from uuid import uuid4

from authlib.integrations.starlette_client import OAuth
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, Response
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from webauthn import base64url_to_bytes, generate_authentication_options, options_to_json
from webauthn.helpers.structs import PublicKeyCredentialDescriptor, UserVerificationRequirement

from app.config import get_settings
from app.database import get_db
from app.models.entities import (
    AIModel, AuditLog, Credential, Device, DeviceSecurityEvent,
    LoginAttempt, RiskAssessment, RiskPolicy, SecurityAlert, StepUpChallenge,
    User, UserAccountExtension, UserSession, WebauthnChallenge
)
from app.schemas.account import ChangePasswordRequest, PasswordLoginRequest, PasswordRegisterRequest
from app.security import AuthenticatedUser, create_session_token, get_current_auth, hash_secret, set_auth_cookie
from app.services.account_schema import account_schema_ready, require_account_schema
from app.services.passwords import hash_password, password_policy_error, verify_password
from app.services.login_risk_v2 import evaluate_login_risk_v2
from app.utils.request import client_ip
from app.services.notifications import create_brute_force_alert, persist_security_alert

# Import các hàm dùng chung từ auth.py
from app.routers.auth import _get_or_create_device, _new_session

router = APIRouter(prefix="/auth", tags=["account authentication"])


@router.get("/features")
def account_features(db: Session = Depends(get_db)) -> dict[str, object]:
    settings = get_settings()
    return {
        "password": True,
        "google": settings.google_is_configured,
        "account_schema_ready": account_schema_ready(db),
        "risk_engine": "GEMINI AI",
        "gemini_configured": bool(
            settings.gemini_api_key and settings.gemini_api_key.get_secret_value().strip()
        ),
    }


@router.post("/password/register")
def password_register(payload: PasswordRegisterRequest, db: Session = Depends(get_db)) -> dict[str, object]:
    require_account_schema(db)
    raw_password = payload.password.get_secret_value()
    error = password_policy_error(raw_password)
    if error:
        raise HTTPException(status_code=422, detail=error)
    email = str(payload.email).lower()
    if db.scalar(select(User.id).where((User.email == email) | (User.username == payload.username))):
        raise HTTPException(status_code=409, detail="Email hoặc tên người dùng đã được sử dụng.")
    user = User(id=uuid4(), username=payload.username, email=email, display_name=payload.display_name.strip(), webauthn_user_id=secrets.token_bytes(32), role="user", status="active", email_verified=False)
    db.add(user)
    try:
        db.flush()
        db.add(UserAccountExtension(user_id=user.id, password_hash=hash_password(raw_password)))
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail="Email hoặc tên người dùng đã được sử dụng.") from exc
    return {"success": True, "user_id": str(user.id), "message": "Tạo tài khoản thành công. Vui lòng đăng nhập."}


@router.post("/password/login")
def password_login(payload: PasswordLoginRequest, request: Request, response: Response,
                   background_tasks: BackgroundTasks, db: Session = Depends(get_db)) -> dict[str, object]:
    require_account_schema(db)
    active_risk_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    from app.models.entities import RiskEngineV2Policy
    from app.services.risk_v2 import effective_risk_config
    active_v2_policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    risk_config = effective_risk_config(active_v2_policy.config if active_v2_policy else {})
    window_seconds = int(risk_config["velocity_window_seconds"])
    max_failed = int(active_risk_policy.max_failed_attempts if active_risk_policy else risk_config["network_failed_threshold"])
    identifier = payload.identifier.strip()
    normalized_identifier = identifier.lower()
    row = db.execute(
        select(User, UserAccountExtension)
        .join(UserAccountExtension, UserAccountExtension.user_id == User.id)
        .where(or_(func.lower(User.email) == normalized_identifier, func.lower(User.username) == normalized_identifier))
    ).first()
    user, extension = row if row else (None, None)
    now = datetime.now(timezone.utc)
    if user is not None:
        recent_failures = db.scalar(select(func.count()).select_from(LoginAttempt).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.ip_address == client_ip(request),
            LoginAttempt.status.in_(("failed", "blocked")),
            LoginAttempt.created_at >= now - timedelta(seconds=window_seconds),
        )) or 0
        if recent_failures >= max_failed:
            db.add(AuditLog(actor_id=user.id, action="password_login_rate_limited", entity_type="user", entity_id=str(user.id), ip_address=client_ip(request), details={"window_seconds": window_seconds, "failed_attempts": int(recent_failures), "threshold": max_failed}))
            db.commit()
            raise HTTPException(status_code=429, detail="LOGIN_RATE_LIMITED")
    if user is not None and user.status == "locked" and user.locked_until is not None and user.locked_until <= now:
        user.status = "active"
        user.failed_attempts = 0
        user.locked_until = None
    ok, needs_rehash = verify_password(extension.password_hash if extension else None, payload.password.get_secret_value())
    if not ok or user is None or user.status != "active":
        failed_device = _get_or_create_device(db, user, request, now, count_login=False) if user is not None and user.status == "active" else None
        db.add(LoginAttempt(id=uuid4(), user_id=user.id if user else None, username_input=identifier[:255], method="password", status="failed", device_id=failed_device.id if failed_device else None, ip_address=client_ip(request), user_agent=request.headers.get("user-agent", "unknown"), failure_reason="invalid_credentials", completed_at=now))
        if user is not None and user.status == "active":
            user.failed_attempts += 1
            if user.failed_attempts >= max_failed:
                lockout_seconds = active_risk_policy.lockout_minutes * 60 if active_risk_policy else window_seconds
                user.locked_until = now + timedelta(seconds=lockout_seconds)
                user.status = "locked"
                # Failed credentials remain indistinguishable to the caller. Alert/email
                # work is staged with this failed-login transaction.
                try:
                    create_brute_force_alert(db, user, method="password", failed_count=user.failed_attempts,
                                             email_tasks=background_tasks)
                except Exception:
                    db.rollback()
                    # Preserve the existing failed-login response even if alerting fails.
                    db.add(LoginAttempt(id=uuid4(), user_id=user.id, username_input=identifier[:255], method="password",
                                        status="failed", ip_address=client_ip(request),
                                        user_agent=request.headers.get("user-agent", "unknown"),
                                        failure_reason="invalid_credentials", completed_at=now))
                    user.failed_attempts = 5
                    user.locked_until = now + timedelta(minutes=15)
                    user.status = "locked"
        db.commit()
        raise HTTPException(status_code=401, detail="Email hoặc mật khẩu không chính xác.")
    user.failed_attempts = 0
    user.locked_until = None
    if needs_rehash:
        extension.password_hash = hash_password(payload.password.get_secret_value())
        
    # --- BẮT ĐẦU ĐÁNH GIÁ RỦI RO BẰNG AI ---
    device = _get_or_create_device(db, user, request, now, count_login=True)
    attempt = LoginAttempt(
        id=uuid4(), user_id=user.id, username_input=user.username, method="password",
        status="pending", device_id=device.id, ip_address=client_ip(request),
        user_agent=request.headers.get("user-agent", "unknown"), is_simulated=False,
    )
    db.add(attempt)
    db.flush()

    evaluation, _v2_policy, integration = evaluate_login_risk_v2(
        db, user=user, device=device, attempt=attempt, now=now,
        authentication_method="password",
        challenge_duration_seconds=None,
    )
    active_policy = integration["risk_policy"]
    active_policy_id = active_policy.id if active_policy else None
    overall_score = float(evaluation["score"])
    mapped_level = {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}[evaluation["level"]]
    mapped_action = {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}[evaluation["effective_decision"]]
    evaluation["actual_action"] = mapped_action
    from app.services.risk_evidence import finalize_location_baseline
    location_evidence = evaluation.get("location_evidence") or {}
    finalize_location_baseline(
        location_evidence,
        authentication_method="password",
        security_gate_passed=False,
        accepted=mapped_action == "ALLOW",
        engine_mode=str(evaluation.get("engine_mode", "OBSERVE")),
        proposed_action=str(evaluation.get("recommended_action", evaluation.get("decision", "ALLOW"))),
        actual_decision=mapped_action,
        now=now,
    )
    evaluation["location_evidence"] = location_evidence
    from types import SimpleNamespace
    explanation = str(evaluation["explanation"])
    if evaluation.get("ai_reasoning"):
        explanation = f"{explanation} Gemini: {evaluation['ai_reasoning']}"
    elif evaluation["ai_status"] != "SUCCESS":
        explanation = f"{explanation} AI status: {evaluation['ai_status']}; deterministic rules continued without AI points."
    result = SimpleNamespace(level=mapped_level, action=mapped_action, explanation=explanation, engine="HYBRID RULE + AI")
    result_context = {"risk_engine_v2": evaluation, "signals": evaluation["signals"]}
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    assessment_id = uuid4()
    db.add(RiskAssessment(
        id=assessment_id, login_attempt_id=attempt.id, model_id=active_model_id, policy_id=active_policy_id,
        v2_score_fraction=overall_score / 100,
        risk_level={"LOW": "low", "GUARDED": "medium", "HIGH": "medium", "CRITICAL": "high"}[evaluation["level"]],
        decision={"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}[result.action],
        features=result_context,
        explanation={"summary": result.explanation, "engine": result.engine, "risk_engine_v2": evaluation},
    ))
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[result.action]
    attempt.completed_at = now
    db.add(AuditLog(actor_id=user.id, action="password_login_risk_evaluated", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={}))
    if evaluation["decision"] == "MONITOR":
        db.add(AuditLog(actor_id=user.id, action="risk_engine_v2_monitor", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={"score": overall_score, "config_version": evaluation["config_version"]}))
    if evaluation.get("engine_mode") == "OBSERVE" and evaluation["decision"] != "ALLOW":
        db.add(AuditLog(actor_id=user.id, action="risk_engine_v3_observe_recommendation", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={"score": overall_score, "recommended_action": evaluation["decision"], "effective_action": evaluation["effective_decision"], "config_version": evaluation["config_version"]}))

    # --- XỬ LÝ KẾT QUẢ ---
    if result.action == "ALLOW":
        session, token = _new_session(db, user, attempt, None, result.level, request, False)
        db.commit()
        from app.services.risk_gemini_background import schedule_gemini_analysis
        schedule_gemini_analysis(background_tasks, assessment_id, integration.get("gemini_task"))
        set_auth_cookie(response, token, session.expires_at)
        return {
            "success": True, "user_id": str(user.id), "session_id": str(session.id), "access_token": token, "role": user.role, "requires_password_setup": False,
            "score": int(overall_score),
            "risk_level": result.level, "action": result.action, "explanation": result.explanation, "engine": result.engine, "risk_v2": evaluation
        }
        
    if result.action == "STEP_UP":
        credential_rows = db.scalars(select(Credential).where(Credential.user_id == user.id, Credential.status == "active")).all()
        options = generate_authentication_options(
            rp_id=get_settings().rp_id, challenge=secrets.token_bytes(32), timeout=60000,
            allow_credentials=[PublicKeyCredentialDescriptor(id=base64url_to_bytes(row.credential_id)) for row in credential_rows],
            user_verification=UserVerificationRequirement.REQUIRED,
        )
        options_data = json.loads(options_to_json(options))
        challenge_row = StepUpChallenge(
            id=uuid4(), login_attempt_id=attempt.id, user_id=user.id, method="passkey",
            code_hash=hash_secret(options_data["challenge"]), expires_at=now + timedelta(minutes=5),
        )
        step_challenge = WebauthnChallenge(
            id=uuid4(), user_id=user.id, challenge=options_data["challenge"], type="authentication",
            ip_address=client_ip(request), expires_at=now + timedelta(minutes=5),
        )
        db.add_all([challenge_row, step_challenge])
        assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id))
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(), user_id=user.id, risk_assessment_id=assessment.id if assessment else None,
                type="high_risk_login", severity="warning",
                message=f"Additional Passkey verification required by Risk Engine V4: {result.explanation}",
            ), notify_admins=True
        )
        db.commit()
        from app.services.risk_gemini_background import schedule_gemini_analysis
        schedule_gemini_analysis(background_tasks, assessment_id, integration.get("gemini_task"))
        return {
            "success": False, "authentication": "verified", "score": int(overall_score),
            "risk_level": "MEDIUM", "action": "STEP_UP", "engine": result.engine, "step_up_required": True,
            "explanation": result.explanation, "risk_v2": evaluation,
            "step_up_challenge_id": str(challenge_row.id), "step_up_options": options_data,
            "message": "Complete the second Passkey verification to create a session.",
            "role": user.role, "requires_password_setup": False,
        }
        
    # BLOCK
    assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id))
    persist_security_alert(db,
        SecurityAlert(
            id=uuid4(), user_id=user.id, risk_assessment_id=assessment.id if assessment else None,
            type="high_risk_login", severity="critical",
            message=f"Password login blocked by Risk Engine V4: {result.explanation}",
        ), notify_admins=True
    )
    db.add(AuditLog(actor_id=user.id, action="high_risk_password_login_blocked", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={}))
    db.commit()
    from app.services.risk_gemini_background import schedule_gemini_analysis
    schedule_gemini_analysis(background_tasks, assessment_id, integration.get("gemini_task"))
    return {
        "success": False, "authentication": "verified", "score": int(overall_score),
        "risk_level": "HIGH", "action": "BLOCK", "engine": result.engine,
        "explanation": result.explanation, "message": "Password verified; risk policy blocked the login.", "risk_v2": evaluation,
    }


@router.post("/password/change", summary="Set or change the authenticated user's password")
def change_password(
    payload: ChangePasswordRequest,
    request: Request,
    auth: AuthenticatedUser = Depends(get_current_auth),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    require_account_schema(db)
    locked_user = db.scalar(select(User).where(User.id == auth.user.id).with_for_update())
    if locked_user is None:
        raise HTTPException(status_code=401, detail="Account is unavailable")
    extension = db.scalar(select(UserAccountExtension).where(UserAccountExtension.user_id == auth.user.id).with_for_update())
    if extension is None:
        extension = UserAccountExtension(user_id=auth.user.id)
        db.add(extension)
        db.flush()

    if extension.password_hash:
        current_password = payload.current_password.get_secret_value() if payload.current_password else ""
        matches, _ = verify_password(extension.password_hash, current_password)
        if not matches:
            raise HTTPException(status_code=403, detail="CURRENT_PASSWORD_INVALID")
        same_password, _ = verify_password(extension.password_hash, payload.new_password.get_secret_value())
        if same_password:
            raise HTTPException(status_code=422, detail="NEW_PASSWORD_MUST_DIFFER")

    new_password = payload.new_password.get_secret_value()
    error = password_policy_error(new_password)
    if error:
        raise HTTPException(status_code=422, detail=error)

    first_password = not bool(extension.password_hash)
    extension.password_hash = hash_password(new_password)
    now = datetime.now(timezone.utc)
    sessions_revoked = db.query(UserSession).filter(
        UserSession.user_id == auth.user.id,
        UserSession.id != auth.session.id,
        UserSession.revoked_at.is_(None),
    ).update({"revoked_at": now, "revoked_reason": "password_changed"}, synchronize_session=False)
    db.add(AuditLog(
        actor_id=auth.user.id,
        action="password_set" if first_password else "password_changed",
        entity_type="user",
        entity_id=str(auth.user.id),
        ip_address=client_ip(request),
        details={"other_sessions_revoked": sessions_revoked},
    ))
    db.commit()
    return {
        "success": True,
        "message": "Password set successfully." if first_password else "Password changed successfully.",
        "password_was_set": first_password,
        "requires_password_setup": False,
        "other_sessions_revoked": sessions_revoked,
    }


# Các hàm bên dưới (password_change, google_oauth...) giữ nguyên như cũ của bạn
# ...
