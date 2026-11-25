import sys
from pathlib import Path
from uuid import uuid4

import pytest
from fastapi import HTTPException, Request

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.models.entities import User, UserAccountExtension, UserSession
from app.routers import account
from app.schemas.account import ChangePasswordRequest
from app.security import AuthenticatedUser
from app.services.passwords import hash_password, verify_password


class QueryStub:
    def filter(self, *_args):
        return self

    def update(self, *_args, **_kwargs):
        return 2


class SessionStub:
    def __init__(self, extension):
        self.extension = extension
        self.added = []
        self.commits = 0
        self.scalar_calls = 0

    def get(self, model, _key):
        return self.extension if model is UserAccountExtension else None

    def scalar(self, _statement):
        self.scalar_calls += 1
        return object() if self.scalar_calls == 1 else self.extension

    def add(self, value):
        self.added.append(value)
        if isinstance(value, UserAccountExtension):
            self.extension = value

    def flush(self):
        pass

    def query(self, _model):
        return QueryStub()

    def commit(self):
        self.commits += 1


def request_stub():
    return Request({"type": "http", "method": "POST", "path": "/auth/password/change", "headers": [], "client": ("127.0.0.1", 9000), "server": ("localhost", 80), "scheme": "http", "query_string": b""})


def make_auth():
    user = User(id=uuid4())
    session = UserSession(id=uuid4())
    return AuthenticatedUser(user, session)


def test_passkey_account_can_set_its_first_password(monkeypatch):
    monkeypatch.setattr(account, "require_account_schema", lambda _db: None)
    db = SessionStub(None)
    result = account.change_password(
        ChangePasswordRequest(new_password="NewLongPassphrase!123", confirm_password="NewLongPassphrase!123"),
        request_stub(), make_auth(), db,
    )
    assert result["password_was_set"] is True
    assert result["requires_password_setup"] is False
    assert verify_password(db.extension.password_hash, "NewLongPassphrase!123")[0]
    assert db.commits == 1


def test_existing_password_requires_current_password(monkeypatch):
    monkeypatch.setattr(account, "require_account_schema", lambda _db: None)
    db = SessionStub(UserAccountExtension(user_id=uuid4(), password_hash=hash_password("OriginalPassphrase!123")))
    with pytest.raises(HTTPException) as raised:
        account.change_password(
            ChangePasswordRequest(new_password="AnotherLongPassphrase!123", confirm_password="AnotherLongPassphrase!123"),
            request_stub(), make_auth(), db,
        )
    assert raised.value.status_code == 403
    assert db.commits == 0
