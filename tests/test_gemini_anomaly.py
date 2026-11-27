import json
from io import BytesIO
from pathlib import Path
import sys
from urllib.error import URLError

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.services import gemini_anomaly
from app.services.gemini_anomaly import GeminiAnomalyAnalyst, GeminiAnomalyError


def response(payload):
    encoded = json.dumps({"candidates": [{"content": {"parts": [{"text": json.dumps(payload)}]}}]}).encode()
    return BytesIO(encoded)


def result(**changes):
    value = {
        "anomalyLevel": "MEDIUM", "riskPoints": 3, "confidence": 0.9,
        "signals": ["known_device"], "reasoning": "New device context is unusual.",
        "recommendation": "MONITOR",
    }
    return {**value, **changes}


def test_gemini_gets_only_normalized_signals_and_validates_response(monkeypatch):
    seen = {}

    def fake_urlopen(request, timeout):
        seen["request"] = request
        seen["timeout"] = timeout
        return response(result())

    monkeypatch.setattr(gemini_anomaly, "urlopen", fake_urlopen)
    observed = GeminiAnomalyAnalyst("secret-key", "gemini-test")( {"known_device": False}, 5)
    assert observed.risk_points == 3
    assert seen["timeout"] == 4
    body = json.loads(seen["request"].data)
    prompt = body["contents"][0]["parts"][0]["text"]
    assert '"known_device":false' in prompt
    assert "password" not in prompt.lower()
    # urllib normalizes request header names to title case in get_header().
    assert seen["request"].get_header("X-goog-api-key") == "secret-key"


@pytest.mark.parametrize("payload", [
    result(riskPoints=6, anomalyLevel="HIGH"),
    result(signals=["raw_ip"]),
    result(confidence=0.1),
    result(reasoning=""),
])
def test_gemini_invalid_output_is_rejected(monkeypatch, payload):
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))
    with pytest.raises(GeminiAnomalyError) as error:
        GeminiAnomalyAnalyst("key", "gemini-test")( {"known_device": False}, 5)
    assert error.value.status == "INVALID"


def test_gemini_retries_network_failure_once(monkeypatch):
    calls = 0

    def fake_urlopen(*_args, **_kwargs):
        nonlocal calls
        calls += 1
        if calls == 1:
            raise URLError("offline")
        return response(result())

    monkeypatch.setattr(gemini_anomaly, "urlopen", fake_urlopen)
    assert GeminiAnomalyAnalyst("key", "gemini-test")( {"known_device": True}, 5).risk_points == 3
    assert calls == 2
