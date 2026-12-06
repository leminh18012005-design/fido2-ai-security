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
        "/auth/passkey/login/failure",
        "/auth/passkey/login/verify",
        "/auth/passkey/logout",
        "/auth/password/register",
        "/auth/password/login",
        "/profile",
        "/profile/avatar",
        "/risk/evaluate",
        "/risk/chat",
        "/auth/step-up/passkey/verify",
        "/security/lockdown",
        "/security/overview",
        "/admin/risk-engine-v2/config",
        "/admin/risk-engine-v2/history",
        "/notifications/admin",
        "/notifications/admin/unread-count",
        "/notifications/admin/read-all",
        "/notifications/admin/{notification_id}/read",
    }
    assert expected.issubset(paths)
    assert "/admin/device-trust-policies" not in paths
    assert "/admin/security-dashboard" not in paths


def test_passkey_authenticator_failure_is_recorded_once_for_issued_challenge(monkeypatch) -> None:
    from datetime import datetime, timedelta, timezone
    from types import SimpleNamespace
    from uuid import uuid4

    import app.routers.auth as auth_router

    user_id = uuid4()
    challenge = SimpleNamespace(
        type="authentication",
        user_id=user_id,
        created_at=datetime.now(timezone.utc) - timedelta(minutes=1),
        used_at=None,
    )
    db = MagicMock()
    db.get.return_value = SimpleNamespace(id=user_id)
    db.scalar.return_value = challenge
    recorded = []
    risk_evaluation = {"score": 12, "score_available": True, "factors": [{"rule_id": "BEHAVIOR_003", "points": 12}]}
    monkeypatch.setattr(
        auth_router,
        "_record_failed_passkey_attempt",
        lambda _db, user, _request, _now, reason: (
            recorded.append((user.id, reason)) or risk_evaluation,
            {"failed_attempts_window": 3},
        ),
    )

    def override_db():
        yield db

    monkeypatch.setitem(app.dependency_overrides, get_db, override_db)
    response = TestClient(app).post(
        "/auth/passkey/login/failure",
        json={"user_id": str(user_id), "challenge": "issued-challenge"},
    )

    assert response.status_code == 200
    assert response.json() == {
        "success": True,
        "recorded": True,
        "risk_v2": risk_evaluation,
        "failed_attempts_window": 3,
    }
    assert challenge.used_at is not None
    assert recorded == [(user_id, "authenticator_failed")]


def test_passkey_authenticator_failure_rejects_reused_challenge(monkeypatch) -> None:
    from datetime import datetime, timezone
    from types import SimpleNamespace
    from uuid import uuid4

    import app.routers.auth as auth_router

    user_id = uuid4()
    challenge = SimpleNamespace(
        type="authentication",
        user_id=user_id,
        created_at=datetime.now(timezone.utc),
        used_at=datetime.now(timezone.utc),
    )
    db = MagicMock()
    db.get.return_value = SimpleNamespace(id=user_id)
    db.scalar.return_value = challenge
    record_attempt = MagicMock()
    monkeypatch.setattr(auth_router, "_record_failed_passkey_attempt", record_attempt)

    def override_db():
        yield db

    monkeypatch.setitem(app.dependency_overrides, get_db, override_db)
    response = TestClient(app).post(
        "/auth/passkey/login/failure",
        json={"user_id": str(user_id), "challenge": "used-challenge"},
    )

    assert response.status_code == 409
    assert response.json()["error_code"] == "CHALLENGE_ALREADY_USED"
    record_attempt.assert_not_called()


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


def test_notification_admin_routes_require_a_session() -> None:
    response = TestClient(app).get("/notifications/admin")
    assert response.status_code == 401


def test_notification_page_is_scoped_to_authenticated_recipient(monkeypatch) -> None:
    from types import SimpleNamespace
    from uuid import uuid4
    import app.routers.notifications as notifications_router
    from app.security import AuthenticatedUser

    user_id = uuid4()
    db = MagicMock()
    db.scalar.side_effect = [1, 1]
    row = SimpleNamespace(id=uuid4(), title="Alert", message="Safe message", notification_type="BRUTE_FORCE",
                          severity="critical", is_read=False, created_at=None, read_at=None, related_event_id=None)
    db.scalars.return_value.all.return_value = [row]
    from app.database import get_db
    def override_db():
        yield db
    monkeypatch.setitem(app.dependency_overrides, get_db, override_db)
    monkeypatch.setitem(app.dependency_overrides, notifications_router.get_current_auth,
                        lambda: AuthenticatedUser(SimpleNamespace(id=user_id, role="user"), SimpleNamespace()))
    response = TestClient(app).get("/notifications")
    assert response.status_code == 200
    assert response.json()["items"][0]["id"] == str(row.id)
    query = db.scalars.call_args.args[0]
    assert user_id in query.compile().params.values()
    app.dependency_overrides.pop(get_db, None)
    app.dependency_overrides.pop(notifications_router.get_current_auth, None)


def test_user_cannot_access_notification_admin_api(monkeypatch) -> None:
    from types import SimpleNamespace
    import app.routers.notifications as notifications_router
    from app.security import AuthenticatedUser
    from app.database import get_db

    db = MagicMock()
    def override_db():
        yield db
    monkeypatch.setitem(app.dependency_overrides, get_db, override_db)
    monkeypatch.setitem(app.dependency_overrides, notifications_router.get_current_auth,
                        lambda: AuthenticatedUser(SimpleNamespace(id="user-id", role="user"), SimpleNamespace()))
    response = TestClient(app).get("/notifications/admin")
    assert response.status_code == 403
    app.dependency_overrides.pop(get_db, None)
    app.dependency_overrides.pop(notifications_router.get_current_auth, None)


def test_password_registration_does_not_create_a_session(monkeypatch) -> None:
    db = MagicMock()
    db.scalar.return_value = None

    def override_get_db():
        yield db

    monkeypatch.setitem(app.dependency_overrides, get_db, override_get_db)
    monkeypatch.setattr(account_router, "require_account_schema", lambda _db: None)
    monkeypatch.setattr(account_router, "hash_password", lambda _password: "hashed-password")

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
