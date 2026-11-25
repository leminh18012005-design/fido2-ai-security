import html
import logging
import smtplib
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from uuid import UUID, uuid4

from fastapi import BackgroundTasks
from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.entities import Notification, SecurityAlert, User
from app.services.email_outbox import enqueue_security_alert_emails

logger = logging.getLogger(__name__)


def _email_message(recipient: str, subject: str, text_body: str, html_body: str | None = None) -> EmailMessage:
    settings = get_settings()
    message = EmailMessage()
    message["Subject"] = subject
    message["From"] = f"{settings.smtp_from_name} <{settings.smtp_from_email}>"
    message["To"] = recipient
    message.set_content(text_body)
    if html_body:
        message.add_alternative(html_body, subtype="html")
    return message


def send_security_email(recipient: str, subject: str, body: str, html_body: str | None = None) -> bool:
    settings = get_settings()
    if not settings.security_alert_email_enabled or not settings.smtp_host or not settings.smtp_from_email:
        logger.info("Security alert email not sent: SMTP is not configured or enabled")
        return False
    try:
        message = _email_message(recipient, subject, body, html_body)
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as smtp:
            if settings.smtp_use_tls:
                smtp.starttls()
            if settings.smtp_username and settings.smtp_password:
                smtp.login(settings.smtp_username, settings.smtp_password.get_secret_value())
            smtp.send_message(message)
        return True
    except Exception:
        logger.warning("Security alert email delivery failed", exc_info=True)
        return False


def enqueue_security_email(tasks: BackgroundTasks | None, recipient: str, subject: str, body: str,
                           html_body: str | None = None) -> None:
    if tasks is not None:
        tasks.add_task(send_security_email, recipient, subject, body, html_body)
    # No synchronous fallback: authentication must never wait for an email provider.
    else:
        logger.warning("Security email skipped because no background task queue was provided")


def security_email_content(user: User, event: str, details: str, severity: str) -> tuple[str, str, str]:
    subject = f"[FIDO2 Security Alert] {event}"
    text_body = (f"Hello {user.display_name},\n\nFIDO2 AI Security detected unusual activity related to your account.\n\n"
                 f"Event: {event}\nDetails: {details}\nSeverity: {severity}\n\n"
                 "If this was not you, review your account security settings. This is an automated message.")
    safe = lambda value: html.escape(value, quote=True)
    html_body = ("<div style=\"font-family:Arial,sans-serif;max-width:600px;margin:auto;color:#172033\">"
                 "<div style=\"background:#10253f;color:white;padding:22px;border-radius:12px 12px 0 0\">"
                 "<strong>FIDO2 AI Security</strong><h2 style=\"margin-bottom:0\">Security alert</h2></div>"
                 f"<div style=\"padding:24px;border:1px solid #dce4ee;border-radius:0 0 12px 12px\"><p>Hello {safe(user.display_name)},</p>"
                 "<p>We detected unusual activity related to your account.</p><ul>"
                 f"<li><b>Event:</b> {safe(event)}</li><li><b>Details:</b> {safe(details)}</li>"
                 f"<li><b>Severity:</b> {safe(severity)}</li></ul><p>If this was not you, review your account security settings.</p>"
                 "<small>This is an automated security message. No password or authentication secret is included.</small></div></div>")
    return subject, text_body, html_body


def _existing_notification(db: Session, user_id: UUID, event_id: UUID | None, kind: str,
                           cooldown_minutes: int | None = None) -> bool:
    query = select(Notification.id).where(Notification.user_id == user_id)
    if event_id is not None:
        query = query.where(Notification.related_event_id == event_id)
    else:
        query = query.where(Notification.notification_type == kind)
        if cooldown_minutes:
            query = query.where(Notification.created_at >= datetime.now(timezone.utc) - timedelta(minutes=cooldown_minutes))
    return db.scalar(query.limit(1)) is not None


def add_notification(db: Session, user: User, title: str, message: str, kind: str, severity: str,
                     *, event_id: UUID | None = None, email_tasks: BackgroundTasks | None = None,
                     email_subject: str | None = None, email_body: str | None = None,
                     cooldown_key: str | None = None, email_html: str | None = None) -> Notification | None:
    settings = get_settings()
    dedup_kind = cooldown_key or kind
    if event_id is not None:
        row = _insert_event_notification(db, user.id, title, message, kind, severity, event_id)
        if row is None:
            return None
    elif _existing_notification(db, user.id, None, dedup_kind,
                                settings.security_alert_email_cooldown_minutes if cooldown_key else None):
        return None
    else:
        row = Notification(id=uuid4(), user_id=user.id, title=title[:160], message=message,
                           notification_type=kind[:40], severity=severity[:16], related_event_id=None)
        db.add(row)
    if email_subject and email_body and user.email_verified:
        enqueue_security_email(email_tasks, user.email, email_subject, email_body, email_html)
    return row


def _insert_event_notification(db: Session, user_id: UUID, title: str, message: str,
                               kind: str, severity: str, event_id: UUID) -> Notification | None:
    stmt = pg_insert(Notification).values(
        id=uuid4(), user_id=user_id, title=title[:160], message=message,
        notification_type=kind[:40], severity=severity[:16], related_event_id=event_id,
    ).on_conflict_do_nothing(index_elements=[Notification.user_id, Notification.related_event_id]).returning(Notification.id)
    inserted_id = db.scalar(stmt)
    return db.get(Notification, inserted_id) if inserted_id is not None else None


def mirror_security_alert(db: Session, alert: SecurityAlert, *, email_tasks: BackgroundTasks | None = None,
                          notify_admins: bool = True, send_email: bool = False) -> None:
    """Stage recipient-specific inbox rows in the caller's transaction.

    Database errors intentionally propagate: callers must not commit a security alert
    while silently losing its required inbox mirror. When email policy permits,
    its outbox intent is staged in this same transaction; SMTP delivery is deferred.
    """
    user = db.get(User, alert.user_id)
    if user is None:
        return
    title = alert.type.replace("_", " ").title()
    row = add_notification(db, user, title, alert.message,
                           alert.type.upper(), alert.severity, event_id=alert.id)
    if notify_admins:
        admin_title = f"{alert.severity.upper()} - {title}"
        event_descriptions = {
            "brute_force": "Repeated authentication failures were detected for this account.",
            "high_risk_login": "The risk policy required additional verification or blocked authentication.",
            "new_device": "A new device was observed for this account.",
            "impossible_travel": "The account activity matched the impossible-travel detection rule.",
            "passkey_added": "A passkey was registered on this account.",
            "passkey_revoked": "A passkey was revoked on this account.",
            "recovery_used": "An account recovery method was used.",
            "account_locked": "A security lockdown or account protection action was applied.",
        }
        admin_message = (f"Account: {user.display_name} ({user.username}, {user.id})\n"
                         f"Occurred: {alert.created_at.isoformat()}\n"
                         f"Event: {alert.type}\nSeverity: {alert.severity}\n"
                         f"Details: {event_descriptions.get(alert.type, 'A security event was recorded for this account.')}\n"
                         f"Status: {'resolved' if alert.resolved_at else 'open'}")
        add_admin_event_notifications(db, admin_title, admin_message,
                                      f"ADMIN_{alert.type.upper()}", alert.severity, alert.id,
                                      exclude_user_id=user.id)
    settings = get_settings()
    if send_email and settings.security_alert_email_enabled and alert.severity in {"warning", "critical"}:
        enqueue_security_alert_emails(db, alert, user, settings.admin_alert_emails)


def create_brute_force_alert(db: Session, user: User, *, method: str, failed_count: int,
                             email_tasks: BackgroundTasks | None = None) -> SecurityAlert | None:
    """Create one alert per cooldown window and mirror it to the account and admins."""
    settings = get_settings()
    now = datetime.now(timezone.utc)
    existing = db.scalar(select(SecurityAlert.id).where(
        SecurityAlert.user_id == user.id,
        SecurityAlert.type == "brute_force",
        SecurityAlert.created_at >= now - timedelta(minutes=settings.security_alert_email_cooldown_minutes),
    ).limit(1))
    if existing:
        return None
    alert = SecurityAlert(id=uuid4(), user_id=user.id, type="brute_force", severity="critical",
                          message=f"Repeated failed {method} sign-in attempts detected ({failed_count} in the recent security window).")
    db.add(alert)
    db.flush()
    mirror_security_alert(db, alert, email_tasks=email_tasks, send_email=True)
    return alert


def persist_security_alert(db: Session, alert: SecurityAlert, *, notify_admins: bool = True,
                           email_tasks: BackgroundTasks | None = None, send_email: bool = False) -> None:
    """Stage alert and recipient inbox rows in the caller's transaction."""
    db.add(alert)
    db.flush()
    mirror_security_alert(db, alert, email_tasks=email_tasks, notify_admins=notify_admins,
                          send_email=send_email)


def notify_successful_login(db: Session, user: User, attempt) -> None:
    """Write a user inbox item and fan the successful sign-in event out to admins.

    The login attempt ID is the idempotency key, so retried session creation does
    not create duplicate notifications for the same authentication event.
    """
    if attempt is None or user is None:
        return
    method = (attempt.method or "account").replace("_", " ").title()
    user_message = f"A new sign-in to your account succeeded using {method}. If this was not you, review your account security."
    add_notification(db, user, "Successful sign-in", user_message, "LOGIN_SUCCESS", "info",
                     event_id=attempt.id)

    admin_message = (
        f"Account: {user.display_name} ({user.username}, {user.id})\n"
        f"Method: {method}\n"
        f"IP address: {attempt.ip_address or 'unknown'}\n"
        f"Device/browser: {(attempt.user_agent or 'unknown')[:240]}\n"
        f"Login attempt: {attempt.id}"
    )
    add_admin_event_notifications(
        db, f"User signed in - {user.username}", admin_message,
        "ADMIN_LOGIN_SUCCESS", "info", attempt.id,
        exclude_user_id=None if user.role == "admin" else user.id,
    )


def add_admin_system_notifications(db: Session, title: str, message: str, kind: str, severity: str,
                                  event_id: UUID | None = None, *, exclude_user_id: UUID | None = None) -> None:
    admins = db.scalars(select(User).where(User.role == "admin", User.status == "active")).all()
    for admin in admins:
        if exclude_user_id is not None and admin.id == exclude_user_id:
            continue
        if event_id is not None:
            _insert_event_notification(db, admin.id, title, message, kind, severity, event_id)
        elif not _existing_notification(db, admin.id, None, kind):
            db.add(Notification(id=uuid4(), user_id=admin.id, title=title[:160], message=message,
                                notification_type=kind[:40], severity=severity[:16], related_event_id=None))


def add_admin_event_notifications(db: Session, title: str, message: str, kind: str, severity: str,
                                 event_id: UUID, *, exclude_user_id: UUID | None = None) -> None:
    """Idempotently fan an event out to every active admin, including retries."""
    admins = db.scalars(select(User).where(User.role == "admin", User.status == "active")).all()
    for admin in admins:
        if admin.id != exclude_user_id:
            _insert_event_notification(db, admin.id, title, message, kind, severity, event_id)
