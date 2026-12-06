from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models.entities import (
    Credential,
    Device,
    LoginAttempt,
    RiskAssessment,
    SecurityAlert,
    UserSession,
)

MAX_ACTIVITY_DAYS = 90
MAX_RECORDS = 50

GEMINI_RISK_CHAT_TOOLS = [
    {
        "functionDeclarations": [
            {
                "name": "get_my_login_history",
                "description": "Read the authenticated user's real login history and associated risk results.",
                "parameters": {
                    "type": "OBJECT",
                    "properties": {
                        "days": {"type": "INTEGER", "description": "Look-back period, 1 to 90 days."},
                        "limit": {"type": "INTEGER", "description": "Maximum number of records, 1 to 50."},
                    },
                },
            },
            {
                "name": "get_my_login_summary",
                "description": "Count the authenticated user's real login attempts by status for a recent period.",
                "parameters": {
                    "type": "OBJECT",
                    "properties": {
                        "days": {"type": "INTEGER", "description": "Look-back period, 1 to 90 days."},
                    },
                },
            },
            {
                "name": "get_my_devices",
                "description": "List the authenticated user's recognized devices and activity timestamps.",
                "parameters": {
                    "type": "OBJECT",
                    "properties": {
                        "limit": {"type": "INTEGER", "description": "Maximum number of records, 1 to 50."},
                    },
                },
            },
            {
                "name": "get_my_passkeys",
                "description": "List the authenticated user's passkey status and non-secret metadata.",
                "parameters": {"type": "OBJECT", "properties": {}},
            },
            {
                "name": "get_my_sessions",
                "description": "List the authenticated user's sessions and their status.",
                "parameters": {
                    "type": "OBJECT",
                    "properties": {
                        "limit": {"type": "INTEGER", "description": "Maximum number of records, 1 to 50."},
                    },
                },
            },
            {
                "name": "get_my_security_alerts",
                "description": "List the authenticated user's security alert types, severities, and timestamps.",
                "parameters": {
                    "type": "OBJECT",
                    "properties": {
                        "limit": {"type": "INTEGER", "description": "Maximum number of records, 1 to 50."},
                    },
                },
            },
        ]
    }
]


class RiskChatDatabaseTools:
    def __init__(self, db: Session, user_id: UUID, current_session_id: UUID) -> None:
        self.db = db
        self.user_id = user_id
        self.current_session_id = current_session_id

    def execute(self, name: str, arguments: dict[str, Any]) -> dict[str, object]:
        if not isinstance(arguments, dict):
            raise ValueError("Tool arguments must be an object")

        handlers = {
            "get_my_login_history": self._login_history,
            "get_my_login_summary": self._login_summary,
            "get_my_devices": self._devices,
            "get_my_passkeys": self._passkeys,
            "get_my_sessions": self._sessions,
            "get_my_security_alerts": self._alerts,
        }
        handler = handlers.get(name)
        if handler is None:
            raise ValueError("Unsupported database tool")
        return handler(arguments)

    @staticmethod
    def _integer(
        arguments: dict[str, Any],
        name: str,
        default: int,
        minimum: int,
        maximum: int,
    ) -> int:
        value = arguments.get(name, default)
        if isinstance(value, bool) or not isinstance(value, int) or not minimum <= value <= maximum:
            raise ValueError(f"{name} must be an integer between {minimum} and {maximum}")
        return value

    @staticmethod
    def _only_arguments(arguments: dict[str, Any], allowed: set[str]) -> None:
        if arguments.keys() - allowed:
            raise ValueError("Unsupported database tool argument")

    def _login_history(self, arguments: dict[str, Any]) -> dict[str, object]:
        self._only_arguments(arguments, {"days", "limit"})
        days = self._integer(arguments, "days", 30, 1, MAX_ACTIVITY_DAYS)
        limit = self._integer(arguments, "limit", 20, 1, MAX_RECORDS)
        since = datetime.now(timezone.utc) - timedelta(days=days)
        rows = self.db.execute(
            select(LoginAttempt, RiskAssessment)
            .outerjoin(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
            .where(
                LoginAttempt.user_id == self.user_id,
                LoginAttempt.is_simulated.is_(False),
                LoginAttempt.created_at >= since,
            )
            .order_by(LoginAttempt.created_at.desc())
            .limit(limit)
        ).all()
        return {
            "period_days": days,
            "records": [
                {
                    "at": attempt.created_at.isoformat(),
                    "method": attempt.method,
                    "status": attempt.status,
                    "risk_score": round(float(assessment.v2_score_fraction) * 100, 1) if assessment else None,
                    "risk_level": assessment.risk_level if assessment else None,
                    "decision": assessment.decision if assessment else None,
                }
                for attempt, assessment in rows
            ],
        }

    def _login_summary(self, arguments: dict[str, Any]) -> dict[str, object]:
        self._only_arguments(arguments, {"days"})
        days = self._integer(arguments, "days", 30, 1, MAX_ACTIVITY_DAYS)
        since = datetime.now(timezone.utc) - timedelta(days=days)
        rows = self.db.execute(
            select(LoginAttempt.status, func.count())
            .where(
                LoginAttempt.user_id == self.user_id,
                LoginAttempt.is_simulated.is_(False),
                LoginAttempt.created_at >= since,
            )
            .group_by(LoginAttempt.status)
        ).all()
        counts = {str(status): int(count) for status, count in rows}
        return {"period_days": days, "total": sum(counts.values()), "by_status": counts}

    def _devices(self, arguments: dict[str, Any]) -> dict[str, object]:
        self._only_arguments(arguments, {"limit"})
        limit = self._integer(arguments, "limit", 20, 1, MAX_RECORDS)
        devices = self.db.scalars(
            select(Device)
            .where(Device.user_id == self.user_id)
            .order_by(Device.last_seen_at.desc())
            .limit(limit)
        ).all()
        return {
            "records": [
                {
                    "device_type": device.device_type,
                    "login_count": device.login_count,
                    "first_seen_at": device.first_seen_at.isoformat(),
                    "last_seen_at": device.last_seen_at.isoformat(),
                }
                for device in devices
            ]
        }

    def _passkeys(self, arguments: dict[str, Any]) -> dict[str, object]:
        if arguments:
            raise ValueError("This tool does not accept arguments")
        credentials = self.db.scalars(
            select(Credential)
            .where(Credential.user_id == self.user_id)
            .order_by(Credential.created_at.desc())
            .limit(MAX_RECORDS)
        ).all()
        return {
            "records": [
                {
                    "status": credential.status,
                    "device_type": credential.credential_device_type,
                    "backup_eligible": credential.backup_eligible,
                    "backup_state": credential.backup_state,
                    "created_at": credential.created_at.isoformat(),
                    "last_used_at": credential.last_used_at.isoformat() if credential.last_used_at else None,
                }
                for credential in credentials
            ]
        }

    def _sessions(self, arguments: dict[str, Any]) -> dict[str, object]:
        self._only_arguments(arguments, {"limit"})
        limit = self._integer(arguments, "limit", 20, 1, MAX_RECORDS)
        now = datetime.now(timezone.utc)
        sessions = self.db.scalars(
            select(UserSession)
            .where(UserSession.user_id == self.user_id)
            .order_by(UserSession.created_at.desc())
            .limit(limit)
        ).all()
        return {
            "records": [
                {
                    "current": session.id == self.current_session_id,
                    "active": session.revoked_at is None and session.expires_at > now,
                    "risk_level": session.risk_level,
                    "step_up_completed": session.step_up_completed,
                    "created_at": session.created_at.isoformat(),
                    "last_active_at": session.last_active_at.isoformat(),
                    "expires_at": session.expires_at.isoformat(),
                    "revoked_at": session.revoked_at.isoformat() if session.revoked_at else None,
                }
                for session in sessions
            ]
        }

    def _alerts(self, arguments: dict[str, Any]) -> dict[str, object]:
        self._only_arguments(arguments, {"limit"})
        limit = self._integer(arguments, "limit", 20, 1, MAX_RECORDS)
        alerts = self.db.scalars(
            select(SecurityAlert)
            .where(SecurityAlert.user_id == self.user_id)
            .order_by(SecurityAlert.created_at.desc())
            .limit(limit)
        ).all()
        return {
            "records": [
                {
                    "type": alert.type,
                    "severity": alert.severity,
                    "read": alert.is_read,
                    "created_at": alert.created_at.isoformat(),
                    "resolved_at": alert.resolved_at.isoformat() if alert.resolved_at else None,
                }
                for alert in alerts
            ]
        }
