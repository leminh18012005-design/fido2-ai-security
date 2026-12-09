"""Pure risk feature extraction from a server-derived login history snapshot.

This module deliberately performs no database queries, network lookups, risk inference, login decisions, or persistence. The caller supplies current-login
facts and the relevant history rows queried on the server.
"""

from __future__ import annotations

import ipaddress
from collections import Counter
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any, Mapping, Sequence


FEATURE_VERSION = "v1"
IP_LOGIN_WINDOW = timedelta(days=30)
ACCOUNTS_PER_IP_WINDOW = timedelta(minutes=10)
FAILED_ATTEMPTS_WINDOW = timedelta(minutes=10)
LOGINS_LAST_HOUR_WINDOW = timedelta(hours=1)
HOUR_BASELINE_WINDOW = timedelta(days=60)
HOUR_BASELINE_MINIMUM_SAMPLES = 20


@dataclass(frozen=True)
class FeatureDefinition:
    name: str
    value_type: str
    source: str
    window: str
    counting: str
    missing: str


FEATURE_DEFINITIONS: tuple[FeatureDefinition, ...] = (
    FeatureDefinition("is_new_device", "bool | None", "Server-managed device.id and successful login_attempts.device_id", "All available account history", "Successful logins only", "None if history snapshot is incomplete or device ID is absent"),
    FeatureDefinition("device_age_days", "float | None", "Server-managed device; devices.first_seen_at", "Since first_seen_at", "Not a count", "None if first_seen_at is absent or invalid"),
    FeatureDefinition("is_new_ip", "bool | None", "login_attempts.ip_address for this account", "All available account history", "Successful logins only", "None if history snapshot is incomplete or current IP is absent"),
    FeatureDefinition("ip_login_count", "int | None", "login_attempts.ip_address for this account", "Previous 30 days", "Successful logins only; excludes current attempt", "None if history snapshot is incomplete or current IP is absent"),
    FeatureDefinition("accounts_per_ip", "int | None", "login_attempts.user_id and ip_address", "Previous 10 minutes", "Distinct other users with an attempt of any status; excludes current user", "None if history snapshot is incomplete or current IP is absent"),
    FeatureDefinition("hour_deviation", "float | None", "Successful Passkey login timestamps and accepted status for this account", "Previous 60 days; baseline requires 20 samples", "Successful, accepted, non-simulated Passkey logins only", "None until baseline has at least 20 samples"),
    FeatureDefinition("failed_attempts_10m", "int | None", "login_attempts.status and created_at for this account", "Previous 10 minutes", "Failed and blocked attempts; excludes current attempt", "None if history snapshot is incomplete"),
    FeatureDefinition("logins_last_hour", "int | None", "login_attempts.status and created_at for this account", "Previous 1 hour", "Successful logins; excludes current attempt", "None if history snapshot is incomplete"),
    FeatureDefinition("is_new_ua", "bool | None", "Normalized browser + OS from server-observed User-Agent history", "All available successful account history", "Successful logins only; versions ignored", "None if history is incomplete or no usable UA exists"),
    FeatureDefinition("is_bot_ua", "bool | None", "Automation markers in current server-observed User-Agent", "Current attempt", "Not a count; weak heuristic only", "None if User-Agent is absent"),
)

FEATURE_NAMES: tuple[str, ...] = tuple(definition.name for definition in FEATURE_DEFINITIONS)

_BOT_MARKERS = ("headless", "selenium", "puppeteer", "playwright", "webdriver")
_BROWSER_MARKERS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("edge", ("edg/",)),
    ("firefox", ("firefox/",)),
    ("chrome", ("chrome/", "chromium/", "crios/")),
    ("safari", ("safari/",)),
)
_OS_MARKERS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("windows", ("windows",)),
    ("macos", ("macintosh", "mac os")),
    ("android", ("android",)),
    ("ios", ("iphone", "ipad", "ipod")),
    ("linux", ("linux",)),
)


def normalize_user_agent(user_agent: str | None) -> tuple[str, str] | None:
    """Return coarse browser/OS classes, ignoring UA version strings."""
    if not isinstance(user_agent, str) or not user_agent.strip():
        return None
    agent = user_agent.casefold()
    browser = next((name for name, markers in _BROWSER_MARKERS if any(marker in agent for marker in markers)), None)
    os_name = next((name for name, markers in _OS_MARKERS if any(marker in agent for marker in markers)), None)
    if browser is None or os_name is None:
        return None
    return browser, os_name


def extract_risk_features(
    evidence: Mapping[str, Any],
    *,
    now: datetime,
) -> dict[str, bool | int | float | None]:
    """Build v1 features from a current-login and prior-history snapshot.

    Required evidence keys: ``user_id``, ``current_device_id``,
    ``device_first_seen_at``, ``current_ip``, ``current_user_agent``,
    ``history_complete``, and ``login_history``. History rows are mappings with
    ``user_id``, ``device_id``, ``ip_address``, ``user_agent``, ``status``,
    ``method``, ``is_simulated``, ``accepted``, and timezone-aware
    ``created_at``. The caller must omit the current attempt from history.

    If the relevant history snapshot is incomplete, history-dependent features
    are None rather than misleadingly low. ``accepted`` means the prior login
    was accepted after any required step-up.
    """
    if now.tzinfo is None:
        raise ValueError("now must be timezone-aware")

    now_utc = now.astimezone(timezone.utc)
    current_ip = _normalize_ip(evidence.get("current_ip"))
    current_ua = _optional_text(evidence.get("current_user_agent"))
    current_device_id = evidence.get("current_device_id")
    user_id = evidence.get("user_id")
    history = evidence.get("login_history")
    history_complete = evidence.get("history_complete") is True
    rows = [row for row in history if isinstance(row, Mapping)] if isinstance(history, Sequence) and not isinstance(history, (str, bytes)) else []

    result: dict[str, bool | int | float | None] = {name: None for name in FEATURE_NAMES}
    if history_complete and current_device_id is not None:
        successful = [row for row in rows if _is_real_success(row) and row.get("user_id") == user_id]
        result["is_new_device"] = not any(row.get("device_id") == current_device_id for row in successful)
    result["device_age_days"] = device_age_days(evidence.get("device_first_seen_at"), now=now_utc)

    if history_complete and current_ip is not None:
        account_successes = [row for row in rows if _is_real_success(row) and row.get("user_id") == user_id]
        result["is_new_ip"] = not any(_normalize_ip(row.get("ip_address")) == current_ip for row in account_successes)
        ip_since = now_utc - IP_LOGIN_WINDOW
        result["ip_login_count"] = sum(
            1 for row in account_successes
            if _normalize_ip(row.get("ip_address")) == current_ip and _in_window(row.get("created_at"), ip_since, now_utc)
        )
        accounts_since = now_utc - ACCOUNTS_PER_IP_WINDOW
        other_users = {
            row.get("user_id") for row in rows
            if row.get("user_id") is not None and row.get("user_id") != user_id
            and row.get("is_simulated") is not True
            and _normalize_ip(row.get("ip_address")) == current_ip
            and _in_window(row.get("created_at"), accounts_since, now_utc)
        }
        result["accounts_per_ip"] = len(other_users)

    if history_complete:
        failed_since = now_utc - FAILED_ATTEMPTS_WINDOW
        result["failed_attempts_10m"] = sum(
            1 for row in rows
            if row.get("user_id") == user_id and row.get("status") in {"failed", "blocked"}
            and row.get("is_simulated") is not True
            and _in_window(row.get("created_at"), failed_since, now_utc)
        )
        login_since = now_utc - LOGINS_LAST_HOUR_WINDOW
        result["logins_last_hour"] = sum(
            1 for row in rows
            if row.get("user_id") == user_id and row.get("status") == "success"
            and row.get("is_simulated") is not True
            and _in_window(row.get("created_at"), login_since, now_utc)
        )

        baseline_since = now_utc - HOUR_BASELINE_WINDOW
        baseline = [
            _as_utc(row.get("created_at")) for row in rows
            if row.get("user_id") == user_id and row.get("status") == "success"
            and row.get("method") == "passkey" and row.get("is_simulated") is False
            and row.get("accepted") is True and _in_window(row.get("created_at"), baseline_since, now_utc)
        ]
        if len(baseline) >= HOUR_BASELINE_MINIMUM_SAMPLES:
            hour_counts = Counter(item.hour for item in baseline if item is not None)
            usual_hours: set[int] = set()
            accumulated = 0
            for hour, count in sorted(hour_counts.items(), key=lambda pair: (-pair[1], pair[0])):
                usual_hours.add(hour)
                accumulated += count
                if accumulated / len(baseline) >= 0.9:
                    break
            current_hour = now_utc.hour
            result["hour_deviation"] = float(min(
                min(abs(current_hour - hour), 24 - abs(current_hour - hour)) for hour in usual_hours
            )) if usual_hours else None

        if current_ua is not None:
            current_normalized = normalize_user_agent(current_ua)
            prior_ua = [
                normalize_user_agent(row.get("user_agent")) for row in account_success_rows(rows, user_id)
            ]
            usable_prior = [item for item in prior_ua if item is not None]
            if current_normalized is not None and usable_prior:
                result["is_new_ua"] = current_normalized not in usable_prior

    result["is_bot_ua"] = _detect_bot_ua(current_ua)
    return result


def account_success_rows(rows: Sequence[Mapping[str, Any]], user_id: Any) -> list[Mapping[str, Any]]:
    """Return successful account rows for UA comparison."""
    return [row for row in rows if row.get("user_id") == user_id and _is_real_success(row)]


def _is_real_success(row: Mapping[str, Any]) -> bool:
    return row.get("status") == "success" and row.get("is_simulated") is not True


def device_age_days(first_seen_at: datetime | None, *, now: datetime) -> float | None:
    """Compute age from the server-managed devices.first_seen_at timestamp."""
    if first_seen_at is None or first_seen_at.tzinfo is None or now.tzinfo is None:
        return None
    age = (now.astimezone(timezone.utc) - first_seen_at.astimezone(timezone.utc)).total_seconds() / 86400
    return max(0.0, age)


def _normalize_ip(value: Any) -> str | None:
    if not isinstance(value, str):
        return None
    try:
        address = ipaddress.ip_address(value)
    except ValueError:
        return None
    if address.version == 6 and address.ipv4_mapped:
        address = address.ipv4_mapped
    return str(address)


def _as_utc(value: Any) -> datetime | None:
    if not isinstance(value, datetime) or value.tzinfo is None:
        return None
    return value.astimezone(timezone.utc)


def _in_window(value: Any, start: datetime, end: datetime) -> bool:
    timestamp = _as_utc(value)
    return timestamp is not None and start <= timestamp <= end


def _optional_text(value: Any) -> str | None:
    return value if isinstance(value, str) and value.strip() else None


def _detect_bot_ua(value: Any) -> bool | None:
    user_agent = _optional_text(value)
    if user_agent is None:
        return None
    return any(marker in user_agent.casefold() for marker in _BOT_MARKERS)
