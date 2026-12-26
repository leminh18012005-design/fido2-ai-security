import json
import secrets
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from typing import Any
from uuid import UUID, uuid4

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from sqlalchemy import func, select
from sqlalchemy.orm import Session
from webauthn import (
    base64url_to_bytes,
    generate_authentication_options,
    generate_registration_options,
    options_to_json,
    verify_authentication_response,
    verify_registration_response,
)
from webauthn.helpers import bytes_to_base64url
from webauthn.helpers.cose import COSEAlgorithmIdentifier
from webauthn.helpers.structs import (
    AuthenticatorSelectionCriteria,
    PublicKeyCredentialDescriptor,
    PublicKeyCredentialHint,
    ResidentKeyRequirement,
    UserVerificationRequirement,
)

from app.config import get_settings
from app.database import get_db
from app.models.entities import (
    AIModel,
    AuditLog,
    Credential,
    Device,
    RiskEngineV2Policy,
    LoginAttempt,
    RecoveryCode,
    RiskAssessment,
    RiskPolicy,
    SecurityAlert,
    StepUpChallenge,
    User,
    UserAccountExtension,
    UserSession,
    WebauthnChallenge,
)
from app.schemas.auth import (
    CreateUserRequest,
    CreateUserResponse,
    LoginOptionsRequest,
    PasskeyLoginFailureRequest,
    LoginVerifyRequest,
    LoginVerifyResponse,
    LogoutRequest,
    RegisterVerifyRequest,
    RegistrationOptionsRequest,
    RecoveryRequest,
    SessionResponse,
    StepUpVerifyRequest,
    StepUpPasskeyVerifyRequest,
)
from app.security import AuthenticatedUser, clear_auth_cookie, create_session_token, get_current_auth, hash_secret, set_auth_cookie
from app.services.account_schema import requires_password_setup
from app.services.login_risk_v2 import evaluate_failed_passkey_risk, evaluate_login_risk_v2
from app.services.risk_v2 import effective_risk_config
from app.utils.request import client_ip
from app.services.notifications import create_brute_force_alert, notify_successful_login, persist_security_alert

router = APIRouter(prefix="/auth", tags=["authentication"])
CHALLENGE_TTL = timedelta(minutes=5)


def _audit(db: Session, actor_id: UUID | None, action: str, entity_type: str, entity_id: str, request: Request) -> None:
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


def _challenge_value(credential: dict[str, object]) -> tuple[str, bytes]:
    try:
        response = credential["response"]
        if not isinstance(response, dict):
            raise ValueError
        encoded = response["clientDataJSON"]
        if not isinstance(encoded, str):
            raise ValueError
        client_data = json.loads(base64url_to_bytes(encoded))
        challenge = client_data["challenge"]
        if not isinstance(challenge, str):
            raise ValueError
        return challenge, base64url_to_bytes(challenge)
    except (KeyError, ValueError, TypeError, json.JSONDecodeError) as exc:
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE") from exc


def _device_details(user_agent: str) -> tuple[str, str, str]:
    agent = user_agent.lower()
    browser = "Edge" if "edg/" in agent else "Firefox" if "firefox/" in agent else "Chrome" if "chrome/" in agent else "Safari" if "safari/" in agent else "Unknown browser"
    os_name = "Windows" if "windows" in agent else "macOS" if "macintosh" in agent or "mac os" in agent else "Android" if "android" in agent else "iOS" if "iphone" in agent or "ipad" in agent else "Linux" if "linux" in agent else "Unknown OS"
    return f"{os_name} · {browser}"[:100], os_name, browser


def _get_or_create_device(db: Session, user: User, request: Request, now: datetime, *, count_login: bool) -> Device:
    agent = request.headers.get("user-agent", "unknown")[:2000]
    fingerprint = sha256(f"{user.id}:{agent}".encode("utf-8")).hexdigest()
    device = db.scalar(select(Device).where(Device.user_id == user.id, Device.fingerprint_hash == fingerprint))
    device_name, os_name, browser = _device_details(agent)
    if device is None:
        device = Device(
            id=uuid4(), user_id=user.id, fingerprint_hash=fingerprint,
            device_name=device_name, device_type="browser", os=os_name, browser=browser,
            last_ip=client_ip(request), login_count=0,
        )
        db.add(device)
        db.flush()
    device.last_ip = client_ip(request)
    device.last_seen_at = now
    if count_login:
        device.login_count += 1
    return device


def _record_failed_passkey_attempt(
    db: Session, user: User, request: Request, now: datetime, reason: str
) -> tuple[dict[str, Any], dict[str, Any]]:
    device = _get_or_create_device(db, user, request, now, count_login=False)
    attempt = LoginAttempt(
            id=uuid4(),
            user_id=user.id,
            username_input=user.username,
            method="passkey",
            status="failed",
            device_id=device.id,
            ip_address=client_ip(request),
            user_agent=request.headers.get("user-agent", "unknown"),
            failure_reason=reason,
            completed_at=now,
        )
    db.add(attempt)
    user.failed_attempts += 1
    db.flush()
    active_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    active_v2_policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    velocity_config = effective_risk_config(active_v2_policy.config if active_v2_policy else {})
    velocity_window = int(velocity_config["velocity_window_seconds"])
    velocity_threshold = int(active_policy.max_failed_attempts if active_policy else velocity_config["network_failed_threshold"])
    hard_signal = {
        "invalid_signature": {"fido_verified": False},
        "invalid_step_up_signature": {"fido_verified": False},
        "challenge_expired": {"challenge_expired": True},
        "challenge_replay": {"challenge_replayed": True},
        "revoked_credential": {"credential_revoked": True},
        "unknown_credential": {"credential_exists": False},
        "invalid_user_handle": {"credential_exists": False},
    }.get(reason)
    if hard_signal is None:
        hard_signal = {"fido_verified": False}
    evaluation, scoring_policy, risk_signals = evaluate_failed_passkey_risk(
        db,
        user=user,
        attempt=attempt,
        now=now,
        security_signals=hard_signal,
        response_language=request.headers.get("accept-language", "en"),
    )
    risk_level = {
        "LOW": "low",
        "GUARDED": "medium",
        "HIGH": "medium",
        "CRITICAL": "high",
    }.get(str(evaluation["level"]), "high")
    db.add(RiskAssessment(
        id=uuid4(),
        login_attempt_id=attempt.id,
        policy_id=scoring_policy.id if scoring_policy else None,
        v2_score_fraction=float(evaluation["score"]) / 100,
        risk_level=risk_level,
        decision="deny",
        features={"risk_engine_v2": evaluation, "signals": risk_signals},
        explanation={
            "summary": evaluation["explanation"],
            "engine": "GEMINI AI + SECURITY GATE",
            "risk_engine_v2": evaluation,
        },
    ))
    _audit(db, user.id, "risk_engine_v2_hard_block", "login_attempt", str(attempt.id), request)
    velocity_policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    velocity_config = effective_risk_config(velocity_policy.config if velocity_policy else {})
    velocity_window_seconds = int(velocity_config["velocity_window_seconds"])
    velocity_threshold = int(velocity_config["network_failed_threshold"])
    failed_attempts = db.scalar(
        select(func.count())
        .select_from(LoginAttempt)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.status == "failed",
            LoginAttempt.created_at >= now - timedelta(seconds=velocity_window_seconds),
        )
    ) or 0
    policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    threshold = int(policy.max_failed_attempts if policy else velocity_threshold)
    if failed_attempts >= threshold:
        create_brute_force_alert(db, user, method="Passkey", failed_count=failed_attempts)
    db.commit()
    return evaluation, risk_signals


def _new_session(
    db: Session,
    user: User,
    attempt: LoginAttempt | None,
    credential: Credential | None,
    risk_level: str | None,
    request: Request,
    step_up_completed: bool,
) -> tuple[UserSession, str]:
    token = create_session_token()
    policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    ttl_minutes = int(policy.session_ttl_minutes) if policy else 480
    session = UserSession(
        id=uuid4(),
        user_id=user.id,
        login_attempt_id=attempt.id if attempt else None,
        device_id=attempt.device_id if attempt else None,
        credential_id=credential.id if credential else None,
        refresh_token_hash=hash_secret(token),
        ip_address=attempt.ip_address if attempt else client_ip(request),
        user_agent=attempt.user_agent if attempt else request.headers.get("user-agent", "unknown"),
        risk_level=risk_level.lower() if risk_level else None,
        step_up_completed=step_up_completed,
        expires_at=datetime.now(timezone.utc) + timedelta(minutes=ttl_minutes),
    )
    db.add(session)
    notify_successful_login(db, user, attempt)
    return session, token


def _record_step_up_failure(db: Session, login_attempt_id: UUID, reason: str, now: datetime) -> None:
    """Persist the actual denied outcome when required additional auth fails."""
    attempt = db.get(LoginAttempt, login_attempt_id)
    if attempt is not None:
        attempt.status = "failed"
        attempt.completed_at = now
    assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == login_attempt_id).with_for_update())
    if assessment is None:
        return
    features = dict(assessment.features or {})
    evaluation = dict(features.get("risk_engine_v2") or {})
    evaluation.update({"actual_action": "BLOCK", "effective_decision": "BLOCK", "step_up_completed": False, "step_up_failure_reason": reason})
    features["risk_engine_v2"] = evaluation
    assessment.features = features
    explanation = dict(assessment.explanation or {})
    explanation["risk_engine_v2"] = evaluation
    assessment.explanation = explanation
    assessment.decision = "deny"
    db.add(AuditLog(
        actor_id=attempt.user_id if attempt else None,
        action="risk_engine_v3_step_up_failed",
        entity_type="login_attempt",
        entity_id=str(login_attempt_id),
        ip_address=str(attempt.ip_address) if attempt and attempt.ip_address else None,
        details={"reason": reason, "actual_action": "BLOCK", "policy_version": evaluation.get("config_version")},
    ))


@router.post("/users", response_model=CreateUserResponse, summary="Create an account for passkey registration")
def create_user(payload: CreateUserRequest, request: Request, db: Session = Depends(get_db)) -> CreateUserResponse:
    existing = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.email)))
    if existing is not None:
        raise HTTPException(status_code=409, detail="Username or email is already registered")
    user = User(
        id=uuid4(),
        username=payload.username,
        email=payload.email,
        display_name=payload.display_name,
        webauthn_user_id=secrets.token_bytes(32),
        role="user",
        status="pending",
    )
    recovery_code = secrets.token_urlsafe(18)
    db.add(user)
    db.flush()  # ✅ THÊM DÒNG NÀY
    db.add(RecoveryCode(id=uuid4(), user_id=user.id, code_hash=hash_secret(recovery_code)))
    _audit(db, user.id, "account_created", "user", str(user.id), request)
    db.commit()
    return CreateUserResponse(user_id=user.id, username=user.username, recovery_code=recovery_code, message="Account created. Save the one-time recovery code, then register a passkey.", requires_password_setup=requires_password_setup(db, user.id))


@router.post("/passkey/register/options", summary="Generate passkey registration options")
def registration_options(payload: RegistrationOptionsRequest, request: Request, db: Session = Depends(get_db)) -> dict[str, object]:
    if payload.user_id is not None:
        user = db.get(User, payload.user_id)
    else:
        user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None:
        raise HTTPException(status_code=404, detail="USER_NOT_FOUND")
    if user.status in {"locked", "disabled"}:
        raise HTTPException(status_code=403, detail="USER_LOCKED")
    has_active_credential = db.scalar(
        select(Credential.id).where(Credential.user_id == user.id, Credential.status == "active").limit(1)
    ) is not None
    if has_active_credential:
        raise HTTPException(status_code=409, detail="Use the authenticated add-passkey flow for this account")
    if user.role == "admin":
        setup_token = get_settings().admin_setup_token
        if not setup_token:
            raise HTTPException(status_code=503, detail="ADMIN_SETUP_DISABLED")
        if not payload.setup_token or not secrets.compare_digest(payload.setup_token, setup_token):
            raise HTTPException(status_code=403, detail="Valid admin setup token is required")
    else:
        extension = db.get(UserAccountExtension, user.id)
        has_password = extension is not None and bool(extension.password_hash)
        if user.status != "pending" or has_password:
            raise HTTPException(status_code=409, detail="ACCOUNT_ALREADY_HAS_AUTH_METHOD")
    return _create_registration_options(user, request, db)


def _create_registration_options(user: User, request: Request, db: Session) -> dict[str, object]:
    credentials = db.scalars(
        select(Credential).where(Credential.user_id == user.id, Credential.status == "active")
    ).all()
    options = generate_registration_options(
        rp_id=get_settings().rp_id,
        rp_name=get_settings().rp_name,
        user_id=user.webauthn_user_id,
        user_name=user.username,
        user_display_name=user.display_name,
        challenge=secrets.token_bytes(32),
        timeout=60000,
        authenticator_selection=AuthenticatorSelectionCriteria(
            resident_key=ResidentKeyRequirement.PREFERRED,
            user_verification=UserVerificationRequirement.REQUIRED,
        ),
        hints=[
            PublicKeyCredentialHint.CLIENT_DEVICE,
            PublicKeyCredentialHint.SECURITY_KEY,
            PublicKeyCredentialHint.HYBRID,
        ],
        exclude_credentials=[
            PublicKeyCredentialDescriptor(id=base64url_to_bytes(row.credential_id)) for row in credentials
        ],
        supported_pub_key_algs=[
            COSEAlgorithmIdentifier.ECDSA_SHA_256,
            COSEAlgorithmIdentifier.RSASSA_PKCS1_v1_5_SHA_256,
        ],
    )
    option_data = json.loads(options_to_json(options))
    db.add(
        WebauthnChallenge(
            id=uuid4(),
            user_id=user.id,
            challenge=option_data["challenge"],
            type="registration",
            ip_address=client_ip(request),
            expires_at=datetime.now(timezone.utc) + CHALLENGE_TTL,
        )
    )
    db.commit()
    return option_data


@router.post("/passkey/register/verify", summary="Verify and store a new passkey")
def registration_verify(payload: RegisterVerifyRequest, request: Request, db: Session = Depends(get_db)) -> dict[str, object]:
    return _verify_passkey_registration(payload, request, db, authenticated=False)


def _verify_passkey_registration(
    payload: RegisterVerifyRequest,
    request: Request,
    db: Session,
    *,
    authenticated: bool,
) -> dict[str, object]:
    if payload.user_id is not None:
        user = db.get(User, payload.user_id)
    else:
        user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None:
        raise HTTPException(status_code=404, detail="USER_NOT_FOUND")
    if not authenticated and user.role != "admin" and user.status != "pending":
        now_check = datetime.now(timezone.utc)
        has_recent_recovery = db.scalar(
            select(RecoveryCode.id)
            .where(
                RecoveryCode.user_id == user.id,
                RecoveryCode.used_at.is_not(None),
                RecoveryCode.used_at >= now_check - timedelta(minutes=15),
            )
            .limit(1)
        ) is not None
        has_active_cred = db.scalar(
            select(Credential.id).where(Credential.user_id == user.id, Credential.status == "active").limit(1)
        ) is not None
        if not (has_recent_recovery and not has_active_cred):
            raise HTTPException(status_code=409, detail="ACCOUNT_ALREADY_HAS_AUTH_METHOD")
    credential_data = payload.credential.model_dump(by_alias=True)
    if payload.credential.id != payload.credential.rawId:
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL")
    challenge_text, challenge_bytes = _challenge_value(credential_data)
    challenge = db.scalar(
        select(WebauthnChallenge)
        .where(WebauthnChallenge.challenge == challenge_text)
        .with_for_update()
    )
    now = datetime.now(timezone.utc)
    if challenge is None or challenge.type != "registration" or challenge.user_id != user.id:
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE")
    if challenge.used_at is not None:
        raise HTTPException(status_code=400, detail="CHALLENGE_ALREADY_USED")
    if challenge.expires_at <= now:
        raise HTTPException(status_code=400, detail="CHALLENGE_EXPIRED")

    # Consume before cryptographic verification so this challenge cannot be replayed.
    challenge.used_at = now
    db.commit()
    try:
        verified = verify_registration_response(
            credential=credential_data,
            expected_challenge=challenge_bytes,
            expected_origin=get_settings().origin,
            expected_rp_id=get_settings().rp_id,
            require_user_verification=True,
        )
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL") from exc

    credential_id = bytes_to_base64url(verified.credential_id)
    if credential_id != payload.credential.id or db.scalar(select(Credential.id).where(Credential.credential_id == credential_id)):
        raise HTTPException(status_code=409, detail="Credential is already registered or does not match")
    attachment = credential_data.get("authenticatorAttachment")
    if attachment not in {"platform", "cross-platform"}:
        attachment = None
    try:
        aaguid = UUID(verified.aaguid)
    except (ValueError, TypeError):
        aaguid = None
    response_data = credential_data.get("response", {})
    transports = response_data.get("transports", []) if isinstance(response_data, dict) else []
    device = _get_or_create_device(db, user, request, now, count_login=False)
    is_additional_passkey = db.scalar(
        select(Credential.id).where(Credential.user_id == user.id, Credential.status == "active").limit(1)
    ) is not None
    db.add(
        Credential(
            id=uuid4(),
            user_id=user.id,
            registered_device_id=device.id,
            credential_id=credential_id,
            public_key=verified.credential_public_key,
            sign_count=verified.sign_count,
            transports=transports if isinstance(transports, list) else [],
            aaguid=aaguid,
            attachment=attachment,
            credential_device_type=verified.credential_device_type.value,
            backup_eligible=verified.credential_device_type.value == "multiDevice",
            backup_state=verified.credential_backed_up,
            attestation_format=verified.fmt,
            nickname="My passkey",
            status="active",
        )
    )
    user.status = "active"
    challenge.used_at = now
    if is_additional_passkey:
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(),
                user_id=user.id,
                type="passkey_added",
                severity="info",
                message="A new passkey was added to your account.",
            ), notify_admins=True
        )
    recovery_code_once = None
    unused_recovery_code = db.scalar(
        select(RecoveryCode.id).where(RecoveryCode.user_id == user.id, RecoveryCode.used_at.is_(None)).limit(1)
    )
    if unused_recovery_code is None:
        recovery_code_once = secrets.token_urlsafe(18)
        db.add(RecoveryCode(id=uuid4(), user_id=user.id, code_hash=hash_secret(recovery_code_once)))
    _audit(db, user.id, "passkey_registered", "credential", credential_id, request)
    db.commit()
    return {"success": True, "message": "Passkey registered successfully", "recovery_code": recovery_code_once, "requires_password_setup": requires_password_setup(db, user.id)}


@router.post("/passkey/add/options", summary="Generate options for an additional passkey")
def add_passkey_options(
    request: Request,
    auth: AuthenticatedUser = Depends(get_current_auth),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    return _create_registration_options(auth.user, request, db)


@router.post("/passkey/add/verify", summary="Verify an additional passkey")
def add_passkey_verify(
    payload: RegisterVerifyRequest,
    request: Request,
    auth: AuthenticatedUser = Depends(get_current_auth),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    if payload.user_id != auth.user.id:
        raise HTTPException(status_code=403, detail="Passkey must belong to the authenticated user")
    return _verify_passkey_registration(payload, request, db, authenticated=True)


@router.post("/recovery", summary="Use a one-time recovery code to register a new passkey")
def recover_account(payload: RecoveryRequest, request: Request, db: Session = Depends(get_db)) -> dict[str, object]:
    user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None or user.status in {"locked", "disabled"}:
        raise HTTPException(status_code=400, detail="Recovery could not be completed")
    active_passkey = db.scalar(select(Credential.id).where(Credential.user_id == user.id, Credential.status == "active").limit(1))
    if active_passkey is not None:
        raise HTTPException(status_code=409, detail="Account already has an active passkey; use normal sign-in")
    recovery_code = db.scalar(
        select(RecoveryCode)
        .where(RecoveryCode.user_id == user.id, RecoveryCode.code_hash == hash_secret(payload.code), RecoveryCode.used_at.is_(None))
        .with_for_update()
    )
    if recovery_code is None:
        raise HTTPException(status_code=400, detail="Recovery could not be completed")
    recovery_code.used_at = datetime.now(timezone.utc)
    _audit(db, user.id, "recovery_code_used", "recovery_code", str(recovery_code.id), request)
    options = _create_registration_options(user, request, db)
    return {"success": True, "user_id": str(user.id), "options": options, "message": "Recovery code accepted. Register a new passkey; no session has been created."}


@router.post("/passkey/login/options", summary="Generate passkey authentication options")
def login_options(payload: LoginOptionsRequest, request: Request, db: Session = Depends(get_db)) -> dict[str, object]:
    if payload.user_id is not None:
        user = db.get(User, payload.user_id)
    else:
        user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None:
        raise HTTPException(status_code=404, detail="USER_NOT_FOUND")
    if user.status != "active":
        raise HTTPException(status_code=403, detail="USER_LOCKED")
    active_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    now = datetime.now(timezone.utc)
    device_risk_policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    from app.services.risk_v2 import effective_risk_config
    v2_config = effective_risk_config(device_risk_policy.config if device_risk_policy else {})
    velocity_window_seconds = int(v2_config["velocity_window_seconds"])
    policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    velocity_limit = int(policy.max_failed_attempts if policy else v2_config["network_failed_threshold"])
    failed_for_account = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == user.id,
        LoginAttempt.status.in_(("failed", "blocked")),
        LoginAttempt.created_at >= now - timedelta(seconds=velocity_window_seconds),
    )) or 0
    if failed_for_account >= velocity_limit:
        db.add(AuditLog(actor_id=user.id, action="passkey_login_rate_limited", entity_type="user", entity_id=str(user.id), ip_address=client_ip(request), details={"window_seconds": velocity_window_seconds, "failed_attempts": int(failed_for_account), "threshold": velocity_limit}))
        db.commit()
        raise HTTPException(status_code=429, detail="LOGIN_RATE_LIMITED")
    credentials = db.scalars(
        select(Credential).where(Credential.user_id == user.id, Credential.status == "active")
    ).all()
    if not credentials:
        raise HTTPException(status_code=400, detail="No active passkeys are registered")

    options = generate_authentication_options(
        rp_id=get_settings().rp_id,
        challenge=secrets.token_bytes(32),
        timeout=60000,
        allow_credentials=[
            PublicKeyCredentialDescriptor(id=base64url_to_bytes(row.credential_id)) for row in credentials
        ],
        user_verification=UserVerificationRequirement.REQUIRED,
    )
    option_data = json.loads(options_to_json(options))
    db.add(
        WebauthnChallenge(
            id=uuid4(),
            user_id=user.id,
            challenge=option_data["challenge"],
            type="authentication",
            ip_address=client_ip(request),
            expires_at=datetime.now(timezone.utc) + CHALLENGE_TTL,
        )
    )
    db.commit()
    return option_data


@router.post("/passkey/login/failure", summary="Record an authenticator failure for a valid Passkey challenge")
def login_failure(
    payload: PasskeyLoginFailureRequest,
    request: Request,
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if payload.user_id is not None:
        user = db.get(User, payload.user_id)
    else:
        user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None:
        raise HTTPException(status_code=404, detail="USER_NOT_FOUND")

    challenge = db.scalar(
        select(WebauthnChallenge)
        .where(WebauthnChallenge.challenge == payload.challenge)
        .with_for_update()
    )
    now = datetime.now(timezone.utc)
    if (
        challenge is None
        or challenge.type != "authentication"
        or challenge.user_id != user.id
        or challenge.created_at < now - timedelta(minutes=10)
    ):
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE")
    if challenge.used_at is not None:
        raise HTTPException(status_code=409, detail="CHALLENGE_ALREADY_USED")

    challenge.used_at = now
    evaluation, signals = _record_failed_passkey_attempt(db, user, request, now, "authenticator_failed")
    return {
        "success": True,
        "recorded": True,
        "risk_v2": evaluation,
        "failed_attempts_window": signals.get("failed_attempts_window", 0),
    }


@router.post("/passkey/login/verify", response_model=LoginVerifyResponse, summary="Verify passkey and apply risk decision")
def login_verify(payload: LoginVerifyRequest, request: Request, response: Response, db: Session = Depends(get_db)) -> LoginVerifyResponse:
    if payload.user_id is not None:
        user = db.get(User, payload.user_id)
    else:
        user = db.scalar(select(User).where((User.username == payload.username) | (User.email == payload.username)))
    if user is None:
        raise HTTPException(status_code=404, detail="USER_NOT_FOUND")
    if user.status != "active":
        raise HTTPException(status_code=403, detail="USER_LOCKED")
    credential_data = payload.credential.model_dump(by_alias=True)
    if payload.credential.id != payload.credential.rawId:
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL")
    challenge_text, challenge_bytes = _challenge_value(credential_data)
    challenge = db.scalar(
        select(WebauthnChallenge)
        .where(WebauthnChallenge.challenge == challenge_text)
        .with_for_update()
    )
    now = datetime.now(timezone.utc)
    if challenge is None or challenge.type != "authentication" or challenge.user_id != user.id:
        _record_failed_passkey_attempt(db, user, request, now, "challenge_replay")
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE")
    if challenge.used_at is not None:
        _record_failed_passkey_attempt(db, user, request, now, "challenge_replay")
        raise HTTPException(status_code=400, detail="CHALLENGE_ALREADY_USED")
    if challenge.expires_at <= now:
        _record_failed_passkey_attempt(db, user, request, now, "challenge_expired")
        raise HTTPException(status_code=400, detail="CHALLENGE_EXPIRED")

    try:
        credential_id = bytes_to_base64url(base64url_to_bytes(payload.credential.rawId))
    except Exception as exc:
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL") from exc
    credential = db.scalar(
        select(Credential).where(
            Credential.credential_id == credential_id,
            Credential.user_id == user.id,
            Credential.status == "active",
        )
    )
    if credential is None:
        challenge.used_at = now
        revoked = db.scalar(select(Credential.id).where(Credential.user_id == user.id, Credential.credential_id == credential_id, Credential.status == "revoked"))
        _record_failed_passkey_attempt(db, user, request, now, "revoked_credential" if revoked else "unknown_credential")
        raise HTTPException(status_code=401, detail="CREDENTIAL_REVOKED_OR_UNKNOWN")

    settings = get_settings()
    response_data = credential_data.get("response", {})
    user_handle = response_data.get("userHandle") if isinstance(response_data, dict) else None
    if user_handle:
        try:
            matches_user = base64url_to_bytes(user_handle) == user.webauthn_user_id
        except Exception as exc:
            challenge.used_at = now
            _record_failed_passkey_attempt(db, user, request, now, "invalid_user_handle")
            raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL") from exc
        if not matches_user:
            challenge.used_at = now
            _record_failed_passkey_attempt(db, user, request, now, "invalid_user_handle")
            raise HTTPException(status_code=401, detail="INVALID_CREDENTIAL")

    challenge.used_at = now
    db.commit()
    try:
        verified = verify_authentication_response(
            credential=credential_data,
            expected_challenge=challenge_bytes,
            expected_origin=get_settings().origin,
            expected_rp_id=get_settings().rp_id,
            credential_public_key=credential.public_key,
            credential_current_sign_count=credential.sign_count,
            require_user_verification=True,
        )
    except Exception as exc:
        _record_failed_passkey_attempt(db, user, request, now, "invalid_signature")
        raise HTTPException(status_code=400, detail="INVALID_SIGNATURE") from exc

    credential.sign_count = verified.new_sign_count
    credential.last_used_at = now
    user.last_login_at = now
    user.failed_attempts = 0
    ip_address = client_ip(request)
    device = _get_or_create_device(db, user, request, now, count_login=True)
    attempt = LoginAttempt(
        id=uuid4(),
        user_id=user.id,
        username_input=user.username,
        method="passkey",
        status="pending",
        credential_id=credential.id,
        device_id=device.id,
        ip_address=ip_address,
        user_agent=request.headers.get("user-agent", "unknown"),
        is_simulated=False,
    )
    db.add(attempt)
    db.flush()

    try:
        evaluation, trust_policy, integration = evaluate_login_risk_v2(
            db, user=user, device=device, attempt=attempt, now=now,
            authentication_method="passkey",
            challenge_duration_seconds=int((now - challenge.created_at).total_seconds()),
            response_language=request.headers.get("accept-language", "en"),
        )
    except Exception as exc:
        from app.services.login_risk_v2 import LoginRateLimitExceeded

        if isinstance(exc, LoginRateLimitExceeded):
            raise HTTPException(status_code=429, detail="LOGIN_RATE_LIMITED") from exc
        raise
    active_policy = integration["risk_policy"]
    active_policy_id = active_policy.id if active_policy else None
    overall_score = float(evaluation["score"])
    mapped_level = {"LOW": "LOW", "GUARDED": "MEDIUM", "HIGH": "MEDIUM", "CRITICAL": "HIGH"}[evaluation["level"]]
    mapped_action = {"ALLOW": "ALLOW", "MONITOR": "ALLOW", "STEP_UP": "STEP_UP", "BLOCK": "BLOCK"}[evaluation["effective_decision"]]
    evaluation["actual_action"] = mapped_action
    from app.services.risk_evidence import finalize_location_baseline
    location_evidence = evaluation.get("location_evidence") or {}
    baseline_updated = finalize_location_baseline(
        location_evidence,
        authentication_method="passkey",
        security_gate_passed=True,
        accepted=mapped_action == "ALLOW",
        engine_mode=str(evaluation.get("engine_mode", "OBSERVE")),
        proposed_action=str(evaluation.get("recommended_action", evaluation.get("decision", "ALLOW"))),
        actual_decision=mapped_action,
        now=now,
    )
    evaluation["location_evidence"] = location_evidence
    if baseline_updated:
        db.add(AuditLog(
            actor_id=user.id,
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
                "actual_decision": mapped_action,
                "baseline_update_status": location_evidence.get("baseline_update_status"),
            },
        ))
    from types import SimpleNamespace
    result = SimpleNamespace(
        level=mapped_level,
        action=mapped_action,
        explanation=str(evaluation["explanation"]),
        engine="RISK ENGINE V4.1 + GEMINI AI SCORING",
    )
    result_context = {"risk_engine_v2": evaluation, "signals": evaluation["signals"]}
    active_model_id = db.scalar(select(AIModel.id).where(AIModel.status == "active").limit(1))
    assessment_id = uuid4()
    risk_assessment = RiskAssessment(
            id=assessment_id,
            login_attempt_id=attempt.id,
            model_id=active_model_id,
            policy_id=active_policy_id,
            v2_score_fraction=overall_score / 100,
            risk_level=({"LOW": "low", "GUARDED": "medium", "HIGH": "medium", "CRITICAL": "high"}[evaluation["level"]]),
            decision={"ALLOW": "allow", "STEP_UP": "step_up", "BLOCK": "deny"}[result.action],
            features=result_context,
            explanation={"summary": result.explanation, "engine": result.engine, "risk_engine_v2": evaluation},
        )
    db.add(risk_assessment)
    attempt.status = {"ALLOW": "success", "STEP_UP": "step_up_required", "BLOCK": "blocked"}[result.action]
    attempt.completed_at = now
    _audit(db, user.id, "passkey_login_risk_evaluated", "login_attempt", str(attempt.id), request)
    if evaluation["decision"] == "MONITOR":
        db.add(AuditLog(actor_id=user.id, action="risk_engine_v2_monitor", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=client_ip(request), details={"score": overall_score, "config_version": evaluation["config_version"]}))
    if result.action == "ALLOW":
        session, token = _new_session(db, user, attempt, credential, result.level, request, False)
        db.commit()
        set_auth_cookie(response, token, session.expires_at)
        return LoginVerifyResponse(
            success=True, authentication="verified", score=int(overall_score),
            risk_level=result.level, action="ALLOW", engine=result.engine, session_id=session.id, access_token=token,
            explanation=result.explanation, risk_v2=evaluation,
            message="FIDO2 verified; risk allows login.", role=user.role,
            requires_password_setup=requires_password_setup(db, user.id),
        )

    if result.action == "STEP_UP":
        credential_rows = db.scalars(select(Credential).where(Credential.user_id == user.id, Credential.status == "active")).all()
        options = generate_authentication_options(
            rp_id=get_settings().rp_id,
            challenge=secrets.token_bytes(32),
            timeout=60000,
            allow_credentials=[PublicKeyCredentialDescriptor(id=base64url_to_bytes(row.credential_id)) for row in credential_rows],
            user_verification=UserVerificationRequirement.REQUIRED,
        )
        options_data = json.loads(options_to_json(options))
        challenge_row = StepUpChallenge(
            id=uuid4(),
            login_attempt_id=attempt.id,
            user_id=user.id,
            method="passkey",
            code_hash=hash_secret(options_data["challenge"]),
            expires_at=now + CHALLENGE_TTL,
        )
        step_challenge = WebauthnChallenge(
            id=uuid4(), user_id=user.id, challenge=options_data["challenge"], type="authentication",
            ip_address=client_ip(request), expires_at=now + CHALLENGE_TTL,
        )
        db.add_all([challenge_row, step_challenge])
        assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id))
        persist_security_alert(db,
            SecurityAlert(
                id=uuid4(),
                user_id=user.id,
                risk_assessment_id=assessment.id if assessment else None,
                type="high_risk_login",
                severity="warning",
            message=f"Additional Passkey verification required by Risk Engine V4: {result.explanation}",
            ), notify_admins=True
        )
        db.commit()
        return LoginVerifyResponse(
            success=False, authentication="verified", score=int(overall_score),
            risk_level="MEDIUM", action="STEP_UP", engine=result.engine, step_up_required=True,
            explanation=result.explanation, risk_v2=evaluation,
            step_up_challenge_id=challenge_row.id if challenge_row else None,
            step_up_options=options_data,
            message="Complete the second Passkey verification to create a session.",
            role=user.role,
            requires_password_setup=requires_password_setup(db, user.id),
        )

    assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id))
    persist_security_alert(db,
        SecurityAlert(
            id=uuid4(),
            user_id=user.id,
            risk_assessment_id=assessment.id if assessment else None,
            type="high_risk_login",
            severity="critical",
            message=f"Passkey login blocked by Risk Engine V4: {result.explanation}",
        ), notify_admins=True
    )
    _audit(db, user.id, "high_risk_login_blocked", "login_attempt", str(attempt.id), request)
    db.commit()
    return LoginVerifyResponse(
        success=False, authentication="verified", score=int(overall_score),
        risk_level="HIGH", action="BLOCK", engine=result.engine,
        explanation=result.explanation, risk_v2=evaluation,
        message="FIDO2 verified; risk policy blocked the login.",
    )


@router.post("/step-up/passkey/verify", response_model=SessionResponse, summary="Verify the second Passkey assertion and create a session")
def verify_passkey_step_up(
    payload: StepUpPasskeyVerifyRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
) -> SessionResponse:
    step_up = db.scalar(select(StepUpChallenge).where(StepUpChallenge.id == payload.step_up_challenge_id).with_for_update())
    now = datetime.now(timezone.utc)
    if step_up is None or step_up.method != "passkey" or step_up.status != "pending":
        raise HTTPException(status_code=400, detail="STEP_UP_REQUIRED")
    if step_up.expires_at <= now:
        step_up.status = "expired"
        _record_step_up_failure(db, step_up.login_attempt_id, "expired", now)
        db.commit()
        raise HTTPException(status_code=400, detail="STEP_UP_EXPIRED")
    attempt = db.get(LoginAttempt, step_up.login_attempt_id)
    user = db.get(User, step_up.user_id)
    if attempt is None or user is None or user.status != "active":
        raise HTTPException(status_code=403, detail="Account is unavailable")

    credential_data = payload.credential.model_dump(by_alias=True)
    if payload.credential.id != payload.credential.rawId:
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL")
    challenge_text, challenge_bytes = _challenge_value(credential_data)
    webauthn_challenge = db.scalar(select(WebauthnChallenge).where(WebauthnChallenge.challenge == challenge_text).with_for_update())
    if webauthn_challenge is None or webauthn_challenge.user_id != user.id or webauthn_challenge.type != "authentication":
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE")
    if not secrets.compare_digest(step_up.code_hash, hash_secret(challenge_text)):
        raise HTTPException(status_code=400, detail="INVALID_CHALLENGE")
    if webauthn_challenge.used_at is not None or webauthn_challenge.expires_at <= now:
        raise HTTPException(status_code=400, detail="CHALLENGE_EXPIRED_OR_USED")

    try:
        credential_id = bytes_to_base64url(base64url_to_bytes(payload.credential.rawId))
    except Exception as exc:
        raise HTTPException(status_code=400, detail="INVALID_CREDENTIAL") from exc
    credential = db.scalar(select(Credential).where(Credential.user_id == user.id, Credential.credential_id == credential_id, Credential.status == "active").with_for_update())
    if credential is None:
        webauthn_challenge.used_at = now
        step_up.status = "failed"
        _record_step_up_failure(db, attempt.id, "credential_unavailable", now)
        db.commit()
        raise HTTPException(status_code=401, detail="CREDENTIAL_REVOKED_OR_UNKNOWN")

    response_data = credential_data.get("response", {})
    user_handle = response_data.get("userHandle") if isinstance(response_data, dict) else None
    if user_handle:
        try:
            if base64url_to_bytes(user_handle) != user.webauthn_user_id:
                raise ValueError("User handle does not match")
        except Exception as exc:
            webauthn_challenge.used_at = now
            step_up.status = "failed"
            _record_step_up_failure(db, attempt.id, "invalid_user_handle", now)
            db.commit()
            raise HTTPException(status_code=401, detail="INVALID_CREDENTIAL") from exc

    webauthn_challenge.used_at = now
    try:
        verified = verify_authentication_response(
            credential=credential_data,
            expected_challenge=challenge_bytes,
            expected_origin=get_settings().origin,
            expected_rp_id=get_settings().rp_id,
            credential_public_key=credential.public_key,
            credential_current_sign_count=credential.sign_count,
            require_user_verification=True,
        )
    except Exception as exc:
        step_up.status = "failed"
        _record_step_up_failure(db, attempt.id, "invalid_signature", now)
        _record_failed_passkey_attempt(db, user, request, now, "invalid_step_up_signature")
        db.commit()
        raise HTTPException(status_code=401, detail="INVALID_SIGNATURE") from exc

    credential.sign_count = verified.new_sign_count
    credential.last_used_at = now
    step_up.status = "verified"
    step_up.verified_at = now
    attempt.status = "success"
    attempt.completed_at = now
    assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id).with_for_update())
    if assessment is not None:
        feature_snapshot = dict(assessment.features or {})
        evaluation = dict(feature_snapshot.get("risk_engine_v2") or {})
        location_evidence = dict(evaluation.get("location_evidence") or {})
        from app.services.risk_evidence import finalize_location_baseline
        baseline_updated = finalize_location_baseline(
            location_evidence,
            authentication_method="passkey",
            security_gate_passed=True,
            accepted=True,
            engine_mode=str(evaluation.get("engine_mode", "OBSERVE")),
            proposed_action=str(evaluation.get("recommended_action", evaluation.get("decision", "STEP_UP"))),
            actual_decision="ALLOW",
            now=now,
            step_up_completed=True,
        )
        evaluation["location_evidence"] = location_evidence
        evaluation["actual_action"] = "ALLOW"
        evaluation["effective_decision"] = "ALLOW"
        evaluation["step_up_completed"] = True
        assessment.decision = "allow"
        feature_snapshot["risk_engine_v2"] = evaluation
        assessment.features = feature_snapshot
        explanation_snapshot = dict(assessment.explanation or {})
        explanation_snapshot["risk_engine_v2"] = evaluation
        assessment.explanation = explanation_snapshot
        if baseline_updated:
            db.add(AuditLog(
                actor_id=user.id,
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
                    "actual_decision": "ALLOW",
                    "baseline_update_status": location_evidence.get("baseline_update_status"),
                    "step_up_completed": True,
                },
            ))
    session, token = _new_session(db, user, attempt, credential, "MEDIUM", request, True)
    _audit(db, user.id, "passkey_step_up_verified", "login_attempt", str(attempt.id), request)
    db.commit()
    set_auth_cookie(response, token, session.expires_at)
    return SessionResponse(success=True, session_id=session.id, access_token=token, step_up_completed=True, role=user.role, requires_password_setup=requires_password_setup(db, user.id))


@router.post("/step-up/verify", response_model=SessionResponse, summary="Verify a legacy email OTP challenge and create the session")
def verify_step_up(
    payload: StepUpVerifyRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
) -> SessionResponse:
    challenge = db.scalar(
        select(StepUpChallenge).where(StepUpChallenge.id == payload.step_up_challenge_id).with_for_update()
    )
    now = datetime.now(timezone.utc)
    if challenge is None or challenge.status != "pending":
        raise HTTPException(status_code=400, detail="STEP_UP_REQUIRED")
    if challenge.method != "email_otp":
        raise HTTPException(status_code=400, detail="STEP_UP_METHOD_MISMATCH")
    if challenge.expires_at <= now:
        challenge.status = "expired"
        _record_step_up_failure(db, challenge.login_attempt_id, "expired", now)
        db.commit()
        raise HTTPException(status_code=400, detail="STEP_UP_EXPIRED")
    if challenge.attempts >= challenge.max_attempts:
        challenge.status = "failed"
        _record_step_up_failure(db, challenge.login_attempt_id, "attempt_limit", now)
        db.commit()
        raise HTTPException(status_code=429, detail="Too many OTP attempts")
    if not secrets.compare_digest(challenge.code_hash, hash_secret(payload.code)):
        challenge.attempts += 1
        if challenge.attempts >= challenge.max_attempts:
            challenge.status = "failed"
            _record_step_up_failure(db, challenge.login_attempt_id, "invalid_otp_attempt_limit", now)
        db.commit()
        raise HTTPException(status_code=401, detail="INVALID_OTP")

    attempt = db.get(LoginAttempt, challenge.login_attempt_id)
    user = db.get(User, challenge.user_id)
    if attempt is None or user is None:
        raise HTTPException(status_code=404, detail="Login attempt or user was not found")
    credential = db.get(Credential, attempt.credential_id) if attempt.credential_id else None
    if credential is None:
        raise HTTPException(status_code=404, detail="Credential was not found")
    assessment = db.scalar(select(RiskAssessment).where(RiskAssessment.login_attempt_id == attempt.id).with_for_update())
    if assessment is not None:
        feature_snapshot = dict(assessment.features or {})
        evaluation = dict(feature_snapshot.get("risk_engine_v2") or {})
        evaluation.update({"actual_action": "ALLOW", "effective_decision": "ALLOW", "step_up_completed": True})
        feature_snapshot["risk_engine_v2"] = evaluation
        assessment.features = feature_snapshot
        explanation_snapshot = dict(assessment.explanation or {})
        explanation_snapshot["risk_engine_v2"] = evaluation
        assessment.explanation = explanation_snapshot
        assessment.decision = "allow"
    challenge.status = "verified"
    challenge.verified_at = now
    attempt.status = "success"
    attempt.completed_at = now
    session, token = _new_session(db, user, attempt, credential, "MEDIUM", request, True)
    _audit(db, user.id, "step_up_verified", "login_attempt", str(attempt.id), request)
    db.commit()
    set_auth_cookie(response, token, session.expires_at)
    return SessionResponse(success=True, session_id=session.id, access_token=token, step_up_completed=True, role=user.role, requires_password_setup=requires_password_setup(db, user.id))


@router.post("/passkey/logout", summary="Revoke the current session")
def logout(
    payload: LogoutRequest,
    request: Request,
    response: Response,
    auth: AuthenticatedUser = Depends(get_current_auth),
    db: Session = Depends(get_db),
) -> dict[str, object]:
    if payload.session_id != auth.session.id:
        raise HTTPException(status_code=403, detail="You can only revoke your current session here")
    auth.session.revoked_at = datetime.now(timezone.utc)
    auth.session.revoked_reason = "user_logout"
    _audit(db, auth.user.id, "logout", "session", str(auth.session.id), request)
    db.commit()
    clear_auth_cookie(response)
    return {"success": True, "message": "Logout successful"}
