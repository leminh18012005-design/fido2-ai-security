"""Build server-derived evidence for Risk Engine V4."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from ipaddress import IPv4Address, IPv6Address
import logging
import re
from typing import Any
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.config import get_settings
from app.models.entities import AuditLog, Device, LoginAttempt, RiskAssessment, RiskEngineV2Policy, RiskPolicy, User, UserSession
from app.risk_constants import RISK_SCORE_MAX
from app.services.gemini_anomaly import GeminiAnomalyError, GeminiRiskScorer
from app.services.risk_v2 import (
    CATEGORY_CAPS,
    build_gemini_risk_evaluation,
    effective_risk_config,
    evaluateHardRules,
)
from app.services.risk_evidence import HttpNetworkIntelProvider, MaxMindGeoIPProvider, assess_location_evidence, normalize_ip

logger = logging.getLogger(__name__)


def _has_successful_account_ip_history(
    db: Session,
    *,
    user_id: UUID,
    ip_address: str | IPv4Address | IPv6Address,
    attempt_id: UUID,
) -> bool:
    return db.scalar(
        select(LoginAttempt.id)
        .where(
            LoginAttempt.user_id == user_id,
            LoginAttempt.status == "success",
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.ip_address == ip_address,
            LoginAttempt.id != attempt_id,
        )
        .limit(1)
    ) is not None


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


def _build_unscored_block_evaluation(
    context: dict[str, Any],
    config: dict[str, Any],
    *,
    ai_status: str,
    ai_error: str | None = None,
    decision_reason: str | None = None,
) -> dict[str, Any]:
    hard_factors = evaluateHardRules(context, config)
    hard_block = bool(hard_factors)
    coverage = context.get("_coverage", {})
    categories = [
        {
            "category": category,
            "score": 0,
            "max_score": cap,
            "status": coverage.get(category, "UNKNOWN"),
            "factors": [factor for factor in hard_factors if factor["category"] == category],
        }
        for category, cap in CATEGORY_CAPS.items()
    ]
    signals = {
        key: context[key]
        for key in (
            "fido_verified", "challenge_expired", "challenge_replayed",
            "credential_exists", "credential_revoked", "account_active",
            "failed_attempts_window",
        )
        if context.get(key) is not None
    }
    explanation = "; ".join(factor["reason"] for factor in hard_factors) if hard_factors else "No risk score was calculated for this blocked request."
    decision_reason = "SECURITY_GATE" if hard_block else decision_reason or (
        "RATE_LIMITED" if ai_error == "LOGIN_RATE_LIMITED" else "AI_SCORING_UNAVAILABLE"
    )
    return {
        "score": 0,
        "score_available": False,
        "score_max": RISK_SCORE_MAX,
        "score_source": "NOT_SCORED",
        "level": "CRITICAL",
        "decision": "BLOCK",
        "recommended_action": "BLOCK",
        "effective_decision": "BLOCK",
        "actual_action": "BLOCK",
        "engine_mode": "OBSERVE",
        "decision_reason": decision_reason,
        "requires_step_up": False,
        "hard_block": hard_block,
        "hard_block_reasons": [factor["reason"] for factor in hard_factors],
        "categories": categories,
        "category_scores": {
            item["category"].lower(): {"score": 0, "max": item["max_score"], "status": item["status"]}
            for item in categories
        },
        "factors": hard_factors,
        "ai_status": ai_status,
        "ai_points": 0,
        "ai_suggested_points": 0,
        "ai_score": None,
        "ai_suggested_score": None,
        "ai_suggested_group_scores": {},
        "ai_suggested_rule_codes": [],
        "ai_suggested_action": None,
        "ai_score_source": "SECURITY_GATE" if hard_block else "NOT_SCORED",
        "ai_anomaly_detected": None,
        "ai_severity": None,
        "ai_supporting_evidence_ids": [],
        "ai_explanation": None,
        "ai_score_enabled": True,
        "ai_max_points": RISK_SCORE_MAX,
        "ai_confidence": None,
        "ai_reasoning": None,
        "ai_signals": [],
        "ai_recommendation": None,
        "ai_error": ai_error,
        "explanation": explanation,
        "config_version": config["version"],
        "evaluated_at": datetime.now(timezone.utc).isoformat(),
        "signals": signals,
        "evidence_coverage": coverage,
        "evidence_coverage_details": context.get("_coverage_details", {}),
        "telemetry": {"geoip": context.get("geoip_evidence"), "network": context.get("network_evidence")},
        "location_evidence": context.get("_location_evidence"),
        "high_confidence_independent_signal_count": 0,
    }


def evaluate_failed_passkey_risk(
    db: Session,
    *,
    user: User,
    attempt: LoginAttempt,
    now: datetime,
    security_signals: dict[str, Any],
    response_language: str = "en",
) -> tuple[dict[str, Any], RiskPolicy | None, dict[str, Any]]:
    """Score a rejected Passkey ceremony while preserving its Security Gate block."""
    policy = db.scalar(select(RiskEngineV2Policy).where(RiskEngineV2Policy.is_active.is_(True)).limit(1))
    risk_config = effective_risk_config(policy.config if policy else {})
    risk_policy = db.scalar(select(RiskPolicy).where(RiskPolicy.is_active.is_(True)).limit(1))
    failed_since = now - timedelta(seconds=int(risk_config["velocity_window_seconds"]))
    failed_count = db.scalar(
        select(func.count())
        .select_from(LoginAttempt)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.status.in_(("failed", "blocked")),
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.created_at >= failed_since,
        )
    ) or 0
    context: dict[str, Any] = {
        **security_signals,
        "failed_attempts_window": min(int(failed_count), 100),
        "_coverage": {"BEHAVIOR": "AVAILABLE"},
        "_evidence": {
            "failed_attempts_window": {
                "source": "login_attempts_database",
                "status": "AVAILABLE",
                "confidence": 1.0,
                "independence_key": "account_failures",
            },
        },
    }
    settings = get_settings()
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    try:
        ai_result = GeminiRiskScorer(
            api_key,
            settings.gemini_model,
            timeout_seconds=int(risk_config["ai_timeout_seconds"]),
            min_confidence=float(risk_config["ai_min_confidence"]),
            response_language=response_language,
        )(context)
        evaluation = build_gemini_risk_evaluation(context, ai_result, config=risk_config)
        evaluation["ai_model"] = settings.gemini_model
        evaluation["ai_prompt_version"] = GeminiRiskScorer.PROMPT_VERSION
    except GeminiAnomalyError as exc:
        logger.warning("Gemini failed-passkey scoring unavailable (%s)", exc.error_code)
        evaluation = _build_unscored_block_evaluation(
            context,
            risk_config,
            ai_status=exc.error_code,
            ai_error=exc.error_code,
            decision_reason="AI_SCORING_UNAVAILABLE",
        )
        evaluation["ai_score_source"] = "AI_FAILURE_BLOCK"
        evaluation["ai_model"] = settings.gemini_model
        evaluation["ai_prompt_version"] = GeminiRiskScorer.PROMPT_VERSION
    return evaluation, risk_policy, context


def evaluate_login_risk_v2(
    db: Session,
    *,
    user: User,
    device: Device,
    attempt: LoginAttempt,
    now: datetime,
    authentication_method: str,
    challenge_duration_seconds: int | None = None,
    response_language: str = "en",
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
        LoginAttempt.is_simulated.is_(False),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0
    recent_passkey_successes = db.scalar(select(func.count()).select_from(LoginAttempt).where(
        LoginAttempt.user_id == user.id,
        LoginAttempt.method == "passkey",
        LoginAttempt.status == "success",
        LoginAttempt.is_simulated.is_(False),
        LoginAttempt.created_at >= now - timedelta(minutes=10),
        LoginAttempt.id != attempt.id,
    )) or 0
    passkey_logins_10m = int(recent_passkey_successes) + int(authentication_method == "passkey")

    previous_ip = db.scalar(
        select(LoginAttempt.ip_address)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.device_id == device.id,
            LoginAttempt.status == "success",
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.id != attempt.id,
        )
        .order_by(LoginAttempt.created_at.desc())
        .limit(1)
    )
    has_account_history = db.scalar(
        select(LoginAttempt.id)
        .where(
            LoginAttempt.user_id == user.id,
            LoginAttempt.status == "success",
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.id != attempt.id,
        )
        .limit(1)
    ) is not None
    known_ip = (
        _has_successful_account_ip_history(
            db, user_id=user.id, ip_address=attempt.ip_address, attempt_id=attempt.id
        )
        if has_account_history
        else None
    )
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
        LoginAttempt.is_simulated.is_(False),
        LoginAttempt.created_at >= failed_since,
        LoginAttempt.id != attempt.id,
    )) or 0
    accounts_from_ip = db.scalar(
        select(func.count(func.distinct(LoginAttempt.user_id))).where(
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.user_id.is_not(None),
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.created_at >= failed_since,
        )
    ) or 0
    failed_accounts_from_ip = db.scalar(
        select(func.count(func.distinct(LoginAttempt.user_id))).where(
            LoginAttempt.ip_address == attempt.ip_address,
            LoginAttempt.user_id.is_not(None),
            LoginAttempt.status.in_(("failed", "blocked")),
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.created_at >= failed_since,
        )
    ) or 0
    multi_account_failed_ip = int(failed_accounts_from_ip) >= 3
    multi_account_ip = int(accounts_from_ip) >= 3 and not multi_account_failed_ip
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
            LoginAttempt.is_simulated.is_(False),
            LoginAttempt.created_at >= failed_since,
            LoginAttempt.id != attempt.id,
        )) or 0
        if account_ip_velocity >= velocity_limit:
            from uuid import uuid4

            attempt.status = "blocked"
            attempt.completed_at = now
            limited_result = _build_unscored_block_evaluation(
                {},
                risk_config,
                ai_status="SKIPPED_RATE_LIMITED",
                ai_error="LOGIN_RATE_LIMITED",
            )
            limited_result.update({
                "decision_reason": "RATE_LIMITED",
                "ai_score_source": "NOT_SCORED",
                "explanation": "Login rate limit exceeded; authentication blocked.",
            })
            db.add(RiskAssessment(
                id=uuid4(), login_attempt_id=attempt.id, policy_id=risk_policy.id,
                v2_score_fraction=0, risk_level="high", decision="deny",
                features={"risk_engine_v2": limited_result, "signals": {"account_active": False}},
                explanation={"summary": limited_result["explanation"], "engine": "GEMINI AI", "risk_engine_v2": limited_result},
            ))
            db.add(AuditLog(actor_id=user.id, action="passkey_login_rate_limited", entity_type="login_attempt", entity_id=str(attempt.id), ip_address=str(attempt.ip_address), details={"window_seconds": velocity_window, "failed_attempts": int(account_ip_velocity), "threshold": velocity_limit, "decision": "BLOCK"}))
            db.commit()
            context = {"limited": True, "window_seconds": velocity_window}
            raise LoginRateLimitExceeded(context)
    known_browser = previous_ip is not None
    context: dict[str, Any] = {
        # Credential/challenge authentication was already verified by the existing login route.
        "fido_verified": True if authentication_method == "passkey" else None,
        "account_active": user.status == "active",
        "known_device": known_browser if has_account_history and not minor_ua_change else (None if not has_account_history else False),
        "known_browser": known_browser if has_account_history else None,
        "fingerprint_change": "minor" if minor_ua_change else None,
        "failed_attempts_window": min(failed_count, 100),
        "login_frequency_unusual": passkey_logins_10m >= 3,
        "passkey_logins_10m": passkey_logins_10m,
        "login_hour_utc": current_hour_utc,
        "login_hour_unusual": login_hour_unusual,
        "behavior_baseline": {"sample_count": len(trusted_hours), "minimum_samples": 20, "window_days": 60, "status": behavior_coverage},
        "active_session_count": int(active_sessions or 0),
        "session_context_unusual": int(active_sessions) > 5 if active_sessions is not None else None,
        "known_ip": known_ip,
        "ip_failed_velocity_high": ip_failures >= int(risk_config["network_failed_threshold"]),
        "multi_account_same_ip": multi_account_ip,
        "multi_account_failed_same_ip": multi_account_failed_ip,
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
        "AI_ANOMALY": "PENDING_EXPLANATION",
    }
    evidence.update({
        "known_device": {"source": "authenticated_login_history", "status": coverage["DEVICE"], "confidence": 0.9 if has_account_history else None, "independence_key": "device_history"},
        "known_ip": {"source": "account_success_login_history", "status": coverage["NETWORK"], "confidence": 0.95 if known_ip is not None else None, "independence_key": "account_ip_history"},
        "failed_attempts_window": {"source": "login_attempts_database", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "account_failures"},
        "ip_failed_velocity_high": {"source": "login_attempts_database", "status": "AVAILABLE", "confidence": 0.95, "independence_key": "ip_failures"},
        "multi_account_same_ip": {"source": "distinct_accounts_same_ip_history", "status": "AVAILABLE", "confidence": 0.95, "independence_key": "ip_account_fanout"},
        "multi_account_failed_same_ip": {"source": "distinct_accounts_with_recent_failures_same_ip", "status": "AVAILABLE", "confidence": 0.95, "independence_key": "ip_account_failure_fanout"},
        "bot_detected": {"source": "user_agent_automation_markers", "status": "AVAILABLE", "confidence": 0.75, "independence_key": "automation_signal"},
        "unfamiliar_browser_os": {"source": "account_browser_os_history", "status": "AVAILABLE" if previous_agent else "INSUFFICIENT_DATA", "confidence": 0.85 if previous_agent else None, "independence_key": "browser_os_history"},
        "passkey_logins_10m": {"source": "successful_passkey_logins_10m_including_current", "status": "AVAILABLE", "confidence": 1.0, "independence_key": "account_passkey_login_burst"},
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
        "AI_ANOMALY": {"code": "GEMINI_PRIMARY_SCORER" if settings.gemini_api_key and settings.gemini_api_key.get_secret_value().strip() else "GEMINI_SCORER_UNAVAILABLE"},
    }
    context["_evidence"] = evidence
    context["geoip_evidence"] = geoip.to_dict()
    context["network_evidence"] = {"status": network_status, "source": network.source, "confidence": network.confidence, "asn": network.asn, "reputation": network.reputation, "reason": network.reason}
    api_key = settings.gemini_api_key.get_secret_value().strip() if settings.gemini_api_key else ""
    try:
        ai_result = GeminiRiskScorer(
            api_key,
            settings.gemini_model,
            timeout_seconds=int(risk_config["ai_timeout_seconds"]),
            min_confidence=float(risk_config["ai_min_confidence"]),
            response_language=response_language,
        )(context)
        evaluation = build_gemini_risk_evaluation(context, ai_result, config=risk_config)
        evaluation["ai_model"] = settings.gemini_model
        evaluation["ai_prompt_version"] = GeminiRiskScorer.PROMPT_VERSION
    except GeminiAnomalyError as exc:
        logger.warning("Gemini risk scoring unavailable (%s)", exc.error_code)
        evaluation = _build_unscored_block_evaluation(
            context,
            risk_config,
            ai_status=exc.error_code,
            ai_error=exc.error_code,
            decision_reason="AI_SCORING_UNAVAILABLE",
        )
        evaluation["ai_score_source"] = "AI_FAILURE_BLOCK"
        evaluation["ai_score_enabled"] = True
        evaluation["ai_max_points"] = RISK_SCORE_MAX
        evaluation["ai_model"] = settings.gemini_model
        evaluation["ai_prompt_version"] = GeminiRiskScorer.PROMPT_VERSION
        ai_result = None
    return evaluation, policy, {"risk_policy": risk_policy, "signals": context, "ai_result": ai_result}


class LoginRateLimitExceeded(RuntimeError):
    """Raised after the blocked attempt and audit snapshot have been committed."""

    status_code = 429
