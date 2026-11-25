"""Optional Gemini anomaly analysis. It returns bounded points, never a decision."""

from __future__ import annotations

import json
import logging
import math
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, urlopen

from app.services.risk_v2 import GeminiAnomalyResult

logger = logging.getLogger(__name__)


class GeminiAnomalyError(RuntimeError):
    def __init__(self, error_code: str, status: str = "UNAVAILABLE") -> None:
        super().__init__(error_code)
        self.error_code = error_code
        self.status = status


class GeminiAnomalyAnalyst:
    def __init__(self, api_key: str, model: str, timeout_seconds: int = 4, min_confidence: float = 0.35) -> None:
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.min_confidence = min_confidence

    def __call__(self, signals: dict[str, Any], max_points: int = 5) -> GeminiAnomalyResult:
        if not self.api_key.strip():
            raise GeminiAnomalyError("GEMINI_API_KEY_MISSING")
        allowed_names = set(signals)
        body = {
            "contents": [{"parts": [{"text": (
                "Analyze only the supplied normalized login-security signals for anomalies. "
                "Do not invent or infer missing signals, identity, location, or threat-intelligence facts. "
                "Return strict JSON matching the schema. riskPoints must follow the level: NORMAL=0, "
                "LOW=1, MEDIUM=2 or 3, HIGH=4 or 5, and never exceed the supplied maximum. "
                "Confidence describes confidence in this limited signal assessment. Gemini is advisory: "
                "do not decide allow, step-up, block, or change policy. signals must contain only input keys. "
                f"Maximum points: {max_points}. Input signals: {json.dumps(signals, separators=(',', ':'))}"
            )}]}],
            "generationConfig": {
                "temperature": 0,
                "maxOutputTokens": 512,
                "responseMimeType": "application/json",
                "responseSchema": {
                    "type": "OBJECT",
                    "properties": {
                        "anomalyLevel": {"type": "STRING", "enum": ["NORMAL", "LOW", "MEDIUM", "HIGH"]},
                        "riskPoints": {"type": "INTEGER"},
                        "confidence": {"type": "NUMBER"},
                        "signals": {"type": "ARRAY", "items": {"type": "STRING"}},
                        "reasoning": {"type": "STRING"},
                        "recommendation": {"type": "STRING", "enum": ["MONITOR", "NONE"]},
                    },
                    "required": ["anomalyLevel", "riskPoints", "confidence", "signals", "reasoning", "recommendation"],
                },
            },
        }
        url = f"https://generativelanguage.googleapis.com/v1beta/models/{quote(self.model, safe='')}:generateContent"
        request = Request(url, data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": self.api_key}, method="POST")
        try:
            provider = None
            for attempt_number in range(2):
                try:
                    with urlopen(request, timeout=self.timeout_seconds) as response:
                        provider = json.loads(response.read(65536))
                    break
                except (HTTPError, URLError, TimeoutError, OSError) as exc:
                    retryable = isinstance(exc, (URLError, TimeoutError, OSError)) or isinstance(exc, HTTPError) and exc.code == 503
                    if attempt_number == 0 and retryable:
                        request = Request(url, data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": self.api_key}, method="POST")
                        continue
                    raise
            if provider is None:
                raise URLError("Gemini provider returned no response")
            result = json.loads(provider["candidates"][0]["content"]["parts"][0]["text"])
            level = result["anomalyLevel"]
            points = result["riskPoints"]
            confidence = result["confidence"]
            observed = result["signals"]
            reasoning = result["reasoning"]
            recommendation = result["recommendation"]
            ranges = {"NORMAL": {0}, "LOW": {1}, "MEDIUM": {2, 3}, "HIGH": {4, 5}}
            if (
                level not in ranges
                or isinstance(points, bool) or not isinstance(points, int) or points not in ranges.get(level, set()) or points > max_points
                or isinstance(confidence, bool) or not isinstance(confidence, (int, float)) or not math.isfinite(confidence) or not 0 <= confidence <= 1
                or not isinstance(observed, list) or any(not isinstance(name, str) or name not in allowed_names for name in observed)
                or not isinstance(reasoning, str) or not reasoning.strip() or len(reasoning) > 500
                or recommendation not in {"MONITOR", "NONE"}
            ):
                raise ValueError("Gemini anomaly response failed schema validation")
            if confidence < self.min_confidence:
                raise ValueError("Gemini confidence was below the configured minimum")
        except (HTTPError, URLError, TimeoutError, OSError) as exc:
            logger.warning("Gemini anomaly request failed (%s)", type(exc).__name__)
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
            logger.warning("Gemini anomaly response rejected (%s)", type(exc).__name__)
            raise GeminiAnomalyError("GEMINI_INVALID_RESPONSE", status="INVALID") from exc
        return GeminiAnomalyResult(level, points, float(confidence), tuple(observed), reasoning.strip(), recommendation)
