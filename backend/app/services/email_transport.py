"""SMTP transport and template rendering; never imports or manages DB sessions."""

import html
import smtplib
import ssl
from dataclasses import dataclass
from email.message import EmailMessage

from app.config import Settings


@dataclass(frozen=True)
class OutboxMessage:
    id: str
    recipient_email: str
    recipient_type: str
    subject: str
    template_key: str
    payload: dict
    attempts: int
    max_attempts: int
    locked_by: str


def render_message(job: OutboxMessage, from_email: str, from_name: str) -> EmailMessage:
    """Render only known security templates and escape all interpolated HTML."""
    payload = job.payload
    if job.template_key not in {"security_alert_v1", "admin_security_alert_v1"}:
        raise ValueError("Unsupported outbox email template")
    greeting = f"Hello {payload.get('display_name', 'there')},\n\n" if job.template_key == "security_alert_v1" else "Security monitoring alert.\n\n"
    lines = [
        greeting.rstrip(),
        "FIDO2 AI Security detected a security event.",
        f"Event: {payload.get('event_type', 'security_event')}",
        f"Severity: {payload.get('severity', 'warning')}",
        f"Occurred: {payload.get('occurred_at', 'unknown')}",
    ]
    if payload.get("account_label"):
        lines.append(f"Account: {payload['account_label']}")
    lines.append(f"Details: {payload.get('summary', 'A security event was recorded.')}")
    lines.append("If this activity was not expected, review the account security center.")
    text_body = "\n".join(lines)
    html_rows = "".join(f"<li><b>{html.escape(label)}:</b> {html.escape(str(value))}</li>" for label, value in (
        ("Event", payload.get("event_type", "security_event")),
        ("Severity", payload.get("severity", "warning")),
        ("Occurred", payload.get("occurred_at", "unknown")),
        ("Account", payload.get("account_label", "")),
        ("Details", payload.get("summary", "A security event was recorded.")),
    ) if value)
    greeting_html = html.escape(str(payload.get("display_name", "there"))) if job.template_key == "security_alert_v1" else "Security administrator"
    html_body = ("<div style='font-family:Arial,sans-serif;max-width:620px;margin:auto;color:#172033'>"
                 "<header style='background:#10253f;color:white;padding:20px'><b>FIDO2 AI Security</b>"
                 "<h2>Security alert</h2></header><main style='padding:22px;border:1px solid #dce4ee'>"
                 f"<p>Hello {greeting_html},</p><p>A security event was detected.</p><ul>{html_rows}</ul>"
                 "<p>If this activity was not expected, review the account security center.</p></main></div>")
    message = EmailMessage()
    # Prevent header injection even if an outbox row was manually modified.
    message["Subject"] = " ".join(job.subject.splitlines())[:255]
    message["From"] = f"{from_name} <{from_email}>"
    message["To"] = job.recipient_email
    message.set_content(text_body)
    message.add_alternative(html_body, subtype="html")
    return message


class SMTPTransport:
    def __init__(self, settings: Settings):
        if not settings.smtp_is_configured:
            raise RuntimeError("SMTP is not configured for the enabled email worker")
        self.settings = settings

    def send(self, job: OutboxMessage) -> None:
        message = render_message(job, self.settings.smtp_from_email, self.settings.smtp_from_name)
        with smtplib.SMTP(self.settings.smtp_host, self.settings.smtp_port,
                          timeout=self.settings.email_smtp_timeout_seconds) as smtp:
            if self.settings.smtp_use_tls:
                smtp.starttls(context=ssl.create_default_context())
            if self.settings.smtp_username and self.settings.smtp_password:
                smtp.login(self.settings.smtp_username, self.settings.smtp_password.get_secret_value())
            smtp.send_message(message)

