"""PostgreSQL-backed outbox worker with short claims and SMTP outside transactions."""

import asyncio
import logging
import random
import smtplib
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from sqlalchemy import or_, select, update

from app.config import Settings
from app.models.entities import EmailOutbox
from app.services.email_transport import OutboxMessage

logger = logging.getLogger(__name__)


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _safe_error(exc: BaseException) -> str:
    code = getattr(exc, "smtp_code", None)
    return f"{type(exc).__name__}:{code}" if isinstance(code, int) else type(exc).__name__


def _is_permanent_smtp_error(exc: BaseException) -> bool:
    if isinstance(exc, smtplib.SMTPRecipientsRefused):
        codes = [response[0] for response in exc.recipients.values() if response]
        return bool(codes) and all(code >= 500 for code in codes)
    if isinstance(exc, smtplib.SMTPResponseException):
        return exc.smtp_code >= 500
    return isinstance(exc, (ValueError, TypeError, KeyError))


def retry_delay_seconds(attempts: int, base_seconds: float, max_seconds: float,
                        *, jitter: float | None = None) -> float:
    exponent = min(max(attempts - 1, 0), 30)
    delay = min(max_seconds, base_seconds * (2 ** exponent))
    jitter_value = random.uniform(0, min(delay * 0.2, max_seconds - delay)) if jitter is None and delay < max_seconds else (jitter or 0)
    return min(max_seconds, delay + max(jitter_value, 0))


def failure_transition(job: OutboxMessage, exc: BaseException, settings: Settings,
                       now: datetime | None = None) -> dict:
    now = now or _utcnow()
    if _is_permanent_smtp_error(exc) or job.attempts >= min(job.max_attempts, settings.email_outbox_max_attempts):
        return {"status": "FAILED", "updated_at": now, "locked_at": None,
                "locked_by": None, "last_error": _safe_error(exc)}
    delay = retry_delay_seconds(job.attempts, settings.email_outbox_retry_base_seconds,
                                settings.email_outbox_retry_max_seconds)
    return {"status": "PENDING", "next_attempt_at": now + timedelta(seconds=delay),
            "updated_at": now, "locked_at": None, "locked_by": None,
            "last_error": _safe_error(exc)}


class EmailOutboxRepository:
    """Each method owns short-lived sessions; no session crosses the SMTP call."""

    def __init__(self, session_factory, settings: Settings, worker_id: str):
        self.session_factory = session_factory
        self.settings = settings
        self.worker_id = worker_id

    def claim_batch(self) -> list[OutboxMessage]:
        now = _utcnow()
        lease_cutoff = now - timedelta(seconds=self.settings.email_outbox_lease_timeout_seconds)
        jobs: list[OutboxMessage] = []
        with self.session_factory() as session:
            with session.begin():
                expired_query = (select(EmailOutbox)
                    .where(EmailOutbox.status == "PROCESSING", EmailOutbox.locked_at <= lease_cutoff)
                    .order_by(EmailOutbox.locked_at)
                    .limit(self.settings.email_outbox_batch_size)
                    .with_for_update(skip_locked=True))
                expired = session.scalars(expired_query).all()
                for row in expired:
                    row.locked_at = None
                    row.locked_by = None
                    row.updated_at = now
                    if row.attempts >= min(row.max_attempts, self.settings.email_outbox_max_attempts):
                        row.status = "FAILED"
                        row.last_error = "LeaseExpiredMaxAttempts"
                    else:
                        row.status = "PENDING"
                        row.next_attempt_at = now
                        row.last_error = "LeaseExpired"

                exhausted = update(EmailOutbox).where(
                    EmailOutbox.status == "PENDING",
                    or_(EmailOutbox.attempts >= EmailOutbox.max_attempts,
                        EmailOutbox.attempts >= self.settings.email_outbox_max_attempts),
                ).values(status="FAILED", last_error="MaxAttemptsExceeded", updated_at=now)
                session.execute(exhausted)

                pending_query = (select(EmailOutbox)
                    .where(EmailOutbox.status == "PENDING", EmailOutbox.next_attempt_at <= now,
                           EmailOutbox.attempts < EmailOutbox.max_attempts,
                           EmailOutbox.attempts < self.settings.email_outbox_max_attempts)
                    .order_by(EmailOutbox.next_attempt_at, EmailOutbox.created_at)
                    .limit(self.settings.email_outbox_batch_size)
                    .with_for_update(skip_locked=True))
                rows = session.scalars(pending_query).all()
                for row in rows:
                    row.status = "PROCESSING"
                    row.attempts += 1
                    row.locked_at = now
                    claim_owner = f"{self.worker_id}:{uuid4().hex}"
                    row.locked_by = claim_owner
                    row.updated_at = now
                    jobs.append(OutboxMessage(
                        id=str(row.id), recipient_email=row.recipient_email,
                        recipient_type=row.recipient_type, subject=row.subject,
                        template_key=row.template_key, payload=dict(row.payload),
                        attempts=row.attempts, max_attempts=row.max_attempts,
                        locked_by=claim_owner,
                    ))
            # session.begin() commits before returning; the caller can now call SMTP.
        return jobs

    def refresh_lease(self, job: OutboxMessage) -> bool:
        now = _utcnow()
        with self.session_factory() as session:
            result = session.execute(update(EmailOutbox).where(
                EmailOutbox.id == job.id, EmailOutbox.status == "PROCESSING",
                EmailOutbox.locked_by == job.locked_by,
            ).values(locked_at=now, updated_at=now))
            session.commit()
            return result.rowcount == 1

    def owns(self, job: OutboxMessage) -> bool:
        with self.session_factory() as session:
            owner_id = session.scalar(select(EmailOutbox.id).where(
                EmailOutbox.id == job.id, EmailOutbox.status == "PROCESSING",
                EmailOutbox.locked_by == job.locked_by,
            ))
            return owner_id is not None

    def mark_sent(self, job: OutboxMessage) -> bool:
        now = _utcnow()
        with self.session_factory() as session:
            result = session.execute(update(EmailOutbox).where(
                EmailOutbox.id == job.id, EmailOutbox.status == "PROCESSING",
                EmailOutbox.locked_by == job.locked_by,
            ).values(status="SENT", sent_at=now, updated_at=now, locked_at=None,
                     locked_by=None, last_error=None))
            session.commit()
            return result.rowcount == 1

    def mark_failed(self, job: OutboxMessage, exc: BaseException) -> bool:
        values = failure_transition(job, exc, self.settings)
        with self.session_factory() as session:
            result = session.execute(update(EmailOutbox).where(
                EmailOutbox.id == job.id, EmailOutbox.status == "PROCESSING",
                EmailOutbox.locked_by == job.locked_by,
            ).values(**values))
            session.commit()
            return result.rowcount == 1


class EmailOutboxWorker:
    def __init__(self, repository: EmailOutboxRepository, transport, settings: Settings):
        self.repository = repository
        self.transport = transport
        self.settings = settings
        self.worker_id = repository.worker_id
        self._stop = asyncio.Event()
        self._send_slots = asyncio.Semaphore(
            min(settings.email_outbox_concurrency, settings.email_outbox_batch_size)
        )

    def request_stop(self) -> None:
        self._stop.set()

    async def _heartbeat(self, job: OutboxMessage) -> None:
        interval = max(1, self.settings.email_outbox_lease_timeout_seconds // 3)
        while True:
            await asyncio.sleep(interval)
            try:
                active = await asyncio.to_thread(self.repository.refresh_lease, job)
                if not active:
                    logger.warning("Email outbox lease ownership was lost")
                    return
            except Exception as exc:
                logger.warning("Email outbox lease refresh failed (%s)", type(exc).__name__)

    async def process(self, job: OutboxMessage) -> None:
        heartbeat = asyncio.create_task(self._heartbeat(job))
        try:
            async with self._send_slots:
                try:
                    if not await asyncio.to_thread(self.repository.owns, job):
                        logger.warning("Email outbox job ownership was lost before SMTP send")
                        return
                except Exception as ownership_error:
                    logger.error("Email outbox ownership check failed (%s)", type(ownership_error).__name__)
                    return
                try:
                    await asyncio.to_thread(self.transport.send, job)
                except Exception as exc:
                    try:
                        updated = await asyncio.to_thread(self.repository.mark_failed, job, exc)
                        if not updated:
                            logger.warning("Email outbox failure state was not updated because lease ownership changed")
                    except Exception as update_error:
                        logger.error("Email outbox failure state update failed (%s)", type(update_error).__name__)
                    logger.warning("Email outbox SMTP attempt failed (%s)", _safe_error(exc))
                else:
                    try:
                        updated = await asyncio.to_thread(self.repository.mark_sent, job)
                        if not updated:
                            logger.warning("Email outbox success state was not updated because lease ownership changed")
                    except Exception as update_error:
                        # SMTP may have accepted delivery; lease recovery can cause a duplicate.
                        logger.error("Email outbox SENT state update failed after SMTP acceptance (%s)",
                                     type(update_error).__name__)
        finally:
            heartbeat.cancel()
            try:
                await heartbeat
            except asyncio.CancelledError:
                pass

    async def run_once(self) -> int:
        jobs = await asyncio.to_thread(self.repository.claim_batch)
        if jobs:
            await asyncio.gather(*(self.process(job) for job in jobs))
        return len(jobs)

    async def run(self) -> None:
        while not self._stop.is_set():
            try:
                claimed = await self.run_once()
            except Exception as exc:
                logger.error("Email outbox polling failed (%s)", type(exc).__name__)
                claimed = 0
            if claimed == 0:
                try:
                    await asyncio.wait_for(self._stop.wait(), timeout=self.settings.email_outbox_poll_interval_seconds)
                except asyncio.TimeoutError:
                    pass

