from datetime import datetime, timedelta, timezone
import secrets
from uuid import uuid4

from authlib.integrations.starlette_client import OAuth
from fastapi import APIRouter, Depends, HTTPException, Request, Response
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import AuditLog, LoginAttempt, RiskPolicy, User, UserAccountExtension, UserSession
from app.schemas.account import ChangePasswordRequest, PasswordLoginRequest, PasswordRegisterRequest
from app.security import AuthenticatedUser, create_session_token, get_current_auth, hash_secret, set_auth_cookie
from app.services.account_schema import account_schema_ready, require_account_schema
from app.services.passwords import hash_password, password_policy_error, verify_password
from app.utils.request import client_ip

router = APIRouter(prefix="/auth", tags=["account authentication"])


def _session(db: Session, user: User, method: str, request: Request) -> tuple[str, object]:
    now = datetime.now(timezone.utc)
    attempt = LoginAttempt(
        id=uuid4(), user_id=user.id, username_input=user.email, method=method,
        status="success", ip_address=client_ip(request),
        user_agent=request.headers.get("user-agent", "unknown"), completed_at=now,
    )
    db.add(attempt)
    db.flush()
    token = create_session_token()
    policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    ttl_minutes = int(policy.session_ttl_minutes) if policy else 480
    session = UserSession(
        id=uuid4(), user_id=user.id, login_attempt_id=attempt.id,
        refresh_token_hash=hash_secret(token), ip_address=client_ip(request),
        user_agent=request.headers.get("user-agent", "unknown"), expires_at=now + timedelta(minutes=ttl_minutes),
    )
    user.last_login_at = now
    db.add(session)
    db.add(AuditLog(actor_id=user.id, action=f"{method}_login", entity_type="user", entity_id=str(user.id), ip_address=client_ip(request), details={}))
    return token, session


@router.get("/features")
def account_features(db: Session = Depends(get_db)) -> dict[str, object]:
    settings = get_settings()
    return {
        "password": True,
        "google": settings.google_is_configured,
        "account_schema_ready": account_schema_ready(db),
        "risk_engine": "MOCK AI" if settings.mock_ai_enabled else "GEMINI AI",
        "gemini_configured": bool(
            settings.gemini_api_key and settings.gemini_api_key.get_secret_value().strip()
        ),
    }


@router.post("/password/register")
def password_register(payload: PasswordRegisterRequest, request: Request, response: Response, db: Session = Depends(get_db)) -> dict[str, object]:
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
        token, session = _session(db, user, "password", request)
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail="Email hoặc tên người dùng đã được sử dụng.") from exc
    set_auth_cookie(response, token, session.expires_at)
    return {"success": True, "user_id": str(user.id), "session_id": str(session.id), "access_token": token, "role": user.role, "requires_password_setup": False}


@router.post("/password/login")
def password_login(payload: PasswordLoginRequest, request: Request, response: Response, db: Session = Depends(get_db)) -> dict[str, object]:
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
        db.commit()
        raise HTTPException(status_code=401, detail="Email hoặc mật khẩu không chính xác.")
    user.failed_attempts = 0
    user.locked_until = None
    if needs_rehash:
        extension.password_hash = hash_password(payload.password.get_secret_value())
    token, session = _session(db, user, "password", request)
    db.commit()
    set_auth_cookie(response, token, session.expires_at)
    return {"success": True, "user_id": str(user.id), "session_id": str(session.id), "access_token": token, "role": user.role, "requires_password_setup": False}


@router.post("/password/change")
def password_change(payload: ChangePasswordRequest, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)) -> dict[str, bool]:
    require_account_schema(db)
    extension = db.get(UserAccountExtension, auth.user.id)
    if extension is None:
        extension = UserAccountExtension(user_id=auth.user.id)
        db.add(extension)
        db.flush()
    current = payload.current_password.get_secret_value() if payload.current_password else ""
    if extension.password_hash:
        valid, _ = verify_password(extension.password_hash, current)
        if not valid:
            raise HTTPException(status_code=401, detail="Mật khẩu hiện tại không chính xác.")
    elif not auth.user.email_verified:
        # Passkey-only users can set a password in an authenticated session.
        pass
    error = password_policy_error(payload.new_password.get_secret_value())
    if error:
        raise HTTPException(status_code=422, detail=error)
    extension.password_hash = hash_password(payload.new_password.get_secret_value())
    extension.updated_at = datetime.now(timezone.utc)
    db.commit()
    return {"success": True, "requires_password_setup": False}


def _oauth_client() -> OAuth:
    settings = get_settings()
    if not settings.google_is_configured:
        raise HTTPException(status_code=503, detail="GOOGLE_LOGIN_NOT_CONFIGURED")
    oauth = OAuth()
    oauth.register(name="google", client_id=settings.google_client_id, client_secret=settings.google_client_secret, server_metadata_url="https://accounts.google.com/.well-known/openid-configuration", client_kwargs={"scope": "openid email profile", "code_challenge_method": "S256"})
    return oauth


@router.get("/google/start")
async def google_start(request: Request, db: Session = Depends(get_db)):
    require_account_schema(db)
    client = _oauth_client().google
    request.session["oauth_action"] = "login"
    return await client.authorize_redirect(request, get_settings().google_redirect_uri)


@router.get("/google/link/start")
async def google_link_start(request: Request, auth: AuthenticatedUser = Depends(get_current_auth), db: Session = Depends(get_db)):
    require_account_schema(db)
    request.session["oauth_action"] = "link"
    request.session["oauth_user_id"] = str(auth.user.id)
    request.session["oauth_session_id"] = str(auth.session.id)
    return await _oauth_client().google.authorize_redirect(request, get_settings().google_redirect_uri)


@router.get("/google/callback")
async def google_callback(request: Request, response: Response, db: Session = Depends(get_db)):
    require_account_schema(db)
    try:
        token = await _oauth_client().google.authorize_access_token(request)
        info = token.get("userinfo") or await _oauth_client().google.userinfo(token=token)
    except Exception as exc:
        raise HTTPException(status_code=400, detail="GOOGLE_AUTHENTICATION_FAILED") from exc
    subject, email = info.get("sub"), str(info.get("email", "")).lower()
    if not subject or not email or info.get("email_verified") is not True:
        raise HTTPException(status_code=401, detail="GOOGLE_EMAIL_NOT_VERIFIED")
    extension = db.scalar(select(UserAccountExtension).where(UserAccountExtension.google_sub == subject))
    action = request.session.pop("oauth_action", "login")
    if action == "link":
        user_id = request.session.pop("oauth_user_id", None)
        session_id = request.session.pop("oauth_session_id", None)
        current_session = db.scalar(select(UserSession).where(UserSession.id == session_id, UserSession.revoked_at.is_(None), UserSession.expires_at > datetime.now(timezone.utc))) if session_id else None
        if not user_id or current_session is None or str(current_session.user_id) != user_id:
            raise HTTPException(status_code=401, detail="GOOGLE_LINK_SESSION_REQUIRED")
        existing_email_user = db.scalar(select(User.id).where(User.email == email))
        if existing_email_user not in (None, current_session.user_id):
            raise HTTPException(status_code=409, detail="GOOGLE_EMAIL_BELONGS_TO_ANOTHER_ACCOUNT")
        existing_subject = db.scalar(select(UserAccountExtension.user_id).where(UserAccountExtension.google_sub == subject))
        if existing_subject not in (None, current_session.user_id):
            raise HTTPException(status_code=409, detail="GOOGLE_ACCOUNT_ALREADY_LINKED")
        user = db.get(User, current_session.user_id)
        extension = db.get(UserAccountExtension, current_session.user_id)
        if extension is None:
            extension = UserAccountExtension(user_id=current_session.user_id)
            db.add(extension)
        extension.google_sub = subject
        extension.google_picture_url = info.get("picture")
        db.commit()
        from fastapi.responses import RedirectResponse
        return RedirectResponse(url=f"{get_settings().frontend_url.rstrip('/')}/auth/callback?linked=google", status_code=303)
    if extension:
        user = db.get(User, extension.user_id)
        if user is None or user.status != "active":
            raise HTTPException(status_code=403, detail="ACCOUNT_UNAVAILABLE")
    else:
        user = db.scalar(select(User).where(User.email == email))
        if user is not None:
            raise HTTPException(status_code=409, detail="ACCOUNT_LINK_REQUIRED_SIGN_IN_WITH_EXISTING_METHOD")
        user = User(id=uuid4(), username=f"g_{uuid4().hex[:20]}", email=email, display_name=(info.get("name") or email.split("@")[0])[:100], webauthn_user_id=secrets.token_bytes(32), role="user", status="active", email_verified=True)
        db.add(user)
        db.flush()
        extension = UserAccountExtension(user_id=user.id)
        db.add(extension)
    extension.google_sub = subject
    extension.google_picture_url = info.get("picture")
    token_value, session = _session(db, user, "google", request)
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(status_code=409, detail="GOOGLE_ACCOUNT_CONFLICT") from exc
    from fastapi.responses import RedirectResponse
    redirect = RedirectResponse(url=f"{get_settings().frontend_url.rstrip('/')}/auth/callback", status_code=303)
    set_auth_cookie(redirect, token_value, session.expires_at)
    return redirect
