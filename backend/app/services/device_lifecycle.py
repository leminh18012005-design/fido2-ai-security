from datetime import datetime, timedelta, timezone
from typing import Any


def lifecycle_assessment(
    *,
    last_seen_at: datetime,
    trust_score: int,
    latest_score: int | None,
    previous_score: int | None,
    inactive_after_days: int = 30,
    suspicious_drop_points: int = 20,
    min_trust_score: int = 40,
    now: datetime | None = None,
) -> dict[str, Any]:
    now = now or datetime.now(timezone.utc)
    inactive = last_seen_at < now - timedelta(days=inactive_after_days)
    sudden_drop = (
        latest_score is not None
        and previous_score is not None
        and previous_score - latest_score >= suspicious_drop_points
    )
    low_trust = trust_score < min_trust_score
    if inactive:
        state, recommendation = "inactive", "Review this device; it has not signed in within the configured inactivity window."
    elif sudden_drop or low_trust:
        state, recommendation = "suspicious", "Review this device and its recent trust-score history."
    else:
        state, recommendation = "active", None
    return {
        "state": state,
        "inactive": inactive,
        "suspicious": not inactive and (sudden_drop or low_trust),
        "sudden_drop": sudden_drop,
        "recommendation": recommendation,
    }
