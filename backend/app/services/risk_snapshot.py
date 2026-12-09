"""Build the serving feature snapshot from server-owned database records."""

from __future__ import annotations

from datetime import datetime, timedelta
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.entities import Device, LoginAttempt, User, UserSession
from app.services.risk_features import HOUR_BASELINE_WINDOW


def build_login_snapshot(
    db: Session,
    *,
    user: User,
    device: Device,
    attempt: LoginAttempt,
    now: datetime,
) -> dict[str, Any]:
    """Query enough history for PR1 features, always excluding the current attempt."""
    current_id = attempt.id
    account_columns = (
        LoginAttempt.id, LoginAttempt.user_id, LoginAttempt.device_id,
        LoginAttempt.ip_address, LoginAttempt.user_agent, LoginAttempt.status,
        LoginAttempt.method, LoginAttempt.is_simulated, LoginAttempt.created_at,
    )

    # All successful account history is needed for all-time new-IP/device/UA checks.
    successes = db.execute(
        select(*account_columns).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.status == "success",
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.id != current_id,
        )
    ).all()
    # The bounded window supplies failures and recent successes for behavior features.
    recent = db.execute(
        select(*account_columns).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.created_at >= now - HOUR_BASELINE_WINDOW,
            LoginAttempt.id != current_id,
        )
    ).all()
    # Cross-account IP velocity is limited to the exact ten-minute feature window.
    shared_ip = db.execute(
        select(*account_columns).where(
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.created_at >= now - timedelta(minutes=10),
            LoginAttempt.user_id.is_not(None),
            LoginAttempt.user_id != user.id,
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.id != current_id,
        )
    ).all()
    accepted_ids = set(db.scalars(
        select(UserSession.login_attempt_id).where(
            UserSession.user_id == user.id,
            UserSession.login_attempt_id.is_not(None),
            UserSession.created_at >= now - HOUR_BASELINE_WINDOW,
        )
    ).all())

    deduplicated: dict[Any, Any] = {}
    for row in (*successes, *recent, *shared_ip):
        row_id = row[0]
        # Defend against query/test-double mistakes as well as the SQL predicate.
        if row_id == current_id:
            continue
        deduplicated[row_id] = row

    history = []
    for row in deduplicated.values():
        history.append({
            "user_id": row.user_id,
            "device_id": row.device_id,
            "ip_address": str(row.ip_address) if row.ip_address is not None else None,
            "user_agent": row.user_agent,
            "status": row.status,
            "method": row.method,
            "is_simulated": row.is_simulated,
            "accepted": row.id in accepted_ids,
            "created_at": row.created_at,
        })

    return {
        "user_id": user.id,
        "current_device_id": device.id,
        "device_first_seen_at": device.first_seen_at,
        "current_ip": str(attempt.ip_address) if attempt.ip_address is not None else None,
        "current_user_agent": attempt.user_agent,
        "history_complete": True,
        "login_history": history,
    }
