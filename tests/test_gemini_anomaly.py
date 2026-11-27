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
        "anomaly_detected": True, "severity": "MEDIUM", "confidence": 0.9,
        "supporting_evidence_ids": ["signal_known_device"], "explanation": "New device context is unusual.",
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
    assert observed.risk_points == 0
    assert observed.anomaly_detected is True
    assert observed.supporting_evidence_ids == ("signal_known_device",)
    assert seen["timeout"] == 4
    body = json.loads(seen["request"].data)
    prompt = body["contents"][0]["parts"][0]["text"]
    assert '"field":"known_device","observed_value":false' in prompt
    assert "password" not in prompt.lower()
    # urllib normalizes request header names to title case in get_header().
    assert seen["request"].get_header("X-goog-api-key") == "secret-key"


@pytest.mark.parametrize("payload", [
    result(severity="NONE", anomaly_detected=True),
    result(supporting_evidence_ids=["signal_raw_ip"]),
    result(supporting_evidence_ids=["signal_known_device", "signal_known_device"]),
    result(confidence=0.1),
    result(explanation=""),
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
    assert GeminiAnomalyAnalyst("key", "gemini-test")( {"known_device": True}, 5).risk_points == 0
    assert calls == 2
