"""Transactional enqueue primitives. This module never commits or contacts SMTP."""

from hashlib import sha256
import logging
from typing import Any
from uuid import UUID, uuid4

from email_validator import EmailNotValidError, validate_email
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.models.entities import EmailOutbox, SecurityAlert, User

_ALLOWED_PAYLOAD_KEYS = frozenset({
    "display_name", "event_type", "severity", "occurred_at", "summary",
    "failed_count", "device_name", "ip_address", "risk_score", "account_label",
})
logger = logging.getLogger(__name__)


def _normalize_email(value: str) -> str | None:
    try:
        return validate_email(value.strip(), check_deliverability=False).normalized
    except EmailNotValidError:
        return None


def _validate_payload(payload: dict[str, Any]) -> dict[str, Any]:
    unknown = set(payload) - _ALLOWED_PAYLOAD_KEYS
    if unknown or any(isinstance(value, (dict, list, tuple, set)) for value in payload.values()):
        raise ValueError("Email outbox payload contains unsupported fields")
    return payload


def _idempotency_key(event_id: UUID, recipient_email: str) -> str:
    canonical = f"{event_id}:{recipient_email.strip().casefold()}"
    return sha256(canonical.encode("utf-8")).hexdigest()


def enqueue_email(db: Session, *, recipient_email: str, recipient_user_id: UUID | None,
                  recipient_type: str, event_id: UUID, event_type: str, subject: str,
                  template_key: str, payload: dict[str, Any]) -> UUID | None:
    """Insert an idempotent outbox intent in the caller-owned transaction.

    Returns the inserted row ID, or None if this event/recipient was already queued.
    It deliberately does not flush/commit separately and never performs network I/O.
    """
    if recipient_type not in {"USER", "ADMIN", "SYSTEM"}:
        raise ValueError("Unsupported email recipient type")
    if recipient_type == "USER" and recipient_user_id is None:
        raise ValueError("User email recipient requires a user ID")
    if recipient_type != "USER" and recipient_user_id is not None:
        raise ValueError("Non-user email recipient cannot reference a user ID")
    safe_payload = _validate_payload(payload)
    normalized_email = _normalize_email(recipient_email)
    if normalized_email is None:
        raise ValueError("Invalid email outbox recipient")
    row_id = uuid4()
    statement = pg_insert(EmailOutbox).values(
        id=row_id,
        recipient_email=normalized_email,
        recipient_user_id=recipient_user_id,
        recipient_type=recipient_type,
        event_id=event_id,
        event_type=event_type[:64],
        subject=subject[:255],
        template_key=template_key[:80],
        payload=safe_payload,
        idempotency_key=_idempotency_key(event_id, normalized_email),
    ).on_conflict_do_nothing(index_elements=[EmailOutbox.idempotency_key]).returning(EmailOutbox.id)
    return db.scalar(statement)


def enqueue_security_alert_emails(db: Session, alert: SecurityAlert, user: User,
                                  admin_alert_emails: str = "") -> list[UUID]:
    """Queue verified-user and explicitly configured admin recipients atomically."""
    summaries = {
        "brute_force": "Repeated authentication failures were detected.",
        "high_risk_login": "A high-risk authentication event was detected.",
        "new_device": "A new device was observed.",
        "impossible_travel": "An unusual travel pattern was detected.",
        "passkey_added": "A passkey was registered.",
        "passkey_revoked": "A passkey was revoked.",
        "recovery_used": "An account recovery method was used.",
        "account_locked": "A security lockdown action was applied.",
    }
    summary = summaries.get(alert.type, "A security event was recorded.")
    occurred_at = alert.created_at.isoformat()
    subject = f"[FIDO2 AI Security] Security alert: {alert.type.replace('_', ' ')}"
    queued: list[UUID] = []
    normalized_user_email = _normalize_email(user.email) if user.email_verified else None
    if user.email_verified and normalized_user_email is None:
        logger.warning("Verified account has an invalid email address; security email was not queued")
    if normalized_user_email is not None:
        row_id = enqueue_email(
            db, recipient_email=normalized_user_email, recipient_user_id=user.id, recipient_type="USER",
            event_id=alert.id, event_type=alert.type, subject=subject,
            template_key="security_alert_v1",
            payload={"display_name": user.display_name, "event_type": alert.type,
                     "severity": alert.severity, "occurred_at": occurred_at, "summary": summary},
        )
        if row_id is not None:
            queued.append(row_id)
    admin_payload = {"account_label": f"{user.username} ({user.id})", "event_type": alert.type,
                     "severity": alert.severity, "occurred_at": occurred_at, "summary": summary}
    normalized_admins: dict[str, str] = {}
    for configured_email in admin_alert_emails.split(","):
        normalized = _normalize_email(configured_email)
        if normalized is None:
            if configured_email.strip():
                logger.warning("Invalid ADMIN_ALERT_EMAILS entry ignored")
            continue
        normalized_admins.setdefault(normalized.casefold(), normalized)
    for recipient in normalized_admins.values():
        row_id = enqueue_email(
            db, recipient_email=recipient, recipient_user_id=None, recipient_type="ADMIN",
            event_id=alert.id, event_type=alert.type, subject=subject,
            template_key="admin_security_alert_v1", payload=admin_payload,
        )
        if row_id is not None:
            queued.append(row_id)
    return queued

