from hashlib import sha256
import hmac
import secrets
from datetime import datetime, timezone

from fastapi import Depends, HTTPException, Request, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import User, UserSession
from app.services.account_schema import requires_password_setup

bearer_scheme = HTTPBearer(auto_error=False)


def hash_secret(value: str) -> str:
    key = get_settings().session_secret.encode("utf-8")
    return hmac.new(key, value.encode("utf-8"), sha256).hexdigest()


def create_session_token() -> str:
    return secrets.token_urlsafe(32)


def set_auth_cookie(response: Response, token: str, expires_at: datetime) -> None:
    settings = get_settings()
    max_age = max(1, int((expires_at - datetime.now(timezone.utc)).total_seconds()))
    response.set_cookie(
        key=settings.auth_cookie_name,
        value=token,
        max_age=max_age,
        httponly=True,
        secure=settings.auth_cookie_secure,
        samesite=settings.auth_cookie_samesite,
        path="/",
    )


def clear_auth_cookie(response: Response) -> None:
    settings = get_settings()
    response.delete_cookie(
        key=settings.auth_cookie_name,
        path="/",
        httponly=True,
        secure=settings.auth_cookie_secure,
        samesite=settings.auth_cookie_samesite,
    )


class AuthenticatedUser:
    def __init__(self, user: User, session: UserSession):
        self.user = user
        self.session = session


def get_current_auth(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> AuthenticatedUser:
    token = credentials.credentials if credentials is not None else request.cookies.get(get_settings().auth_cookie_name)
    if token is None:
        raise HTTPException(status_code=401, detail="Authentication is required")

    # Cookie-authenticated unsafe requests must originate from a configured
    # frontend. Bearer clients remain backward-compatible and are not subject
    # to cookie CSRF checks.
    if credentials is None and request.method not in {"GET", "HEAD", "OPTIONS"}:
        if request.headers.get("origin") not in get_settings().allowed_origins:
            raise HTTPException(status_code=403, detail="CSRF_ORIGIN_REJECTED")

    token_hash = hash_secret(token)
    session = db.scalar(
        select(UserSession).where(
            UserSession.refresh_token_hash == token_hash,
            UserSession.revoked_at.is_(None),
            UserSession.expires_at > datetime.now(timezone.utc),
        )
    )
    if session is None:
        raise HTTPException(status_code=401, detail="Session is invalid or expired")
    user = db.get(User, session.user_id)
    if user is None or user.status != "active":
        raise HTTPException(status_code=401, detail="Account is unavailable")
    if requires_password_setup(db, user.id) and request.url.path not in {
        "/auth/me",
        "/profile",
        "/profile/avatar",
        "/auth/password/change",
        "/auth/passkey/logout",
    }:
        raise HTTPException(status_code=403, detail="PASSWORD_SETUP_REQUIRED")
    return AuthenticatedUser(user, session)


def require_admin(auth: AuthenticatedUser = Depends(get_current_auth)) -> AuthenticatedUser:
    if auth.user.role != "admin":
        raise HTTPException(status_code=403, detail="Administrator access is required")
    return auth
