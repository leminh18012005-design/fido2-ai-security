import os
import sys
from pathlib import Path
from unittest.mock import MagicMock

from fastapi.testclient import TestClient
from sqlalchemy.exc import SQLAlchemyError

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://postgres:validation-only@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.main import app, engine
from app.database import get_db
import app.routers.account as account_router


def test_health_route() -> None:
    response = TestClient(app).get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_required_auth_and_risk_contract_routes_are_documented() -> None:
    paths = app.openapi()["paths"]
    expected = {
        "/auth/passkey/register/options",
        "/auth/passkey/register/verify",
        "/auth/passkey/login/options",
        "/auth/passkey/login/verify",
        "/auth/passkey/logout",
        "/auth/password/register",
        "/auth/password/login",
        "/auth/password/change",
        "/auth/google/start",
        "/auth/google/callback",
        "/profile",
        "/profile/avatar",
        "/risk/evaluate",
        "/risk/chat",
        "/admin/security-alerts/{alert_id}/approve-device",
        "/auth/step-up/passkey/verify",
        "/security/lockdown",
        "/security/overview",
        "/admin/device-trust-policies",
        "/admin/device-trust-policies/{policy_id}",
        "/admin/security-dashboard",
    }
    assert expected.issubset(paths)


def test_http_errors_use_the_shared_response_shape() -> None:
    response = TestClient(app).get("/missing-route")
    assert response.status_code == 404
    assert response.json()["success"] is False
    assert response.json()["error_code"] == "HTTP_404"


def test_validation_errors_use_the_shared_response_shape() -> None:
    response = TestClient(app).post("/auth/passkey/register/options", json={})
    assert response.status_code == 422
    assert response.json()["error_code"] == "VALIDATION_ERROR"
    assert response.json()["details"]["errors"]


def test_database_health_returns_safe_error_when_connection_fails(monkeypatch) -> None:
    def fail_connect():
        raise SQLAlchemyError("simulated connection failure")

    monkeypatch.setattr(engine, "connect", fail_connect)
    response = TestClient(app).get("/health/database")
    assert response.status_code == 503
    assert response.json()["message"] == "Database connection is unavailable"
    assert "simulated" not in response.text


def test_admin_routes_require_a_session() -> None:
    response = TestClient(app).get("/admin/users")
    assert response.status_code == 401
    assert response.json()["error_code"] == "HTTP_401"


def test_password_registration_does_not_create_a_session(monkeypatch) -> None:
    db = MagicMock()
    db.scalar.return_value = None

    def override_get_db():
        yield db

    def fail_session_creation(*args, **kwargs):
        raise AssertionError("Registration must not create a session")

    monkeypatch.setitem(app.dependency_overrides, get_db, override_get_db)
    monkeypatch.setattr(account_router, "require_account_schema", lambda _db: None)
    monkeypatch.setattr(account_router, "hash_password", lambda _password: "hashed-password")
    monkeypatch.setattr(account_router, "_session", fail_session_creation)

    response = TestClient(app).post(
        "/auth/password/register",
        json={
            "username": "new.user",
            "email": "new.user@example.com",
            "display_name": "New User",
            "password": "LongEnough!Example123",
            "confirm_password": "LongEnough!Example123",
        },
    )

    assert response.status_code == 200
    assert response.json()["success"] is True
    assert "access_token" not in response.json()
    assert "session_id" not in response.json()
    assert response.headers.get("set-cookie") is None
