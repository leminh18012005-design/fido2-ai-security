from datetime import datetime, timedelta, timezone
from pathlib import Path
import sys
from types import SimpleNamespace
from uuid import uuid4
import asyncio
import smtplib
import threading
import time

import pytest
from sqlalchemy.dialects import postgresql

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.config import Settings
from app.services.email_outbox_worker import (
    EmailOutboxRepository, EmailOutboxWorker, failure_transition, retry_delay_seconds,
)
from app.services.email_transport import OutboxMessage, SMTPTransport, render_message


def make_settings(**changes):
    values = dict(database_url="sqlite+pysqlite:///:memory:", session_secret="test-only",
                  email_outbox_poll_interval_seconds=0.01, email_outbox_batch_size=2,
                  email_outbox_lease_timeout_seconds=120, email_outbox_max_attempts=3,
                  email_outbox_concurrency=5,
                  email_outbox_retry_base_seconds=10, email_outbox_retry_max_seconds=60,
                  email_outbox_shutdown_timeout_seconds=30, email_smtp_timeout_seconds=5,
                  security_alert_email_enabled=False, smtp_host=None, smtp_from_email=None)
    values.update(changes)
    return Settings(**values)


def make_job(**changes):
    values = dict(id=str(uuid4()), recipient_email="person@example.com", recipient_type="USER",
                  subject="Security alert", template_key="security_alert_v1",
                  payload={"display_name": "Person", "event_type": "brute_force",
                           "severity": "critical", "occurred_at": "time", "summary": "Failures"},
                  attempts=1, max_attempts=3, locked_by="worker-a")
    values.update(changes)
    return OutboxMessage(**values)


class Transaction:
    def __init__(self, session): self.session = session
    def __enter__(self): return self
    def __exit__(self, *_args): self.session.committed = True


class Session:
    def __init__(self, results=()):
        self.results = list(results)
        self.queries, self.statements = [], []
        self.committed = False
    def __enter__(self): return self
    def __exit__(self, *_args): return False
    def begin(self): return Transaction(self)
    def scalars(self, query):
        self.queries.append(query)
        return SimpleNamespace(all=lambda: self.results.pop(0))
    def execute(self, statement):
        self.statements.append(statement)
        return SimpleNamespace(rowcount=1)
    def commit(self): self.committed = True


def test_postgres_claim_query_is_due_batched_and_skip_locked():
    db = Session([[], []])
    repo = EmailOutboxRepository(lambda: db, make_settings(), "worker-a")
    assert repo.claim_batch() == []
    query = db.queries[1]
    assert query._for_update_arg.skip_locked
    assert query._limit_clause.value == 2
    assert "next_attempt_at" in str(query)
    assert "FOR UPDATE SKIP LOCKED" in str(query.compile(dialect=postgresql.dialect()))
    assert db.committed


def test_claim_commits_processing_and_increments_attempts_before_return():
    row = SimpleNamespace(id=uuid4(), recipient_email="person@example.com", recipient_type="USER",
        subject="s", template_key="security_alert_v1", payload={}, attempts=0, max_attempts=3,
        status="PENDING", locked_at=None, locked_by=None, updated_at=None, created_at=datetime.now(timezone.utc))
    db = Session([[], [row]])
    jobs = EmailOutboxRepository(lambda: db, make_settings(), "worker-a").claim_batch()
    assert row.status == "PROCESSING" and row.attempts == 1 and row.locked_at
    assert row.locked_by.startswith("worker-a:") and jobs[0].locked_by == row.locked_by
    assert db.committed and jobs[0].attempts == 1


@pytest.mark.parametrize("attempts,status", [(1, "PENDING"), (3, "FAILED")])
def test_expired_lease_recovery(attempts, status):
    row = SimpleNamespace(id=uuid4(), status="PROCESSING", attempts=attempts, max_attempts=3,
        locked_at=datetime.now(timezone.utc)-timedelta(hours=1), locked_by="dead", updated_at=None,
        next_attempt_at=None, last_error=None)
    db = Session([[row], []])
    EmailOutboxRepository(lambda: db, make_settings(), "new-worker").claim_batch()
    assert row.status == status and row.locked_at is None and row.locked_by is None


def test_exponential_backoff_is_capped_with_bounded_jitter():
    assert retry_delay_seconds(1, 10, 60, jitter=0) == 10
    assert retry_delay_seconds(2, 10, 60, jitter=0) == 20
    assert retry_delay_seconds(9, 10, 60, jitter=0) == 60
    assert 10 <= retry_delay_seconds(1, 10, 60) <= 12


def test_temporary_permanent_and_exhausted_failure_transitions():
    now = datetime.now(timezone.utc)
    temporary = failure_transition(make_job(), TimeoutError("timeout"), make_settings(), now)
    permanent = failure_transition(make_job(), smtplib.SMTPResponseException(550, b"private"), make_settings(), now)
    exhausted = failure_transition(make_job(attempts=3), TimeoutError(), make_settings(), now)
    assert temporary["status"] == "PENDING" and temporary["next_attempt_at"] > now
    assert permanent["status"] == "FAILED" and "private" not in permanent["last_error"]
    assert exhausted["status"] == "FAILED"


class Repository:
    worker_id = "worker-a"
    def __init__(self, jobs=()): self.jobs, self.events = list(jobs), []
    def claim_batch(self): self.events.append("claim_committed"); return self.jobs
    def owns(self, _job): return True
    def refresh_lease(self, _job): return True
    def mark_sent(self, _job): self.events.append("sent"); return True
    def mark_failed(self, _job, exc): self.events.append(("failed", type(exc).__name__)); return True


class Transport:
    def __init__(self, repository, error=None): self.repository, self.error, self.sent = repository, error, []
    def send(self, item):
        assert self.repository.events[0] == "claim_committed"
        self.sent.append(item)
        if self.error: raise self.error


def test_worker_claims_before_smtp_and_marks_sent_after_success():
    repo = Repository([make_job()])
    transport = Transport(repo)
    worker = EmailOutboxWorker(repo, transport, make_settings())
    assert asyncio.run(worker.run_once()) == 1
    assert repo.events == ["claim_committed", "sent"] and len(transport.sent) == 1


@pytest.mark.parametrize("error", [TimeoutError("timeout"), smtplib.SMTPResponseException(550, b"private")])
def test_smtp_error_updates_outbox_only(error):
    repo = Repository([make_job()])
    asyncio.run(EmailOutboxWorker(repo, Transport(repo, error), make_settings()).run_once())
    assert repo.events[-1] == ("failed", type(error).__name__)


def test_smtp_transport_uses_configured_timeout_with_mock(monkeypatch):
    import app.services.email_transport as module
    observed = {}
    class SMTPStub:
        def __init__(self, host, port, timeout): observed.update(host=host, port=port, timeout=timeout)
        def __enter__(self): return self
        def __exit__(self, *_args): pass
        def starttls(self, **_kwargs): pass
        def send_message(self, message): observed["message"] = message
    monkeypatch.setattr(module.smtplib, "SMTP", SMTPStub)
    config = make_settings(security_alert_email_enabled=True, smtp_host="smtp.invalid", smtp_from_email="from@example.com")
    SMTPTransport(config).send(make_job())
    assert observed["timeout"] == 5 and observed["message"]["To"] == "person@example.com"


def test_template_escapes_html_and_removes_subject_header_injection():
    item = make_job(subject="hello\r\nBcc: bad@example.com", payload={"display_name": "<x>", "summary": "<b>bad</b>"})
    message = render_message(item, "from@example.com", "Security")
    assert "Bcc" not in message
    html_body = message.get_payload()[1].get_content()
    assert "&lt;x&gt;" in html_body and "<x>" not in html_body


def test_shutdown_stops_future_polling_and_worker_is_disabled_by_default():
    repo = Repository([])
    worker = EmailOutboxWorker(repo, Transport(repo), make_settings())
    async def scenario():
        task = asyncio.create_task(worker.run())
        await asyncio.sleep(0)
        worker.request_stop()
        await asyncio.wait_for(task, timeout=1)
    asyncio.run(scenario())
    assert len(repo.events) <= 1
    assert make_settings().email_outbox_worker_enabled is False


def test_fastapi_lifespan_worker_disabled_does_not_require_smtp():
    import app.main as main
    async def scenario():
        async with main.lifespan(main.app):
            return "started"
    assert asyncio.run(scenario()) == "started"


def test_fastapi_lifespan_worker_enabled_without_smtp_fails_fast(monkeypatch):
    import app.main as main
    monkeypatch.setattr(main, "settings", make_settings(email_outbox_worker_enabled=True))
    async def scenario():
        async with main.lifespan(main.app):
            return "should not start"
    with pytest.raises(RuntimeError, match="requires enabled security email"):
        asyncio.run(scenario())


def test_smtp_success_then_sent_update_failure_exposes_duplicate_delivery_window():
    class SentUpdateFailure(Repository):
        def mark_sent(self, _job):
            raise RuntimeError("database unavailable")
    repo = SentUpdateFailure([make_job()])
    transport = Transport(repo)
    asyncio.run(EmailOutboxWorker(repo, transport, make_settings()).run_once())
    assert len(transport.sent) == 1
    # SMTP accepted the message; the durable row remains PROCESSING for lease recovery.
    assert repo.events == ["claim_committed"]


def test_repository_updates_only_outbox_rows():
    db = Session([])
    EmailOutboxRepository(lambda: db, make_settings(), "worker-a").mark_sent(make_job())
    statement = str(db.statements[-1])
    assert "email_outbox" in statement and "notifications" not in statement and "security_alerts" not in statement


def test_worker_refuses_to_send_after_claim_ownership_is_lost():
    class LostOwnershipRepository(Repository):
        def owns(self, _job):
            return False
    repo = LostOwnershipRepository([make_job()])
    transport = Transport(repo)
    asyncio.run(EmailOutboxWorker(repo, transport, make_settings()).run_once())
    assert transport.sent == []


def test_batch_smtp_concurrency_has_a_separate_bound():
    repo = Repository([make_job(id=str(uuid4())) for _ in range(4)])
    gate = threading.Lock()
    state = {"active": 0, "maximum": 0}
    class SlowTransport:
        def send(self, _job):
            with gate:
                state["active"] += 1
                state["maximum"] = max(state["maximum"], state["active"])
            time.sleep(0.03)
            with gate:
                state["active"] -= 1
    settings = make_settings(email_outbox_batch_size=4, email_outbox_concurrency=2)
    asyncio.run(EmailOutboxWorker(repo, SlowTransport(), settings).run_once())
    assert state["maximum"] <= 2


def test_claim_owner_is_unique_per_attempt_and_used_for_state_updates():
    job = make_job(locked_by="worker-a:claim-token-1")
    db = Session([])
    repo = EmailOutboxRepository(lambda: db, make_settings(), "worker-a")
    repo.refresh_lease(job)
    repo.mark_sent(job)
    for statement in db.statements:
        compiled = statement.compile(dialect=postgresql.dialect())
        assert "locked_by" in str(compiled)
        assert job.locked_by in compiled.params.values()


def test_smtp_configuration_rejects_invalid_port_when_worker_enabled():
    with pytest.raises(ValueError):
        make_settings(email_outbox_worker_enabled=True, security_alert_email_enabled=True,
                      smtp_host="smtp.example.com", smtp_from_email="alerts@example.com",
                      smtp_port=70000)


@pytest.mark.parametrize("changes", [
    {"smtp_host": "bad host", "smtp_from_email": "alerts@example.com"},
    {"smtp_host": "smtp.example.com", "smtp_from_email": "not-an-email"},
    {"smtp_host": "smtp.example.com", "smtp_from_email": "alerts@example.com",
     "smtp_username": "user", "smtp_password": "password", "smtp_use_tls": False},
    {"smtp_host": "smtp.example.com", "smtp_from_email": "alerts@example.com", "smtp_use_tls": False},
])
def test_worker_smtp_configuration_rejects_invalid_settings(changes):
    settings = make_settings(email_outbox_worker_enabled=True, security_alert_email_enabled=True, **changes)
    assert settings.smtp_is_configured is False


def test_worker_enabled_requires_email_alert_policy_even_with_smtp_fields():
    settings = make_settings(email_outbox_worker_enabled=True, security_alert_email_enabled=False,
                             smtp_host="smtp.example.com", smtp_from_email="alerts@example.com")
    assert settings.smtp_is_configured is False


def test_empty_queue_does_not_call_transport():
    repo = Repository([])
    transport = Transport(repo)
    assert asyncio.run(EmailOutboxWorker(repo, transport, make_settings()).run_once()) == 0
    assert transport.sent == []


def test_shutdown_during_smtp_cancels_coroutine_and_leaves_job_for_lease_recovery():
    started = threading.Event()
    release = threading.Event()
    class BlockingTransport:
        def send(self, _job):
            started.set()
            release.wait(timeout=2)
    repo = Repository([make_job()])
    worker = EmailOutboxWorker(repo, BlockingTransport(), make_settings())
    async def scenario():
        task = asyncio.create_task(worker.run_once())
        assert await asyncio.to_thread(started.wait, 1)
        worker.request_stop()
        task.cancel()
        with pytest.raises(asyncio.CancelledError):
            await task
        release.set()
        await asyncio.sleep(0)
    asyncio.run(scenario())
    assert repo.events == ["claim_committed"]


def test_lifespan_shutdown_timeout_cancels_worker_task(monkeypatch):
    import app.main as main
    class HangingWorker:
        def __init__(self, *_args):
            self.stopped = False
            self.cancelled = False
        def request_stop(self): self.stopped = True
        async def run(self):
            try:
                await asyncio.Event().wait()
            except asyncio.CancelledError:
                self.cancelled = True
                raise
    instances = []
    def build_worker(*args):
        worker = HangingWorker(*args)
        instances.append(worker)
        return worker
    monkeypatch.setattr(main, "settings", SimpleNamespace(
        email_outbox_worker_enabled=True, smtp_is_configured=True,
        email_outbox_shutdown_timeout_seconds=0.01,
    ))
    monkeypatch.setattr(main, "EmailOutboxRepository", lambda *_args: object())
    monkeypatch.setattr(main, "SMTPTransport", lambda *_args: object())
    monkeypatch.setattr(main, "EmailOutboxWorker", build_worker)
    async def scenario():
        async with main.lifespan(main.app):
            await asyncio.sleep(0)
    asyncio.run(scenario())
    assert len(instances) == 1 and instances[0].stopped and instances[0].cancelled


def test_heartbeat_runs_while_slow_smtp_is_in_progress():
    class HeartbeatRepository(Repository):
        def __init__(self, jobs):
            super().__init__(jobs)
            self.refreshed = threading.Event()
        def refresh_lease(self, _job):
            self.refreshed.set()
            return True
    class SlowTransport:
        def send(self, _job): time.sleep(1.2)
    repo = HeartbeatRepository([make_job()])
    settings = make_settings(email_outbox_lease_timeout_seconds=3, email_smtp_timeout_seconds=1,
                             email_outbox_shutdown_timeout_seconds=10)
    asyncio.run(EmailOutboxWorker(repo, SlowTransport(), settings).run_once())
    assert repo.refreshed.is_set()


def test_retry_and_terminal_updates_are_guarded_by_processing_state_and_claim_token():
    job = make_job(locked_by="worker-a:claim-token-2")
    db = Session([])
    repo = EmailOutboxRepository(lambda: db, make_settings(), "worker-a")
    repo.mark_failed(job, TimeoutError())
    compiled = db.statements[-1].compile(dialect=postgresql.dialect())
    assert "PROCESSING" in compiled.params.values()
    assert job.locked_by in compiled.params.values()

