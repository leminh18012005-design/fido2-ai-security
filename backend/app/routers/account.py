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
    AIModel, AuditLog, Credential, Device, DeviceSecurityEvent, DeviceTrustPolicy, 
    LoginAttempt, RiskAssessment, RiskPolicy, SecurityAlert, StepUpChallenge, 
    User, UserAccountExtension, UserSession, WebauthnChallenge
)
from app.schemas.account import ChangePasswordRequest, PasswordLoginRequest, PasswordRegisterRequest
from app.security import AuthenticatedUser, create_session_token, get_current_auth, hash_secret, set_auth_cookie
from app.services.account_schema import account_schema_ready, require_account_schema
from app.services.passwords import hash_password, password_policy_error, verify_password
from app.services.risk_engine import get_risk_engine, RiskEngineUnavailable
from app.services.device_trust import calculate_device_trust, record_device_trust
from app.services.adaptive_policy import decide_adaptive_response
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
    identifier = payload.identifier.strip()
    normalized_identifier = identifier.lower()
    row = db.execute(
        select(User, UserAccountExtension)
        .join(UserAccountExtension, UserAccountExtension.user_id == User.id)
        .where(or_(func.lower(User.email) == normalized_identifier, func.lower(User.username) == normalized_identifier))
    ).first()
    user, extension = row if row else (None, None)
    now = datetime.now(timezone.utc)
    if user is not None and user.status == "locked" and user.locked_until is not None and user.locked_until <= now:
        user.status = "active"
        user.failed_attempts = 0
        user.locked_until = None
    ok, needs_rehash = verify_password(extension.password_hash if extension else None, payload.password.get_secret_value())
    if not ok or user is None or user.status != "active":
        db.add(LoginAttempt(id=uuid4(), user_id=user.id if user else None, username_input=identifier[:255], method="password", status="failed", ip_address=client_ip(request), user_agent=request.headers.get("user-agent", "unknown"), failure_reason="invalid_credentials", completed_at=now))
        if user is not None and user.status == "active":
            user.failed_attempts += 1
            if user.failed_attempts >= 5:
                user.locked_until = now + timedelta(minutes=15)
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

    context: dict[str, object] = {
        "user_id": str(user.id),
        "device_id": str(device.id),
        "ip_address": attempt.ip_address,
        "user_agent": attempt.user_agent,
        "location": None,
        "login_time": now.isoformat(),
    }
    
    failed_attempts_10m = db.scalar(
        select(func.count()).select_from(LoginAttempt).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.status == "failed",
            LoginAttempt.created_at >= now - timedelta(minutes=10),
        )
    ) or 0
    active_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    context.update({
        "known_device": device.is_trusted or device.login_count > 1,
        "failed_attempts_10m": min(failed_attempts_10m, 100),
        "login_hour_utc": now.hour,
        "challenge_duration_seconds": 0,
    })
    if active_policy is not None:
        context["allow_threshold"] = float(active_policy.allow_threshold)
        context["deny_threshold"] = float(active_policy.deny_threshold)
        
    try:
        result = get_risk_engine().evaluate(context)
    except RiskEngineUnavailable as exc:
        db.rollback()
        raise HTTPException(status_code=503, detail=exc.error_code) from exc
        
    trust_policy = db.scalar(select(DeviceTrustPolicy).where(DeviceTrustPolicy.is_active.is_(True)).limit(1))
    trust_snapshot = calculate_device_trust(db, device, now)
    adaptive = decide_adaptive_response(
        trust_score=int(trust_snapshot["score"]),
        login_risk_score=result.score,
        current_action=result.action,
        min_device_trust_score=trust_policy.min_device_trust_score if trust_policy else 40,
        low_trust_action=trust_policy.low_trust_action if trust_policy else "step_up",
        high_login_risk_threshold=float(trust_policy.high_login_risk_threshold) if trust_policy else 0.7,
        high_risk_action=trust_policy.high_risk_action if trust_policy else "block",
    )
    if adaptive.action != result.action:
        from dataclasses import replace
        result = replace(result, action=adaptive.action, level="HIGH" if adaptive.action == "BLOCK" else "MEDIUM")
        
    context["device_trust_score"] = trust_snapshot["score"]
    context["device_trust_confidence"] = trust_snapshot["confidence"]
    context["adaptive_policy_triggers"] = list(adaptive.triggers)
    context["adaptive_policy_id"] = str(trust_policy.id) if trust_policy else None
    
    if adaptive.triggers:
        revoked_sessions = 0
        if adaptive.revoke_device_sessions:
            revoked_sessions = db.query(UserSession).filter(
                UserSession.user_id == user.id,
                UserSession.device_id == device.id,
                UserSession.revoked_at.is_(None),
            ).update({"revoked_at": now, "revoked_reason": "adaptive_security_policy"}, synchronize_session=False)
        db.add(DeviceSecurityEvent(id=uuid4(), user_id=user.id, device_id=device.id, event_type="policy_triggered", details={"triggers": list(adaptive.triggers), "action": adaptive.action, "device_trust_score": trust_snapshot["score"], "login_risk_score": result.score, "policy_id": str(trust_policy.id) if trust_policy else None, "sessions_revoked": revoked_sessions}))
        db.add(AuditLog(actor_id=user.id, action="adaptive_policy_triggered", entity_type="device", entity_id=str(device.id), ip_address=client_ip(request), details={"triggers": list(adaptive.triggers), "action": adaptive.action, "device_trust_score": trust_snapshot["score"], "login_risk_score": result.score, "sessions_revoked": revoked_sessions}))

    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    active_policy_id = active_policy.id if active_policy else None
    db.add(
        RiskAssessment(
            id=uuid4(), login_attempt_id=attempt.id, model_id=active_model_id, policy_id=active_policy_id,
            risk_score=result.score, risk_level=result.level.lower(),
            decision={"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}[result.action],
            features=context,
            explanation={"summary": result.explanation, "engine": result.engine, "adaptive_policy_triggers": list(adaptive.triggers), "adaptive_action": adaptive.action},
        )
    )
    record_device_trust(db, device, now)
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[result.action]
    attempt.completed_at = now
    db.add(AuditLog(actor_id=user.id, action="password_login_risk_evaluated", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={}))

    # --- XỬ LÝ KẾT QUẢ ---
    if result.action == "ALLOW":
        session, token = _new_session(db, user, attempt, None, result.level, request, False)
        db.commit()
        set_auth_cookie(response, token, session.expires_at)
        return {
            "success": True, "user_id": str(user.id), "session_id": str(session.id), "access_token": token, "role": user.role, "requires_password_setup": False,
            "risk_score": result.score, "risk_level": result.level, "action": result.action, "explanation": result.explanation, "engine": result.engine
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
                message=f"Additional Passkey verification required ({', '.join(adaptive.triggers) or 'risk policy'}): {result.explanation}",
            ), notify_admins=True
        )
        db.commit()
        return {
            "success": False, "authentication": "verified", "risk_score": result.score,
            "risk_level": "MEDIUM", "action": "STEP_UP", "engine": result.engine, "step_up_required": True,
            "manual_review_pending": False, "explanation": result.explanation,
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
            message=f"Password login blocked by adaptive security policy ({', '.join(adaptive.triggers) or 'risk threshold'}): {result.explanation}",
        ), notify_admins=True
    )
    db.add(AuditLog(actor_id=user.id, action="high_risk_password_login_blocked", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={}))
    db.commit()
    return {
        "success": False, "authentication": "verified", "risk_score": result.score,
        "risk_level": "HIGH", "action": "BLOCK", "engine": result.engine,
        "explanation": result.explanation, "message": "Password verified; risk policy blocked the login.",
    }


# Các hàm bên dưới (password_change, google_oauth...) giữ nguyên như cũ của bạn
# ...
