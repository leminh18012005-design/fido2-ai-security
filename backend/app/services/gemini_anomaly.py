"""Primary Gemini risk scoring constrained by the fixed V4.1 rules."""

from __future__ import annotations

import json
import logging
import math
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, urlopen

from app.risk_constants import (
    RISK_CATEGORY_CAPS,
    RISK_RULE_POINTS,
    RISK_SCORE_CATEGORIES,
    RISK_SCORE_MAX,
    RISK_THRESHOLDS,
)

logger = logging.getLogger(__name__)

RULES: dict[str, tuple[str, int, tuple[tuple[str, str, Any], ...]]] = {
    "DEVICE_007": ("DEVICE", RISK_RULE_POINTS["DEVICE_BOT"], (("bot_detected", "true", True),)),
    "DEVICE_002": ("DEVICE", RISK_RULE_POINTS["DEVICE_NEW"], (("known_device", "false", False),)),
    "DEVICE_004": (
        "DEVICE",
        RISK_RULE_POINTS["DEVICE_UNFAMILIAR_BROWSER_OS"],
        (("fingerprint_change", "significant", "significant"), ("unfamiliar_browser_os", "true", True)),
    ),
    "NETWORK_007": ("NETWORK", RISK_RULE_POINTS["NETWORK_BLACKLIST"], (("ip_blacklisted", "true", True),)),
    "NETWORK_006": ("NETWORK", RISK_RULE_POINTS["NETWORK_FAILED_IP_VELOCITY"], (("ip_failed_velocity_high", "true", True),)),
    "NETWORK_005": ("NETWORK", RISK_RULE_POINTS["NETWORK_TOR"], (("tor_detected", "true", True),)),
    "NETWORK_003": ("NETWORK", RISK_RULE_POINTS["NETWORK_VPN_DATACENTER"], (("vpn_datacenter_detected", "true", True),)),
    "NETWORK_002": ("NETWORK", RISK_RULE_POINTS["NETWORK_NEW_IP"], (("known_ip", "false", False),)),
    "NETWORK_008": ("NETWORK", RISK_RULE_POINTS["NETWORK_MULTI_ACCOUNT_IP"], (("multi_account_same_ip", "true", True),)),
    "LOCATION_NEW": ("LOCATION", RISK_RULE_POINTS["LOCATION_NEW"], (("location_rule_id", "LOCATION_NEW", "LOCATION_NEW"),)),
    "BEHAVIOR_007": ("BEHAVIOR", RISK_RULE_POINTS["BEHAVIOR_MULTI_ACCOUNT_IP"], (("multi_account_failed_same_ip", "true", True),)),
    "BEHAVIOR_003": ("BEHAVIOR", RISK_RULE_POINTS["BEHAVIOR_FAILED_ATTEMPTS"], (("failed_attempts_window", "at_least_three", 3),)),
    "BEHAVIOR_002": ("BEHAVIOR", RISK_RULE_POINTS["BEHAVIOR_UNUSUAL_FREQUENCY"], (("passkey_logins_10m", "at_least_three", 3),)),
    "BEHAVIOR_006": ("BEHAVIOR", RISK_RULE_POINTS["BEHAVIOR_UNUSUAL_HOUR"], (("login_hour_unusual", "true", True),)),
    "ACCOUNT_001": ("ACCOUNT", RISK_RULE_POINTS["ACCOUNT_CREDENTIAL_LEAKED"], (("credential_leaked", "true", True),)),
    "ACCOUNT_002": ("ACCOUNT", RISK_RULE_POINTS["ACCOUNT_RECENTLY_RECOVERED"], (("recently_recovered_sensitive_action", "true", True),)),
}
SIGNAL_KEYS = frozenset(
    evidence_key
    for _category, _points, evidence_options in RULES.values()
    for evidence_key, _condition, _expected in evidence_options
) | {"behavior_baseline", "velocity_window_seconds", "network_failed_threshold"}


class GeminiAnomalyError(RuntimeError):
    def __init__(self, error_code: str, status: str = "UNAVAILABLE") -> None:
        super().__init__(error_code)
        self.error_code = error_code
        self.status = status


class GeminiRiskScorer:
    """Ask Gemini to score observed login evidence using the fixed rule catalog."""

    PROMPT_VERSION = "fidoguard-risk-v4.1-gemini-primary"

    def __init__(
        self,
        api_key: str,
        model: str,
        timeout_seconds: int = 4,
        min_confidence: float = 0.35,
        response_language: str = "en",
    ) -> None:
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.min_confidence = min_confidence
        language_tag = response_language.split(",", 1)[0].split("-", 1)[0].strip().lower()
        self.response_language = "Vietnamese" if language_tag == "vi" else "English"

    def __call__(self, signals: dict[str, Any]) -> dict[str, Any]:
        if not self.api_key.strip():
            raise GeminiAnomalyError("GEMINI_API_KEY_MISSING")

        observed = {key: value for key, value in signals.items() if key in SIGNAL_KEYS and value is not None}
        evidence = [
            {"evidence_id": f"signal_{key}", "field": key, "observed_value": value}
            for key, value in observed.items()
        ]
        rule_catalog = [
            {
                "rule_id": rule_id,
                "category": category,
                "points": points,
                "evidence_options": [
                    {"evidence_id": f"signal_{key}", "condition": condition}
                    for key, condition, _expected in evidence_options
                ],
            }
            for rule_id, (category, points, evidence_options) in RULES.items()
        ]
        body = {
            "contents": [{"parts": [{"text": (
                "You are the primary login-risk scorer. Evaluate only the supplied server-observed evidence "
                "using the supplied V4.1 rule catalog. Select every rule whose exact evidence condition "
                "is proven; missing or unknown telemetry is not safe and adds no points. Return one "
                "triggered_rules entry per selected rule, with its exact evidence_id. Each rule may be selected "
                "at most once. Compute each group as the selected rule points capped at its fixed group cap; "
                "total_score is the sum of the five group scores. Return ALLOW for 0-29, STEP_UP for 30-64, "
                "and BLOCK for 65-100. Do not invent signals, rules, points, or actions. "
                f"Write the explanation in {self.response_language} only. "
                + ("Use natural Vietnamese WITH full diacritics (tiếng Việt có đầy đủ dấu thanh và dấu mũ, ví dụ: 'Hệ thống ghi nhận...'). Never omit Vietnamese accents. " if self.response_language == "Vietnamese" else "")
                + "Do not mention location or GeoIP factors in the explanation. "
                "Include a short evidence-grounded explanation and confidence from 0 to 1. "
                f"Group caps: {json.dumps({key: RISK_CATEGORY_CAPS[key] for key in RISK_SCORE_CATEGORIES})}. "
                f"Rule catalog: {json.dumps(rule_catalog, separators=(',', ':'))}. "
                f"Observed evidence: {json.dumps(evidence, separators=(',', ':'))}"
            )}]}],
            "generationConfig": {
                "temperature": 0,
                "maxOutputTokens": 768,
                "responseMimeType": "application/json",
                "responseSchema": {
                    "type": "OBJECT",
                    "properties": {
                        "triggered_rules": {
                            "type": "ARRAY",
                            "items": {
                                "type": "OBJECT",
                                "properties": {
                                    "rule_id": {"type": "STRING", "enum": list(RULES)},
                                    "evidence_id": {"type": "STRING"},
                                },
                                "required": ["rule_id", "evidence_id"],
                            },
                        },
                        "group_scores": {
                            "type": "OBJECT",
                            "properties": {
                                name: {
                                    "type": "INTEGER",
                                    "minimum": 0,
                                    "maximum": RISK_CATEGORY_CAPS[name],
                                }
                                for name in RISK_SCORE_CATEGORIES
                            },
                            "required": list(RISK_SCORE_CATEGORIES),
                        },
                        "total_score": {
                            "type": "INTEGER",
                            "minimum": 0,
                            "maximum": RISK_SCORE_MAX,
                        },
                        "suggested_action": {"type": "STRING", "enum": ["ALLOW", "STEP_UP", "BLOCK"]},
                        "explanation": {"type": "STRING"},
                        "confidence": {"type": "NUMBER"},
                    },
                    "required": [
                        "triggered_rules",
                        "group_scores",
                        "total_score",
                        "suggested_action",
                        "explanation",
                        "confidence",
                    ],
                },
            },
        }
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{quote(self.model, safe='')}:generateContent"
        request = Request(
            url,
            data=json.dumps(body).encode(),
            headers={"Content-Type": "application/json", "x-goog-api-key": self.api_key},
            method="POST",
        )
        try:
            with urlopen(request, timeout=self.timeout_seconds) as response:
                provider = json.loads(response.read(65536))
            result = json.loads(provider["candidates"][0]["content"]["parts"][0]["text"])
            if not isinstance(result, dict):
                raise ValueError("Gemini risk response must be an object")

            triggered_rules = result["triggered_rules"]
            supplied_group_scores = result["group_scores"]
            total_score = result["total_score"]
            suggested_action = result["suggested_action"]
            explanation = result["explanation"]
            confidence = result["confidence"]
            if set(result) != {
                "triggered_rules",
                "group_scores",
                "total_score",
                "suggested_action",
                "explanation",
                "confidence",
            }:
                raise ValueError("Gemini risk response has unexpected fields")
            if (
                not isinstance(triggered_rules, list)
                or not isinstance(supplied_group_scores, dict)
                or isinstance(total_score, bool)
                or not isinstance(total_score, int)
                or suggested_action not in {"ALLOW", "STEP_UP", "BLOCK"}
                or isinstance(confidence, bool)
                or not isinstance(confidence, (int, float))
                or not math.isfinite(confidence)
                or not 0 <= confidence <= 1
                or not isinstance(explanation, str)
                or not explanation.strip()
                or len(explanation) > 500
            ):
                raise ValueError("Gemini risk response failed schema validation")

            expected_group_scores = {name: 0 for name in RISK_SCORE_CATEGORIES}
            rule_codes: list[str] = []
            evidence_ids: list[str] = []
            for item in triggered_rules:
                if not isinstance(item, dict) or set(item) != {"rule_id", "evidence_id"}:
                    raise ValueError("Gemini returned an invalid triggered rule")
                rule_id = item["rule_id"]
                evidence_id = item["evidence_id"]
                if (
                    not isinstance(rule_id, str)
                    or rule_id not in RULES
                    or not isinstance(evidence_id, str)
                    or evidence_id not in {f"signal_{key}" for key in observed}
                    or rule_id in rule_codes
                    or not _rule_is_supported(rule_id, observed, evidence_id)
                ):
                    raise ValueError("Gemini returned a rule unsupported by the observed evidence")
                category, points, _evidence_options = RULES[rule_id]
                expected_group_scores[category] += points
                rule_codes.append(rule_id)
                evidence_ids.append(evidence_id)

            required_rules = {
                rule_id
                for rule_id, (_category, _points, evidence_options) in RULES.items()
                if any(
                    _rule_is_supported(rule_id, observed, f"signal_{key}")
                    for key, _condition, _expected in evidence_options
                )
            }
            missing_rules = required_rules.difference(rule_codes)
            if missing_rules:
                raise ValueError(f"Gemini omitted evidence-supported rules: {sorted(missing_rules)}")

            for category in RISK_SCORE_CATEGORIES:
                expected_group_scores[category] = min(
                    expected_group_scores[category],
                    RISK_CATEGORY_CAPS[category],
                )
            expected_total = sum(expected_group_scores.values())
            expected_action = (
                "ALLOW"
                if expected_total <= RISK_THRESHOLDS["allow_max"]
                else "STEP_UP"
                if expected_total <= RISK_THRESHOLDS["step_up_max"]
                else "BLOCK"
            )
            if (
                set(supplied_group_scores) != set(RISK_SCORE_CATEGORIES)
                or any(
                    isinstance(supplied_group_scores.get(category), bool)
                    or not isinstance(supplied_group_scores.get(category), int)
                    or supplied_group_scores[category] != expected_group_scores[category]
                    for category in RISK_SCORE_CATEGORIES
                )
                or total_score != expected_total
                or suggested_action != expected_action
            ):
                raise ValueError("Gemini score does not follow the fixed rule points, caps, and bands")
            if confidence < self.min_confidence:
                raise ValueError("Gemini confidence is below the configured minimum")
        except (HTTPError, URLError, TimeoutError, OSError) as exc:
            logger.warning("Gemini risk scoring request failed (%s)", type(exc).__name__)
            if isinstance(exc, TimeoutError):
                code = "GEMINI_TIMEOUT"
            elif isinstance(exc, HTTPError) and exc.code == 429:
                code = "GEMINI_RATE_LIMITED"
            elif isinstance(exc, HTTPError) and exc.code == 503:
                code = "GEMINI_SERVICE_UNAVAILABLE"
            else:
                code = "GEMINI_PROVIDER_ERROR"
            raise GeminiAnomalyError(code) from exc
        except (ValueError, KeyError, IndexError, TypeError) as exc:
            logger.warning("Gemini risk score rejected (%s)", type(exc).__name__)
            raise GeminiAnomalyError("GEMINI_INVALID_RESPONSE", status="INVALID") from exc

        return {
            "score": total_score,
            "group_scores": dict(supplied_group_scores),
            "suggested_action": suggested_action,
            "triggered_rule_codes": rule_codes,
            "supporting_evidence_ids": evidence_ids,
            "explanation": explanation.strip(),
            "confidence": float(confidence),
        }


def _rule_is_supported(rule_id: str, signals: dict[str, Any], evidence_id: str) -> bool:
    if rule_id == "DEVICE_002" and signals.get("fingerprint_change") == "minor":
        return False
    if rule_id == "NETWORK_007" and signals.get("ip_blacklisted") is True:
        return evidence_id == "signal_ip_blacklisted"
    _category, _points, options = RULES[rule_id]
    for key, condition, expected in options:
        if evidence_id != f"signal_{key}":
            continue
        value = signals.get(key)
        if condition == "at_least_three":
            return isinstance(value, int) and not isinstance(value, bool) and value >= expected
        return value == expected
    return False
