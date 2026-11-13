import logging
import smtplib
import threading
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from uuid import UUID, uuid4

from fastapi import BackgroundTasks
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.entities import Notification, SecurityAlert, User
from sqlalchemy import select

logger = logging.getLogger(__name__)


def send_security_email(recipient: str, subject: str, body: str) -> None:
    settings = get_settings()
    if not settings.security_alert_email_enabled or not settings.smtp_host or not settings.smtp_from_email:
        return
    try:
        message = EmailMessage()
        message["Subject"] = subject
        message["From"] = f"{settings.smtp_from_name} <{settings.smtp_from_email}>"
        message["To"] = recipient
        message.set_content(body)
        with smtplib.SMTP(settings.smtp_host, settings.smtp_port, timeout=10) as smtp:
            if settings.smtp_use_tls:
                smtp.starttls()
            if settings.smtp_username and settings.smtp_password:
                smtp.login(settings.smtp_username, settings.smtp_password.get_secret_value())
            smtp.send_message(message)
    except Exception:
        logger.warning("Security alert email delivery failed")


def enqueue_security_email(tasks: BackgroundTasks | None, recipient: str, subject: str, body: str) -> None:
    if tasks is not None:
        tasks.add_task(send_security_email, recipient, subject, body)
    else:
        threading.Thread(target=send_security_email, args=(recipient, subject, body), daemon=True).start()


def add_notification(db: Session, user: User, title: str, message: str, kind: str, severity: str,
                     *, event_id: UUID | None = None, email_tasks: BackgroundTasks | None = None,
                     email_subject: str | None = None, email_body: str | None = None,
                     cooldown_key: str | None = None) -> Notification | None:
    settings = get_settings()
    if cooldown_key:
        existing = db.scalar(select(Notification.id).where(
            Notification.user_id == user.id,
            Notification.notification_type == cooldown_key,
            Notification.created_at >= datetime.now(timezone.utc) - timedelta(minutes=settings.security_alert_email_cooldown_minutes),
        ).limit(1))
        if existing:
            return None
    row = Notification(id=uuid4(), user_id=user.id, title=title, message=message,
                       notification_type=kind, severity=severity, related_event_id=event_id)
    db.add(row)
    if email_subject and email_body and user.email_verified:
        enqueue_security_email(email_tasks, user.email, email_subject, email_body)
    return row


def mirror_security_alert(db: Session, alert: SecurityAlert) -> None:
    existing = db.scalar(select(Notification.id).where(Notification.related_event_id == alert.id).limit(1))
    if existing:
        return
    db.add(Notification(id=uuid4(), user_id=alert.user_id, title=alert.type.replace("_", " ").title(),
                        message=alert.message, notification_type=alert.type.upper(), severity=alert.severity,
                        related_event_id=alert.id))


def add_admin_system_notifications(db: Session, title: str, message: str, kind: str, severity: str,
                                  event_id: UUID | None = None) -> None:
    admins = db.scalars(select(User).where(User.role == "admin", User.status == "active")).all()
    for admin in admins:
        db.add(Notification(id=uuid4(), user_id=admin.id, title=title, message=message,
                            notification_type=kind, severity=severity, related_event_id=event_id))
