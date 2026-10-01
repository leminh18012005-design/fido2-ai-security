from hashlib import sha256
import hmac
import secrets
from datetime import datetime, timezone

from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.database import get_db
from app.models.entities import User, UserSession

bearer_scheme = HTTPBearer(auto_error=False)


def hash_secret(value: str) -> str:
    key = get_settings().session_secret.encode("utf-8")
    return hmac.new(key, value.encode("utf-8"), sha256).hexdigest()


def create_session_token() -> str:
    return secrets.token_urlsafe(32)


class AuthenticatedUser:
    def __init__(self, user: User, session: UserSession):
        self.user = user
        self.session = session


def get_current_auth(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
) -> AuthenticatedUser:
    if credentials is None:
        raise HTTPException(status_code=401, detail="Authentication is required")
    token_hash = hash_secret(credentials.credentials)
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
    return AuthenticatedUser(user, session)


def require_admin(auth: AuthenticatedUser = Depends(get_current_auth)) -> AuthenticatedUser:
    if auth.user.role != "admin":
        raise HTTPException(status_code=403, detail="Administrator access is required")
    return auth
