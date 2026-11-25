from dataclasses import dataclass
import json
import logging
import math
from typing import Protocol
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, urlopen

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class RiskResult:
    score: float
    level: str
    action: str
    explanation: str
    engine: str = "GEMINI AI"


class RiskEngineUnavailable(RuntimeError):
    """Raised when a configured risk provider cannot return a valid result."""

    def __init__(self, message: str, error_code: str = "RISK_EVALUATION_UNAVAILABLE") -> None:
        super().__init__(message)
        self.error_code = error_code


class RiskEngine(Protocol):
    def evaluate(self, context: dict[str, object]) -> RiskResult:
        """Assess a login context without creating a session."""


class RealRiskEngine:
    """Gemini-backed analysis of minimized login signals."""

    def __init__(self, api_key: str, model: str, timeout_seconds: float = 8) -> None:
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds

    def evaluate(self, context: dict[str, object]) -> RiskResult:
        signals = {
            key: context[key]
            for key in (
                "known_device",
                "failed_attempts_10m",
                "login_hour_utc",
                "challenge_duration_seconds",
            )
            if key in context
        }
        request_body = {
            "contents": [
                {
                    "parts": [
                        {
                            "text": (
                                "Analyze these minimized authentication risk signals. "
                                "Return only JSON with risk_score from 0 to 1 and a short "
                                "warning explaining the observed signals. Treat long challenge "
                                "duration as weak evidence only. Do not request identity data. "
                                f"Signals: {json.dumps(signals, separators=(',', ':'))}"
                            )
                        }
                    ]
                }
            ],
            "generationConfig": {
                "temperature": 0,
                "responseMimeType": "application/json",
                "responseSchema": {
                    "type": "OBJECT",
                    "properties": {
                        "risk_score": {"type": "NUMBER"},
                        "warning": {"type": "STRING"},
                    },
                    "required": ["risk_score", "warning"],
                },
            },
        }
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"{quote(self.model, safe='')}:generateContent"
        )
        request = Request(
            url,
            data=json.dumps(request_body).encode("utf-8"),
            headers={"Content-Type": "application/json", "x-goog-api-key": self.api_key},
            method="POST",
        )
        try:
            with urlopen(request, timeout=self.timeout_seconds) as response:
                provider_response = json.loads(response.read(65536))
            text = provider_response["candidates"][0]["content"]["parts"][0]["text"]
            result = json.loads(text)
            score = result["risk_score"]
            warning = result["warning"]
            if (
                isinstance(score, bool)
                or not isinstance(score, (int, float))
                or not math.isfinite(score)
                or not 0 <= score <= 1
                or not isinstance(warning, str)
                or not warning.strip()
            ):
                raise ValueError("Invalid Gemini risk response")
        except (HTTPError, URLError, TimeoutError, OSError, ValueError, KeyError, IndexError, TypeError) as exc:
            logger.warning("Gemini risk request failed (%s): %s", type(exc).__name__, exc)
            if isinstance(exc, TimeoutError):
                error_code = "GEMINI_TIMEOUT"
            elif isinstance(exc, HTTPError) and exc.code == 503:
                error_code = "GEMINI_SERVICE_UNAVAILABLE"
            elif isinstance(exc, HTTPError) and exc.code == 429:
                error_code = "GEMINI_RATE_LIMITED"
            elif isinstance(exc, URLError):
                error_code = "GEMINI_CONNECTION_ERROR"
            elif isinstance(exc, HTTPError):
                error_code = "GEMINI_PROVIDER_ERROR"
            else:
                error_code = "GEMINI_INVALID_RESPONSE"
            raise RiskEngineUnavailable(
                "Gemini risk analysis is unavailable.",
                error_code=error_code,
            ) from exc

        allow_threshold = _threshold(context.get("allow_threshold"), 0.3)
        deny_threshold = _threshold(context.get("deny_threshold"), 0.7)
        if allow_threshold >= deny_threshold:
            logger.error("Configured risk policy thresholds are invalid.")
            raise RiskEngineUnavailable("Configured risk policy thresholds are invalid.")
        if score < allow_threshold:
            level, action = "LOW", "ALLOW"
        elif score < deny_threshold:
            level, action = "MEDIUM", "STEP_UP"
        else:
            level, action = "HIGH", "BLOCK"
        return RiskResult(
            score=float(score),
            level=level,
            action=action,
            explanation=warning.strip()[:500],
            engine="GEMINI AI",
        )


def _threshold(value: object, default: float) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return default
    if not math.isfinite(value) or not 0 <= value <= 1:
        return default
    return float(value)


def get_risk_engine() -> RiskEngine:
    from app.config import get_settings

    settings = get_settings()
    if settings.gemini_api_key is None or not settings.gemini_api_key.get_secret_value().strip():
        # Missing optional AI configuration must not disable authentication.
        # The deterministic fallback uses the same minimized login signals and
        # existing risk thresholds; unknown devices and recent failures elevate risk.
        return LocalRiskEngine()
    return RealRiskEngine(settings.gemini_api_key.get_secret_value(), settings.gemini_model)


class LocalRiskEngine:
    """Conservative, deterministic risk evaluation when Gemini is unavailable."""

    def evaluate(self, context: dict[str, object]) -> RiskResult:
        score = 0.15
        known = context.get("known_device") is True
        if not known:
            score += 0.35
        failures = context.get("failed_attempts_10m", 0)
        if isinstance(failures, (int, float)) and not isinstance(failures, bool):
            score += min(max(failures, 0), 5) * 0.08
        score = min(score, 1.0)
        allow = _threshold(context.get("allow_threshold"), 0.3)
        deny = _threshold(context.get("deny_threshold"), 0.7)
        if allow >= deny:
            raise RiskEngineUnavailable("Configured risk policy thresholds are invalid.")
        if score < allow:
            level, action = "LOW", "ALLOW"
        elif score < deny:
            level, action = "MEDIUM", "STEP_UP"
        else:
            level, action = "HIGH", "BLOCK"
        return RiskResult(score, level, action, "Local risk fallback: assessed device familiarity and recent failed logins.", "LOCAL FALLBACK")
