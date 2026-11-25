from pathlib import Path
import sys
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from sqlalchemy.exc import SQLAlchemyError

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.models.entities import EmailOutbox
from app.services import email_outbox


class _Insert:
    def __init__(self, captured):
        self.captured = captured

    def values(self, **values):
        self.captured["values"] = values
        return self

    def on_conflict_do_nothing(self, *, index_elements):
        self.captured["conflict"] = index_elements
        return self

    def returning(self, column):
        self.captured["returning"] = column
        return self


def test_enqueue_stages_intent_without_commit_or_smtp(monkeypatch):
    db = MagicMock()
    row_id = uuid4()
    db.scalar.return_value = row_id
    captured = {}
    monkeypatch.setattr(email_outbox, "pg_insert", lambda _model: _Insert(captured))
    result = email_outbox.enqueue_email(
        db, recipient_email="member@example.com", recipient_user_id=uuid4(), recipient_type="USER",
        event_id=uuid4(), event_type="brute_force", subject="Alert", template_key="security_alert_v1",
        payload={"severity": "critical", "summary": "Repeated failures"},
    )
    assert result == row_id
    assert str(EmailOutbox.status.server_default.arg) == "PENDING"
    assert captured["values"]["idempotency_key"]
    assert captured["conflict"]
    db.commit.assert_not_called()
    db.flush.assert_not_called()


def test_unverified_user_is_not_queued_and_admin_recipient_is_configured(monkeypatch):
    db = MagicMock()
    calls = []
    monkeypatch.setattr(email_outbox, "enqueue_email", lambda _db, **kwargs: calls.append(kwargs) or uuid4())
    alert = SimpleNamespace(id=uuid4(), type="brute_force", severity="critical",
                            created_at=SimpleNamespace(isoformat=lambda: "time"))
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=False,
                           display_name="Person", username="person")
    email_outbox.enqueue_security_alert_emails(
        db, alert, user, "ops1@example.com, OPS1@example.com, ops2@example.com")
    assert [call["recipient_email"] for call in calls] == ["ops1@example.com", "ops2@example.com"]
    assert all(call["recipient_type"] == "ADMIN" and call["recipient_user_id"] is None for call in calls)


def test_verified_user_and_admin_recipients_are_queued_separately(monkeypatch):
    db = MagicMock()
    calls = []
    monkeypatch.setattr(email_outbox, "enqueue_email", lambda _db, **kwargs: calls.append(kwargs) or uuid4())
    alert = SimpleNamespace(id=uuid4(), type="high_risk_login", severity="critical",
                            created_at=SimpleNamespace(isoformat=lambda: "time"))
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True,
                           display_name="Person", username="person")
    email_outbox.enqueue_security_alert_emails(db, alert, user, "security@example.com")
    assert [call["recipient_type"] for call in calls] == ["USER", "ADMIN"]
    assert calls[0]["recipient_user_id"] == user.id
    assert calls[1]["recipient_user_id"] is None


def test_empty_admin_recipients_only_queues_verified_user(monkeypatch):
    calls = []
    monkeypatch.setattr(email_outbox, "enqueue_email", lambda _db, **kwargs: calls.append(kwargs) or uuid4())
    alert = SimpleNamespace(id=uuid4(), type="brute_force", severity="critical",
                            created_at=SimpleNamespace(isoformat=lambda: "time"))
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True,
                           display_name="Person", username="person")
    email_outbox.enqueue_security_alert_emails(MagicMock(), alert, user, "")
    assert len(calls) == 1 and calls[0]["recipient_type"] == "USER"


def test_invalid_admin_address_is_ignored_without_blocking_user_email(monkeypatch):
    calls = []
    monkeypatch.setattr(email_outbox, "enqueue_email", lambda _db, **kwargs: calls.append(kwargs) or uuid4())
    alert = SimpleNamespace(id=uuid4(), type="brute_force", severity="critical",
                            created_at=SimpleNamespace(isoformat=lambda: "time"))
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True,
                           display_name="Person", username="person")
    email_outbox.enqueue_security_alert_emails(MagicMock(), alert, user, "bad address, admin@example.com")
    assert [call["recipient_type"] for call in calls] == ["USER", "ADMIN"]
    assert calls[1]["recipient_email"] == "admin@example.com"


def test_idempotency_is_stable_for_recipient_case_and_whitespace():
    event_id = uuid4()
    assert email_outbox._idempotency_key(event_id, " Ops@example.com ") == \
        email_outbox._idempotency_key(event_id, "ops@EXAMPLE.com")


def test_retry_uses_same_idempotency_key_and_duplicate_insert_is_noop(monkeypatch):
    db = MagicMock()
    db.scalar.side_effect = [uuid4(), None]
    captured = {}
    monkeypatch.setattr(email_outbox, "pg_insert", lambda _model: _Insert(captured))
    kwargs = dict(recipient_email="person@example.com", recipient_user_id=uuid4(), recipient_type="USER",
                  event_id=uuid4(), event_type="brute_force", subject="Alert",
                  template_key="security_alert_v1", payload={"severity": "critical"})
    first = email_outbox.enqueue_email(db, **kwargs)
    first_key = captured["values"]["idempotency_key"]
    second = email_outbox.enqueue_email(db, **kwargs)
    assert first is not None and second is None
    assert captured["values"]["idempotency_key"] == first_key


def test_alert_payload_and_subject_use_safe_event_fields_not_raw_alert_message(monkeypatch):
    calls = []
    monkeypatch.setattr(email_outbox, "enqueue_email", lambda _db, **kwargs: calls.append(kwargs) or uuid4())
    secret_marker = "refresh_token_DO_NOT_INCLUDE"
    alert = SimpleNamespace(id=uuid4(), type="high_risk_login", severity="critical", message=secret_marker,
                            created_at=SimpleNamespace(isoformat=lambda: "time"))
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True,
                           display_name="Person", username="person")
    email_outbox.enqueue_security_alert_emails(MagicMock(), alert, user)
    assert secret_marker not in calls[0]["subject"]
    assert secret_marker not in repr(calls[0]["payload"])


def test_payload_rejects_secret_fields():
    with pytest.raises(ValueError):
        email_outbox._validate_payload({"severity": "critical", "access_token": "never-store"})


def test_nested_payload_is_rejected():
    with pytest.raises(ValueError):
        email_outbox._validate_payload({"summary": {"password": "hidden"}})


def test_enqueue_database_error_propagates_without_commit(monkeypatch):
    db = MagicMock()
    db.scalar.side_effect = SQLAlchemyError("outbox insert failed")
    monkeypatch.setattr(email_outbox, "pg_insert", lambda _model: _Insert({}))
    with pytest.raises(SQLAlchemyError):
        email_outbox.enqueue_email(
            db, recipient_email="person@example.com", recipient_user_id=uuid4(), recipient_type="USER",
            event_id=uuid4(), event_type="brute_force", subject="Alert", template_key="security_alert_v1",
            payload={"severity": "critical"},
        )
    db.commit.assert_not_called()


def test_outbox_enqueue_module_has_no_smtp_transport():
    assert not hasattr(email_outbox, "smtplib")


def test_security_alert_enqueues_into_same_caller_session(monkeypatch):
    from app.services import notifications

    db = MagicMock()
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True)
    alert = SimpleNamespace(id=uuid4(), user_id=user.id, type="brute_force", severity="critical",
                            message="failure count", created_at=SimpleNamespace(isoformat=lambda: "time"), resolved_at=None)
    db.get.return_value = user
    monkeypatch.setattr(notifications, "add_notification", lambda *_args, **_kwargs: SimpleNamespace(title="Brute force"))
    monkeypatch.setattr(notifications, "get_settings", lambda: SimpleNamespace(
        security_alert_email_enabled=True, admin_alert_emails="admin@example.com"))
    enqueue = MagicMock()
    monkeypatch.setattr(notifications, "enqueue_security_alert_emails", enqueue)
    notifications.mirror_security_alert(db, alert, notify_admins=False, send_email=True)
    enqueue.assert_called_once_with(db, alert, user, "admin@example.com")
    db.commit.assert_not_called()


def test_integrated_enqueue_error_propagates_after_notification_staging(monkeypatch):
    from app.services import notifications

    db = MagicMock()
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True)
    db.get.return_value = user
    notification_staged = MagicMock()
    monkeypatch.setattr(notifications, "add_notification", lambda *_args, **_kwargs: notification_staged)
    monkeypatch.setattr(notifications, "get_settings", lambda: SimpleNamespace(
        security_alert_email_enabled=True, admin_alert_emails=""))
    monkeypatch.setattr(notifications, "enqueue_security_alert_emails",
                        lambda *_args, **_kwargs: (_ for _ in ()).throw(SQLAlchemyError("outbox failed")))
    alert = SimpleNamespace(id=uuid4(), user_id=user.id, type="brute_force", severity="critical",
                            message="internal detail", created_at=SimpleNamespace(isoformat=lambda: "time"),
                            resolved_at=None)
    with pytest.raises(SQLAlchemyError):
        notifications.mirror_security_alert(db, alert, notify_admins=False, send_email=True)
    db.commit.assert_not_called()


def test_send_email_false_does_not_enqueue_outbox(monkeypatch):
    from app.services import notifications

    db = MagicMock()
    user = SimpleNamespace(id=uuid4(), email="person@example.com", email_verified=True)
    db.get.return_value = user
    monkeypatch.setattr(notifications, "add_notification", lambda *_args, **_kwargs: None)
    monkeypatch.setattr(notifications, "enqueue_security_alert_emails",
                        lambda *_args, **_kwargs: pytest.fail("outbox should not be enqueued"))
    monkeypatch.setattr(notifications, "get_settings", lambda: SimpleNamespace(
        security_alert_email_enabled=True, admin_alert_emails="admin@example.com"))
    alert = SimpleNamespace(id=uuid4(), user_id=user.id, type="passkey_added", severity="info", message="Added")
    notifications.mirror_security_alert(db, alert, notify_admins=False, send_email=False)


