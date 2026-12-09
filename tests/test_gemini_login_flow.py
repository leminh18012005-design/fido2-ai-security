from pathlib import Path
import os
import sys
from types import SimpleNamespace
from uuid import uuid4

from fastapi import Response
from starlette.requests import Request

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://validation:validation@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "validation-only-secret")
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.routers import account as account_router
from app.schemas.account import PasswordLoginRequest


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
        return SimpleNamespace(first=lambda: (self.user, self.extension))

    def scalars(self, _query):
        return EmptyRows()

    def add(self, value):
        self.added.append(value)

    def flush(self):
        pass

    def commit(self):
        pass


def test_password_step_up_without_passkey_denies_without_challenge_or_session(monkeypatch):
    from app.services import login_risk
    from app.models.entities import LoginAttempt, StepUpChallenge, UserSession

    user = SimpleNamespace(id=uuid4(), username="new.user", status="active", role="user",
                           failed_attempts=0, locked_until=None, last_login_at=None)
    extension = SimpleNamespace(password_hash="stored-hash")
    db = FakeDB(user, extension)
    device = SimpleNamespace(id=uuid4(), first_seen_at=None)
    monkeypatch.setattr(account_router, "require_account_schema", lambda _db: None)
    monkeypatch.setattr(account_router, "verify_password", lambda *_args: (True, False))
    monkeypatch.setattr(account_router, "_get_or_create_device", lambda *_args, **_kwargs: device)
    monkeypatch.setattr(login_risk, "assess_login", lambda *_args, **_kwargs: {
        "risk_score": 47, "decision": "STEP_UP", "decision_source": "LLM",
        "features": {}, "coverage": {}, "reasons": [], "missing_data": [],
        "policy_version": "policy-v1", "prompt_version": "prompt-v1",
        "engine": "GEMINI RISK ASSESSMENT", "fallback_reason": None,
    })
    monkeypatch.setattr(login_risk, "user_explanation", lambda *_args: "Additional verification required")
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
