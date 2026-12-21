from pathlib import Path
import os
import sys
from types import SimpleNamespace
from uuid import uuid4

from fastapi import HTTPException, Response
from starlette.requests import Request
import pytest

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://validation:validation@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "validation-only-secret")
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.routers import account as account_router
from app.routers import auth as auth_router
from app.schemas.account import PasswordLoginRequest
from app.schemas.auth import RegistrationOptionsRequest


class EmptyRows:
    def all(self):
        return []


class FakeDB:
    def __init__(self, user, extension):
        self.user = user
        self.extension = extension
        self.added = []

    def scalar(self, _query):
        return 0

    def execute(self, _query):
        return SimpleNamespace(first=lambda: (self.user, self.extension), all=lambda: [])

    def scalars(self, _query):
        return EmptyRows()

    def get(self, _model, _pk):
        return self.extension

    def add(self, value):
        self.added.append(value)

    def flush(self):
        pass

    def commit(self):
        pass


def test_password_step_up_without_passkey_denies_without_challenge_or_session(monkeypatch):
    from app.models.entities import LoginAttempt, StepUpChallenge, UserSession

    user = SimpleNamespace(id=uuid4(), username="new.user", status="active", role="user",
                           failed_attempts=0, locked_until=None, last_login_at=None)
    extension = SimpleNamespace(password_hash="stored-hash")
    db = FakeDB(user, extension)
    device = SimpleNamespace(id=uuid4(), first_seen_at=None)
    monkeypatch.setattr(account_router, "require_account_schema", lambda _db: None)
    monkeypatch.setattr(account_router, "verify_password", lambda *_args: (True, False))
    monkeypatch.setattr(account_router, "_get_or_create_device", lambda *_args, **_kwargs: device)
    monkeypatch.setattr(account_router, "evaluate_login_risk_v2", lambda *_args, **_kwargs: (
        {
            "score": 47,
            "level": "GUARDED",
            "decision": "STEP_UP",
            "effective_decision": "STEP_UP",
            "recommended_action": "STEP_UP",
            "explanation": "Additional verification required",
            "signals": {},
        },
        SimpleNamespace(id=uuid4()),
        {"risk_policy": SimpleNamespace(id=uuid4()), "signals": {}},
    ))
    monkeypatch.setattr(account_router, "generate_authentication_options",
                        lambda **_kwargs: (_ for _ in ()).throw(AssertionError("must not create a challenge")))
    monkeypatch.setattr(account_router, "_new_session",
                        lambda *_args, **_kwargs: (_ for _ in ()).throw(AssertionError("must not create a session")))
    request = Request({"type": "http", "headers": [], "client": ("127.0.0.1", 1234),
                       "server": ("testserver", 80), "scheme": "http"})
    payload = PasswordLoginRequest(identifier="new.user", password="LongEnough!Example123")

    result = account_router.password_login(payload, request, Response(), SimpleNamespace(), db)

    assert result["success"] is False
    assert result["step_up_required"] is False
    assert result["action"] == "BLOCK"
    assert result["passkey_setup_url"] == "/recovery"
    assert "session_id" not in result and "step_up_challenge_id" not in result
    assert any(isinstance(row, LoginAttempt) and row.status == "blocked" for row in db.added)
    assert not any(isinstance(row, (StepUpChallenge, UserSession)) for row in db.added)


def test_active_password_user_cannot_register_passkey_unauthenticated():
    user = SimpleNamespace(id=uuid4(), username="victim", email="victim@example.com", status="active", role="user")
    extension = SimpleNamespace(password_hash="argon2-hash")

    class GuardDB:
        def get(self, model, _pk):
            if model.__name__ == "User":
                return user
            if model.__name__ == "UserAccountExtension":
                return extension
            return None

        def scalar(self, _query):
            return None

    request = Request({"type": "http", "headers": [], "client": ("127.0.0.1", 1234),
                       "server": ("testserver", 80), "scheme": "http"})
    payload = RegistrationOptionsRequest(user_id=user.id)

    with pytest.raises(HTTPException) as exc:
        auth_router.registration_options(payload, request, GuardDB())

    assert exc.value.status_code == 409
    assert exc.value.detail == "ACCOUNT_ALREADY_HAS_AUTH_METHOD"
