import json
import sys
from pathlib import Path
from urllib.error import HTTPError

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.services.risk_engine import RealRiskEngine, RiskEngineUnavailable


@pytest.mark.parametrize(
    ("score", "expected_level", "expected_action"),
    [
        (0.2, "LOW", "ALLOW"),
        (0.5, "MEDIUM", "STEP_UP"),
        (0.8, "HIGH", "BLOCK"),
    ],
)
def test_gemini_result_uses_backend_thresholds(
    monkeypatch, score: float, expected_level: str, expected_action: str
) -> None:
    import app.services.risk_engine as risk_engine

    sent_requests = []

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            model_text = json.dumps({"risk_score": score, "warning": "Unusual login signals."})
            return json.dumps(
                {"candidates": [{"content": {"parts": [{"text": model_text}]}}]}
            ).encode()

    def fake_urlopen(request, timeout: float):
        sent_requests.append((request, timeout))
        return FakeResponse()

    monkeypatch.setattr(risk_engine, "urlopen", fake_urlopen)
    result = RealRiskEngine("test-api-key", "test-model").evaluate(
        {
            "known_device": False,
            "failed_attempts_10m": 3,
            "login_hour_utc": 3,
            "challenge_duration_seconds": 70,
            "ip_address": "192.0.2.1",
            "user_agent": "private browser data",
            "allow_threshold": 0.3,
            "deny_threshold": 0.7,
        }
    )

    assert (result.level, result.action, result.engine) == (
        expected_level,
        expected_action,
        "GEMINI AI",
    )
    request, timeout = sent_requests[0]
    sent_body = json.loads(request.data)
    sent_prompt = sent_body["contents"][0]["parts"][0]["text"]
    assert '"failed_attempts_10m":3' in sent_prompt
    assert "192.0.2.1" not in sent_prompt
    assert "private browser data" not in sent_prompt
    assert request.get_header("X-goog-api-key") == "test-api-key"
    assert timeout == 8


def test_gemini_invalid_score_fails_closed(monkeypatch) -> None:
    import app.services.risk_engine as risk_engine

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            model_text = json.dumps({"risk_score": 2, "warning": "Invalid score."})
            return json.dumps(
                {"candidates": [{"content": {"parts": [{"text": model_text}]}}]}
            ).encode()

    monkeypatch.setattr(risk_engine, "urlopen", lambda *_args, **_kwargs: FakeResponse())
    with pytest.raises(RiskEngineUnavailable):
        RealRiskEngine("test-api-key", "test-model").evaluate({})


@pytest.mark.parametrize(
    ("failure", "expected_code"),
    [
        (TimeoutError("read timed out"), "GEMINI_TIMEOUT"),
        (HTTPError("https://example.invalid", 503, "unavailable", {}, None), "GEMINI_SERVICE_UNAVAILABLE"),
        (HTTPError("https://example.invalid", 429, "rate limited", {}, None), "GEMINI_RATE_LIMITED"),
    ],
)
def test_gemini_failure_exposes_safe_reason_code(monkeypatch, failure, expected_code: str) -> None:
    import app.services.risk_engine as risk_engine

    def fail_request(*_args, **_kwargs):
        raise failure

    monkeypatch.setattr(risk_engine, "urlopen", fail_request)
    with pytest.raises(RiskEngineUnavailable) as error:
        RealRiskEngine("test-api-key", "test-model").evaluate({})

    assert error.value.error_code == expected_code
