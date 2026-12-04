"""Optional Gemini anomaly analysis. Structured advisory only; it adds zero points."""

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
    PROMPT_VERSION = "fidoguard-risk-v4.0"

    def __init__(self, api_key: str, model: str, timeout_seconds: int = 4, min_confidence: float = 0.35) -> None:
        self.api_key = api_key
        self.model = model
        self.timeout_seconds = timeout_seconds
        self.min_confidence = min_confidence
        self.prompt_version = self.PROMPT_VERSION

    def __call__(self, signals: dict[str, Any], max_points: int = 5) -> GeminiAnomalyResult:
        if not self.api_key.strip():
            raise GeminiAnomalyError("GEMINI_API_KEY_MISSING")
        evidence = [{"evidence_id": f"signal_{name}", "field": name, "observed_value": value} for name, value in signals.items()]
        allowed_ids = {item["evidence_id"] for item in evidence}
        body = {
            "contents": [{"parts": [{"text": (
                "Analyze only these observed login-security evidence records. Do not invent or infer missing facts. "
                "Return strict JSON with anomaly_detected, severity (NONE/LOW/MEDIUM/HIGH), explanation, "
                "supporting_evidence_ids, confidence, recommendation (NONE or MONITOR). Use only the supplied "
                "evidence IDs. Gemini is advisory: it contributes exactly zero risk points and cannot decide "
                "ALLOW, STEP_UP, or BLOCK. If evidence is insufficient, set anomaly_detected false, severity NONE, "
                f"and explain the limitation. Evidence: {json.dumps(evidence, separators=(',', ':'))}"
            )}]}],
            "generationConfig": {
                "temperature": 0,
                "maxOutputTokens": 512,
                "responseMimeType": "application/json",
                "responseSchema": {
                    "type": "OBJECT",
                    "properties": {
                        "anomaly_detected": {"type": "BOOLEAN"},
                        "severity": {"type": "STRING", "enum": ["NONE", "LOW", "MEDIUM", "HIGH"]},
                        "explanation": {"type": "STRING"},
                        "supporting_evidence_ids": {"type": "ARRAY", "items": {"type": "STRING"}},
                        "confidence": {"type": "NUMBER"},
                        "recommendation": {"type": "STRING", "enum": ["MONITOR", "NONE"]},
                    },
                    "required": ["anomaly_detected", "severity", "explanation", "supporting_evidence_ids", "confidence", "recommendation"],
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
            severity = result["severity"]
            anomaly_detected = result["anomaly_detected"]
            confidence = result["confidence"]
            evidence_ids = result["supporting_evidence_ids"]
            reasoning = result["explanation"]
            recommendation = result["recommendation"]
            if (
                severity not in {"NONE", "LOW", "MEDIUM", "HIGH"}
                or not isinstance(anomaly_detected, bool)
                or (severity == "NONE") == anomaly_detected
                or isinstance(confidence, bool) or not isinstance(confidence, (int, float)) or not math.isfinite(confidence) or not 0 <= confidence <= 1
                or not isinstance(evidence_ids, list) or len(evidence_ids) != len(set(evidence_ids)) or any(not isinstance(value, str) or value not in allowed_ids for value in evidence_ids)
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
        level = "NORMAL" if severity == "NONE" else severity
        names_by_id = {item["evidence_id"]: item["field"] for item in evidence}
        observed_names = tuple(names_by_id[value] for value in evidence_ids)
        return GeminiAnomalyResult(level, 0, float(confidence), observed_names, reasoning.strip(), recommendation, anomaly_detected, tuple(evidence_ids))
