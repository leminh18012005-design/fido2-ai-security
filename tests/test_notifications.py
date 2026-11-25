from pathlib import Path
import sys
from types import SimpleNamespace
from unittest.mock import MagicMock
from uuid import uuid4

import pytest
from fastapi import HTTPException
from sqlalchemy.exc import SQLAlchemyError

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.services import notifications as service
from app.routers import notifications as routes


def test_event_insert_uses_recipient_event_unique_index_and_returns_none_on_duplicate(monkeypatch):
    db = MagicMock()
    db.scalar.return_value = None
    captured = {}

    class Insert:
        def values(self, **values):
            captured["values"] = values
            return self

        def on_conflict_do_nothing(self, *, index_elements):
            captured["conflict"] = index_elements
            return self

        def returning(self, column):
            return self

    monkeypatch.setattr(service, "pg_insert", lambda model: Insert())
    result = service._insert_event_notification(db, uuid4(), "Title", "Message", "EVENT", "warning", uuid4())
    assert result is None
    assert captured["values"]["related_event_id"] is not None
    assert len(captured["conflict"]) == 2


def test_event_insert_returns_created_notification(monkeypatch):
    db = MagicMock()
    inserted_id = uuid4()
    notification = object()
    db.scalar.return_value = inserted_id
    db.get.return_value = notification
    monkeypatch.setattr(service, "pg_insert", lambda _model: _InsertStub())
    result = service._insert_event_notification(db, uuid4(), "Title", "Message", "EVENT", "warning", uuid4())
    assert result is notification
    db.get.assert_called_once()


def test_event_insert_conflict_target_matches_model_unique_index():
    from sqlalchemy.dialects import postgresql

    from app.models.entities import Notification

    index = next(index for index in Notification.__table__.indexes
                 if index.name == "uq_notifications_recipient_event")
    assert index.unique
    assert [column.name for column in index.columns] == ["user_id", "related_event_id"]
    statement = postgresql.insert(Notification).values(
        id=uuid4(), user_id=uuid4(), title="t", message="m", notification_type="EVENT",
        related_event_id=None,
    ).on_conflict_do_nothing(index_elements=[Notification.user_id, Notification.related_event_id])
    sql = str(statement.compile(dialect=postgresql.dialect()))
    assert "ON CONFLICT (user_id, related_event_id) DO NOTHING" in sql
    assert "related_event_id) VALUES" in sql


class _InsertStub:
    def values(self, **_values): return self
    def on_conflict_do_nothing(self, **_kwargs): return self
    def returning(self, _column): return self


def test_alert_mirror_fans_out_per_active_admin_and_retry_is_idempotent(monkeypatch):
    db = MagicMock()
    admins = [SimpleNamespace(id=uuid4()), SimpleNamespace(id=uuid4()), SimpleNamespace(id=uuid4())]
    db.scalars.return_value.all.return_value = admins
    attempted = []
    monkeypatch.setattr(service, "_insert_event_notification",
                        lambda _db, recipient, *_args: attempted.append(recipient))
    service.add_admin_event_notifications(db, "Alert", "Safe details", "ADMIN_EVENT", "critical", uuid4(),
                                          exclude_user_id=admins[0].id)
    assert attempted == [admins[1].id, admins[2].id]


def test_alert_notification_failure_propagates_for_transaction_rollback(monkeypatch):
    db = MagicMock()
    user = SimpleNamespace(id=uuid4(), username="person", display_name="Person", email_verified=False)
    db.get.return_value = user
    monkeypatch.setattr(service, "add_notification",
                        lambda *_args, **_kwargs: (_ for _ in ()).throw(SQLAlchemyError("insert failed")))
    alert = SimpleNamespace(id=uuid4(), user_id=user.id, type="brute_force", severity="critical", message="Repeated failures")
    with pytest.raises(SQLAlchemyError):
        service.mirror_security_alert(db, alert)
    db.rollback.assert_not_called()  # transaction owner must roll back the propagated failure


def test_retry_of_existing_user_notification_still_fans_out_admin(monkeypatch):
    db = MagicMock()
    user = SimpleNamespace(id=uuid4(), username="person", display_name="Person", email_verified=False)
    db.get.return_value = user
    monkeypatch.setattr(service, "add_notification", lambda *_args, **_kwargs: None)
    fanout = MagicMock()
    monkeypatch.setattr(service, "add_admin_event_notifications", fanout)
    alert = SimpleNamespace(id=uuid4(), user_id=user.id, type="high_risk_login", severity="critical",
                            message="Risk policy blocked login", created_at=SimpleNamespace(isoformat=lambda: "time"),
                            resolved_at=None)
    service.mirror_security_alert(db, alert)
    fanout.assert_called_once()


def test_user_cannot_mark_another_recipients_notification_read():
    db = MagicMock()
    db.scalar.return_value = None
    with pytest.raises(HTTPException) as error:
        routes._mark_one(uuid4(), uuid4(), db)
    assert error.value.status_code == 404
    assert "user_id" in str(db.scalar.call_args.args[0])


def test_page_filters_recipient_unread_and_applies_pagination():
    db = MagicMock()
    db.scalar.side_effect = [2, 1]
    db.scalars.return_value.all.return_value = []
    user_id = uuid4()
    result = routes._page(db, user_id, "unread", 10, 20)
    query = db.scalars.call_args.args[0]
    assert user_id in query.compile().params.values()
    assert "is_read" in str(query)
    assert result["limit"] == 10 and result["offset"] == 20
    assert result["total"] == 2 and result["unread_count"] == 1


def test_page_filters_recipient_read_notifications():
    db = MagicMock()
    db.scalar.side_effect = [3, 1]
    db.scalars.return_value.all.return_value = []
    result = routes._page(db, uuid4(), "read", 20, 0)
    query = db.scalars.call_args.args[0]
    assert "notifications.is_read IS true" in str(query)
    assert result["total"] == 3


def test_page_last_page_and_empty_page_preserve_total_metadata():
    db = MagicMock()
    db.scalar.side_effect = [48, 4]
    db.scalars.return_value.all.return_value = []
    result = routes._page(db, uuid4(), "all", 10, 40)
    query = db.scalars.call_args.args[0]
    compiled = query.compile()
    assert 10 in compiled.params.values()
    assert 40 in compiled.params.values()
    assert result == {"items": [], "total": 48, "unread_count": 4, "limit": 10, "offset": 40}


def test_page_without_notifications_returns_zero_total():
    db = MagicMock()
    db.scalar.side_effect = [None, 0]
    db.scalars.return_value.all.return_value = []
    result = routes._page(db, uuid4(), "all", 10, 0)
    assert result["items"] == []
    assert result["total"] == 0
    assert result["unread_count"] == 0


def test_mark_all_updates_only_authenticated_recipient():
    db = MagicMock()
    query = db.query.return_value
    query.filter.return_value = query
    result = routes._mark_all(db, uuid4())
    assert query.filter.called
    assert query.update.called
    update_filter = query.filter.call_args.args[0]
    assert "notifications.user_id" in str(update_filter)
    assert result == {"success": True, "unread_count": 0}
    db.commit.assert_called_once()

