import os
import sys
from pathlib import Path

from fastapi.testclient import TestClient
from sqlalchemy.exc import SQLAlchemyError

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://postgres:validation-only@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.main import app, engine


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
