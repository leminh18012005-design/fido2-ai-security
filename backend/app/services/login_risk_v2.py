"""Build server-derived evidence for Risk Engine V4."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import re
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.entities import AuditLog, Device, LoginAttempt, RiskAssessment, RiskEngineV2Policy, RiskPolicy, User, UserSession
from app.services.risk_v2 import effective_risk_config, evaluate_risk_v2
from app.services.risk_evidence import HttpNetworkIntelProvider, MaxMindGeoIPProvider, assess_location_evidence, normalize_ip


def _minor_user_agent_change(previous: str | None, current: str | None) -> bool:
    """Recognize version-only UA changes; this is browser evidence, not hardware identity."""
    if not previous or not current or previous == current:
        return False
    def family(agent: str) -> tuple[str, str]:
        value = agent.lower()
        browser = "edge" if "edg/" in value else "firefox" if "firefox/" in value else "chrome" if "chrome/" in value else "safari" if "safari/" in value else "unknown"
        os_family = "windows" if "windows" in value else "mac" if "macintosh" in value or "mac os" in value else "android" if "android" in value else "ios" if "iphone" in value or "ipad" in value else "linux" if "linux" in value else "unknown"
        return browser, os_family
    if family(previous) == ("unknown", "unknown") or family(previous) != family(current):
        return False
    versionless = lambda agent: re.sub(r"(?:(?<=/)|(?<= ))\d+(?:\.\d+)*(?:[a-z]\d*)?", "#", agent.lower())
    return versionless(previous) == versionless(current)


def evaluate_login_risk_v2(
    db: Session,
    *,
    user: User,
    device: Device,
    attempt: LoginAttempt,
    now: datetime,
    authentication_method: str,
    challenge_duration_seconds: int | None = None,
) -> tuple[dict[str, Any], RiskEngineV2Policy | None, dict[str, Any]]:
    """Evaluate a verified login while treating unavailable telemetry as unknown."""
    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    scoring_config = policy.config if policy else {}
    risk_config = effective_risk_config(scoring_config)
    risk_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))

    failed_since = now - timedelta(seconds=int(risk_config["velocity_window_seconds"]))
    failed_count = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == user.id,
        LoginAttempt.status.in_(("failed", "blocked")),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0
    recent_successes = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == user.id,
        LoginAttempt.status == "success",
        LoginAttempt.is_simulated.is_(False),
        LoginAttempt.created_at >= now - timedelta(minutes=10),
        LoginAttempt.id != attempt.id,
    )) or 0

    previous_ip = db.scalar(
        select(LoginAttempt.ip_address)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.device_id == device.id,
            LoginAttempt.status == "success",
            LoginAttempt.id != attempt.id,
        )
        .order_by(LoginAttempt.created_at.desc())
        .limit(1)
    )
    previous_account_ip = db.scalar(
        select(LoginAttempt.ip_address)
        .where(LoginAttempt.user_id == user.id, LoginAttempt.status == "success", LoginAttempt.id != attempt.id)
        .order_by(LoginAttempt.created_at.desc()).limit(1)
    )
    has_account_history = db.scalar(select(LoginAttempt.id).where(LoginAttempt.user_id == user.id, LoginAttempt.status == "success", LoginAttempt.id != attempt.id).limit(1)) is not None
    previous_agent = db.scalar(select(LoginAttempt.user_agent).where(
        LoginAttempt.user_id == user.id, LoginAttempt.status == "success", LoginAttempt.is_simulated.is_(False),
        LoginAttempt.user_agent.is_not(None), LoginAttempt.id != attempt.id,
    ).order_by(LoginAttempt.created_at.desc()).limit(1))
    current_agent = attempt.user_agent or ""
    minor_ua_change = _minor_user_agent_change(previous_agent, current_agent)
    # Build a conservative personal login-hour baseline only from accepted,
    # real Passkey assessments. Never use country/location fields here.
    behavior_since = now - timedelta(days=60)
    trusted_hours: list[int] = []
    behavior_coverage = "INSUFFICIENT_DATA"
    try:
        history_rows = db.execute(
            select(LoginAttempt.created_at, RiskAssessment.explanation)
            .join(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
            .where(
                LoginAttempt.user_id == user.id,
                LoginAttempt.status == "success",
                LoginAttempt.method == "passkey",
                LoginAttempt.is_simulated.is_(False),
                LoginAttempt.created_at >= behavior_since,
                LoginAttempt.id != attempt.id,
            )
            .order_by(LoginAttempt.created_at.desc()).limit(100)
        ).all()
        for created_at, explanation in history_rows:
            evaluation = ((explanation or {}).get("risk_engine_v2") or {})
            if evaluation.get("hard_block") or evaluation.get("effective_decision") in {"BLOCK", "STEP_UP"}:
                continue
            if evaluation.get("recommended_action") in {"BLOCK", "STEP_UP"} and not evaluation.get("step_up_completed"):
                continue
            if created_at is not None:
                trusted_hours.append(created_at.replace(tzinfo=timezone.utc).astimezone(timezone.utc).hour if created_at.tzinfo is None else created_at.astimezone(timezone.utc).hour)
        if len(trusted_hours) >= 20:
            hour_counts: dict[int, int] = {}
            for hour in trusted_hours:
                hour_counts[hour] = hour_counts.get(hour, 0) + 1
            ordered_hours = sorted(hour_counts, key=lambda hour: (-hour_counts[hour], hour))
            usual_hours: set[int] = set()
            accumulated = 0
            for hour in ordered_hours:
                usual_hours.add(hour)
                accumulated += hour_counts[hour]
                if accumulated / len(trusted_hours) >= 0.9:
                    break
            behavior_coverage = "AVAILABLE"
        else:
            usual_hours = set()
    except Exception:
        usual_hours = set()
        behavior_coverage = "ERROR"
    current_hour_utc = now.astimezone(timezone.utc).hour
    login_hour_unusual = current_hour_utc not in usual_hours if behavior_coverage == "AVAILABLE" else None
    try:
        active_sessions = db.scalar(select(func.count()).select_from(UserSession).where(
            UserSession.user_id == user.id,
            UserSession.revoked_at.is_(None),
            UserSession.expires_at > now,
        ))
        session_coverage = "AVAILABLE"
    except Exception:
        active_sessions = None
        session_coverage = "ERROR"
    current_ip = normalize_ip(str(attempt.ip_address))
    ip_failures = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.ip_address == attempt.ip_address,
        LoginAttempt.status.in_(("failed", "blocked")),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0
    accounts_from_ip = db.scalar(
        select(func.count(func.distinct(LoginAttempt.user_id))).where(
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.user_id.is_not(None),
            LoginAttempt.created_at >= failed_since,
            LoginAttempt.id != attempt.id,
        )
    ) or 0
    multi_account_ip = int(accounts_from_ip) + 1 >= 3
    recent_recovery = db.scalar(select(AuditLog.id).where(
        AuditLog.actor_id == user.id,
        AuditLog.action == "recovery_code_used",
        AuditLog.created_at >= now - timedelta(hours=24),
    ).limit(1)) is not None
    if risk_policy is not None and attempt.method == "passkey":
        velocity_window = int(risk_config["velocity_window_seconds"])
        velocity_limit = int(risk_policy.max_failed_attempts)
        account_ip_velocity = db.scalar(select(func.count()).select_from(LoginAttempt).where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.status.in_(("failed", "blocked")),
            LoginAttempt.created_at >= failed_since,
            LoginAttempt.id != attempt.id,
        )) or 0
        if account_ip_velocity >= velocity_limit:
            from uuid import uuid4

            attempt.status = "blocked"
            attempt.completed_at = now
            limited_result = evaluate_risk_v2({"account_active": False}, config=risk_config)
            db.add(RiskAssessment(
                id=uuid4(), login_attempt_id=attempt.id, policy_id=risk_policy.id,
                v2_score_fraction=1, risk_level="high", decision="deny",
                features={"risk_engine_v2": limited_result, "signals": {"account_active": False}},
                explanation={"summary": limited_result["explanation"], "engine": "HYBRID RULE + AI", "risk_engine_v2": limited_result},
            ))
            db.add(AuditLog(actor_id=user.id, action="passkey_login_rate_limited", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=str(attempt.ip_address), details={"window_seconds": velocity_window, "failed_attempts": int(account_ip_velocity), "threshold": velocity_limit, "decision": "BLOCK"}))
            db.commit()
            context = {"limited": True, "window_seconds": velocity_window}
            raise LoginRateLimitExceeded(context)
    known_browser = previous_ip is not None
    known_ip = None if previous_account_ip is None else normalize_ip(str(previous_account_ip)) == current_ip
    context: dict[str, Any] = {
        # Credential/challenge authentication was already verified by the existing login route.
        "fido_verified": True if authentication_method == "passkey" else None,
        "account_active": user.status == "active",
        "known_device": known_browser if has_account_history and not minor_ua_change else (None if not has_account_history else False),
        "known_browser": known_browser if has_account_history else None,
        "fingerprint_change": "minor" if minor_ua_change else None,
        "failed_attempts_window": min(failed_count, 100),
        "login_frequency_unusual": int(recent_successes) >= 3,
        "successful_logins_10m": int(recent_successes),
        "login_hour_utc": current_hour_utc,
        "login_hour_unusual": login_hour_unusual,
        "behavior_baseline": {"sample_count": len(trusted_hours), "minimum_samples": 20, "window_days": 60, "status": behavior_coverage},
        "active_session_count": int(active_sessions or 0),
        "session_context_unusual": int(active_sessions) > 5 if active_sessions is not None else None,
        "known_ip": known_ip,
        "ip_failed_velocity_high": ip_failures >= int(risk_config["network_failed_threshold"]),
        "multi_account_same_ip": multi_account_ip,
        "bot_detected": any(token in current_agent.lower() for token in ("headless", "selenium", "puppeteer", "playwright", "webdriver")),
        "unfamiliar_browser_os": bool(previous_agent and current_agent and previous_agent != current_agent and not minor_ua_change),
        "recently_recovered_sensitive_action": recent_recovery,
    }
    if challenge_duration_seconds is not None:
        context["challenge_duration_seconds"] = min(max(int(challenge_duration_seconds), 0), 3600)
    settings = get_settings()
    evidence: dict[str, Any] = {}
    coverage = {
        "AUTHENTICATION": "AVAILABLE" if authentication_method == "passkey" else "PARTIAL",
        "DEVICE": "AVAILABLE" if has_account_history else "INSUFFICIENT_DATA",
        "NETWORK": "PARTIAL",
        "LOCATION": "UNAVAILABLE",
        "BEHAVIOR": behavior_coverage,
        "SESSION": session_coverage,
        "AI_ANOMALY": "DISABLED" if not risk_config["ai_enabled"] else "UNAVAILABLE",
    }
    evidence.update({
        "known_device": {"source": "authenticated_login_history", "status": coverage["DEVICE"], "confidence": 0.9 if has_account_history else None, "independence_key": "device_history"},
        "known_ip": {"source": "account_success_login_history", "status": coverage["NETWORK"], "confidence": 0.95 if known_ip is not None else None, "independence_key": "account_ip_history"},
        "failed_attempts_window": {"source": "login_attempts_database", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "account_failures"},
        "ip_failed_velocity_high": {"source": "login_attempts_database", "status": "AVAILABLE", "confidence": 0.95, "independence_key": "ip_failures"},
        "multi_account_same_ip": {"source": "distinct_accounts_same_ip_history", "status": "AVAILABLE", "confidence": 0.95, "independence_key": "ip_account_fanout"},
        "bot_detected": {"source": "user_agent_automation_markers", "status": "AVAILABLE", "confidence": 0.75, "independence_key": "automation_signal"},
        "unfamiliar_browser_os": {"source": "account_browser_os_history", "status": "AVAILABLE" if previous_agent else "INSUFFICIENT_DATA", "confidence": 0.85 if previous_agent else None, "independence_key": "browser_os_history"},
        "login_frequency_unusual": {"source": "successful_login_attempts_10m", "status": "AVAILABLE", "confidence": 0.85, "independence_key": "account_login_burst"},
        "login_hour_unusual": {"source": "trusted_passkey_history_60d", "status": behavior_coverage, "confidence": 0.8 if behavior_coverage == "AVAILABLE" else None, "independence_key": "account_behavior"},
        "session_context_unusual": {"source": "active_user_sessions", "status": session_coverage, "confidence": 0.85 if session_coverage == "AVAILABLE" else None, "independence_key": "active_session_load"},
        "fido_verified": {"source": "webauthn_verifier", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "authentication"},
    })
    geoip_provider = MaxMindGeoIPProvider(settings.geoip_mmdb_path)
    try:
        geoip = geoip_provider.lookup(current_ip)
    except Exception:
        # GeoIP is optional telemetry and must never interrupt a verified login.
        from app.services.risk_evidence import LocationEvidence
        geoip = LocationEvidence("ERROR", provider="maxmind-mmdb", reason="GEOIP_PROVIDER_EXCEPTION", lookup_timestamp=now.isoformat())
    location_history = db.execute(
        select(LoginAttempt, RiskAssessment)
        .join(RiskAssessment, RiskAssessment.login_attempt_id == LoginAttempt.id)
        .where(LoginAttempt.user_id == user.id, LoginAttempt.status == "success", LoginAttempt.is_simulated.is_(False), LoginAttempt.id != attempt.id)
        .order_by(LoginAttempt.created_at.desc())
    ).yield_per(100)
    trusted_locations: dict[str, dict[str, Any]] = {}
    for prior_attempt, assessment in location_history:
        prior = ((assessment.features or {}).get("risk_engine_v2") or {}).get("location_evidence") or {}
        if prior.get("baseline_trusted") is True:
            for entry in prior.get("trusted_history") or []:
                location_id = entry.get("normalized_location_id")
                if isinstance(location_id, str):
                    trusted_locations[location_id] = {
                        "display_label": entry.get("display_label") or "—",
                        "first_seen_at": entry.get("first_seen_at"),
                        "last_seen_at": entry.get("last_seen_at"),
                    }
            # Every updated baseline snapshot contains the complete per-account history.
            # Stop at the newest trusted snapshot rather than dropping history at a limit.
            break
    location = assess_location_evidence(geoip, trusted_locations)
    context["location_rule_id"] = location["rule_id"]
    context["_location_evidence"] = location
    coverage["LOCATION"] = "AVAILABLE" if geoip.status == "AVAILABLE" and trusted_locations else (
        "INSUFFICIENT_DATA" if geoip.status == "AVAILABLE" else geoip.status
    )
    evidence["location_evidence"] = {
        "source": geoip.provider or geoip.source or "geoip",
        "status": geoip.status,
        "confidence": geoip.confidence,
        "independence_key": "geoip_location",
    }
    network_key = settings.network_intel_api_key.get_secret_value().strip() if settings.network_intel_api_key else None
    network = HttpNetworkIntelProvider(settings.network_intel_url, network_key, settings.network_intel_timeout_seconds).lookup(current_ip)
    network_confident = network.status == "AVAILABLE" and network.confidence is not None and network.confidence >= settings.network_intel_min_confidence
    if network.status == "AVAILABLE" and not network_confident:
        network_status = "LOW_CONFIDENCE"
    else:
        network_status = network.status
    coverage["NETWORK"] = "PARTIAL"
    context["vpn_detected"] = network.vpn_or_proxy if network_confident else None
    context["vpn_datacenter_detected"] = bool(network.vpn_or_proxy or network.datacenter) if network_confident else None
    context["tor_detected"] = network.tor_exit if network_confident else None
    context["ip_blacklisted"] = network.ip_blacklisted if network_confident else None
    context["ip_reputation_bad"] = network.reputation in {"bad", "malicious"} if network_confident else None
    context["ip_threat_confirmed"] = network.threat_confirmed if network_confident else None
    evidence["vpn_detected"] = {"source": network.source or "network_intel", "status": network_status, "confidence": network.confidence, "independence_key": "network_provider"}
    evidence["ip_reputation_bad"] = evidence["vpn_detected"]
    evidence["ip_threat_confirmed"] = evidence["vpn_detected"]
    evidence["vpn_datacenter_detected"] = evidence["vpn_detected"]
    evidence["tor_detected"] = evidence["vpn_detected"]
    evidence["ip_blacklisted"] = evidence["vpn_detected"]
    context["_coverage"] = coverage
    context["_coverage_details"] = {
        "AUTHENTICATION": {"code": "AUTH_GATE_AVAILABLE" if authentication_method == "passkey" else "PASSWORD_AUTH_AVAILABLE"},
        "DEVICE": {"code": "DEVICE_HISTORY_AVAILABLE" if has_account_history else "DEVICE_HISTORY_INSUFFICIENT"},
        "NETWORK": {"code": "NETWORK_PARTIAL", "provider_code": network.reason or ("NETWORK_INTEL_LOW_CONFIDENCE" if network_status == "LOW_CONFIDENCE" else "NETWORK_INTEL_AVAILABLE" if network.status == "AVAILABLE" else "NETWORK_INTEL_UNAVAILABLE")},
        "LOCATION": {"code": geoip.reason or ("LOCATION_BASELINE_INSUFFICIENT" if coverage["LOCATION"] == "INSUFFICIENT_DATA" else "LOCATION_BASELINE_AVAILABLE")},
        "BEHAVIOR": {"code": "BEHAVIOR_BASELINE_AVAILABLE" if behavior_coverage == "AVAILABLE" else "BEHAVIOR_BASELINE_INSUFFICIENT" if behavior_coverage == "INSUFFICIENT_DATA" else "BEHAVIOR_BASELINE_ERROR", "sample_count": len(trusted_hours), "minimum_samples": 20, "window_days": 60},
        "SESSION": {"code": "SESSION_ACTIVE_COUNT_AVAILABLE" if session_coverage == "AVAILABLE" else "SESSION_ACTIVE_COUNT_ERROR", "active_session_count": active_sessions, "threshold": 5},
        "AI_ANOMALY": {"code": "GEMINI_ADVISORY_ONLY" if risk_config["ai_enabled"] and settings.gemini_api_key and settings.gemini_api_key.get_secret_value().strip() else "GEMINI_UNAVAILABLE"},
    }
    context["_evidence"] = evidence
    context["geoip_evidence"] = geoip.to_dict()
    context["network_evidence"] = {"status": network_status, "source": network.source, "confidence": network.confidence, "asn": network.asn, "reputation": network.reputation, "reason": network.reason}
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    gemini_enabled = bool(risk_config["ai_enabled"] and api_key)
    coverage["AI_ANOMALY"] = "PARTIAL" if gemini_enabled else ("DISABLED" if not risk_config["ai_enabled"] else "UNAVAILABLE")
    if gemini_enabled:
        context["_ai_async"] = True

    # The synchronous scorer never calls the provider. Gemini is scheduled by
    # the route after the immutable score/decision snapshot has committed.
    evaluation = evaluate_risk_v2(context, config=risk_config)
    from app.services.gemini_anomaly import GeminiAnomalyAnalyst
    evaluation["ai_model"] = settings.gemini_model if gemini_enabled else None
    evaluation["ai_prompt_version"] = GeminiAnomalyAnalyst.PROMPT_VERSION if gemini_enabled else None
    gemini_signals = {
        "total_score": evaluation["score"],
        "group_scores": {
            category.upper(): int(score_data["score"])
            for category, score_data in evaluation["category_scores"].items()
            if category.upper() in {"DEVICE", "NETWORK", "LOCATION", "BEHAVIOR", "ACCOUNT"}
        },
        "triggered_rule_codes": sorted({
            str(factor["rule_id"])
            for factor in evaluation["factors"]
            if int(factor.get("points", 0)) > 0
        }),
    }
    gemini_task = {
        "enabled": gemini_enabled and not evaluation.get("hard_block"),
        "signals": gemini_signals,
        "model": settings.gemini_model,
        "timeout_seconds": int(risk_config["ai_timeout_seconds"]),
        "min_confidence": float(risk_config["ai_min_confidence"]),
    }
    return evaluation, policy, {"risk_policy": risk_policy, "signals": context, "gemini_task": gemini_task}


class LoginRateLimitExceeded(RuntimeError):
    """Raised after the blocked attempt and audit snapshot have been committed."""

    status_code = 429
