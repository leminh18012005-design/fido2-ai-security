import json
from io import BytesIO
from pathlib import Path
import sys
from urllib.error import URLError

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.services import gemini_anomaly
from app.services.gemini_anomaly import GeminiAnomalyError, GeminiRiskScorer


def response(payload):
    encoded = json.dumps({"candidates": [{"content": {"parts": [{"text": json.dumps(payload)}]}}]}).encode()
    return BytesIO(encoded)


def result(**changes):
    value = {
        "triggered_rules": [{"rule_id": "DEVICE_002", "evidence_id": "signal_known_device"}],
        "group_scores": {"DEVICE": 15, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 0, "ACCOUNT": 0},
        "total_score": 15,
        "suggested_action": "ALLOW",
        "explanation": "A new device was observed.",
        "confidence": 0.9,
    }
    return {**value, **changes}


def test_gemini_is_primary_scorer_and_returns_validated_rule_score(monkeypatch):
    seen = {}

    def fake_urlopen(request, timeout):
        seen["request"] = request
        seen["timeout"] = timeout
        return response(result())

    monkeypatch.setattr(gemini_anomaly, "urlopen", fake_urlopen)
    observed = GeminiRiskScorer("secret-key", "gemini-test")({
        "known_device": False,
        "raw_ip": "203.0.113.8",
        "password": "do-not-send",
    })

    assert observed["score"] == 15
    assert observed["group_scores"]["DEVICE"] == 15
    assert observed["triggered_rule_codes"] == ["DEVICE_002"]
    assert observed["supporting_evidence_ids"] == ["signal_known_device"]
    assert observed["suggested_action"] == "ALLOW"
    assert seen["timeout"] == 4
    body = json.loads(seen["request"].data)
    prompt = body["contents"][0]["parts"][0]["text"]
    assert "primary login-risk scorer" in prompt
    assert '"field":"known_device","observed_value":false' in prompt
    assert "203.0.113.8" not in prompt
    assert "do-not-send" not in prompt
    assert seen["request"].get_header("X-goog-api-key") == "secret-key"


def test_gemini_explanation_uses_requested_vietnamese_language(monkeypatch):
    seen = {}

    def fake_urlopen(request, timeout):
        seen["request"] = request
        return response(result())

    monkeypatch.setattr(gemini_anomaly, "urlopen", fake_urlopen)
    GeminiRiskScorer("secret-key", "gemini-test", response_language="vi-VN")({
        "known_device": False,
    })

    prompt = json.loads(seen["request"].data)["contents"][0]["parts"][0]["text"]
    assert "Write the explanation in Vietnamese only." in prompt


@pytest.mark.parametrize("payload", [
    result(triggered_rules=[{"rule_id": "DEVICE_002", "evidence_id": "signal_raw_ip"}]),
    result(triggered_rules=[{"rule_id": "DEVICE_002", "evidence_id": "signal_known_device"}] * 2),
    result(triggered_rules=[{"rule_id": "NETWORK_007", "evidence_id": "signal_known_device"}]),
    result(confidence=0.1),
    result(explanation=""),
    result(total_score=16),
    result(suggested_action="BLOCK"),
    result(group_scores={"DEVICE": 14, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 0, "ACCOUNT": 0}),
    result(score=25),
])
def test_gemini_rejects_unsupported_or_inconsistent_scores(monkeypatch, payload):
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))
    with pytest.raises(GeminiAnomalyError) as error:
        GeminiRiskScorer("key", "gemini-test")({"known_device": False})
    assert error.value.status == "INVALID"


def test_confirmed_blacklist_must_include_its_hard_block_rule(monkeypatch):
    payload = result()
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))
    with pytest.raises(GeminiAnomalyError, match="GEMINI_INVALID_RESPONSE"):
        GeminiRiskScorer("key", "gemini-test")({"known_device": False, "ip_blacklisted": True})


def test_gemini_must_score_three_failed_attempts_instead_of_returning_zero(monkeypatch):
    payload = result(
        triggered_rules=[],
        group_scores={"DEVICE": 0, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 0, "ACCOUNT": 0},
        total_score=0,
        explanation="No risk rules were triggered.",
    )
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))

    with pytest.raises(GeminiAnomalyError, match="GEMINI_INVALID_RESPONSE"):
        GeminiRiskScorer("key", "gemini-test")({"failed_attempts_window": 3})


def test_gemini_accepts_failed_attempt_rule_at_three_attempts(monkeypatch):
    payload = result(
        triggered_rules=[{"rule_id": "BEHAVIOR_003", "evidence_id": "signal_failed_attempts_window"}],
        group_scores={"DEVICE": 0, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 12, "ACCOUNT": 0},
        total_score=12,
        explanation="Three failed login attempts were recorded in the configured window.",
    )
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))

    scored = GeminiRiskScorer("key", "gemini-test")({"failed_attempts_window": 3})

    assert scored["score"] == 12
    assert scored["triggered_rule_codes"] == ["BEHAVIOR_003"]


def test_unusual_passkey_frequency_rule_requires_three_logins_in_ten_minutes(monkeypatch):
    payload = result(
        triggered_rules=[{"rule_id": "BEHAVIOR_002", "evidence_id": "signal_passkey_logins_10m"}],
        group_scores={"DEVICE": 0, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 6, "ACCOUNT": 0},
        total_score=6,
        explanation="Three successful Passkey logins occurred within ten minutes.",
    )
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))

    scored = GeminiRiskScorer("key", "gemini-test")({"passkey_logins_10m": 3})

    assert scored["score"] == 6
    assert scored["triggered_rule_codes"] == ["BEHAVIOR_002"]
    assert scored["supporting_evidence_ids"] == ["signal_passkey_logins_10m"]


def test_unusual_passkey_frequency_rule_rejects_fewer_than_three_logins(monkeypatch):
    payload = result(
        triggered_rules=[{"rule_id": "BEHAVIOR_002", "evidence_id": "signal_passkey_logins_10m"}],
        group_scores={"DEVICE": 0, "NETWORK": 0, "LOCATION": 0, "BEHAVIOR": 6, "ACCOUNT": 0},
        total_score=6,
        explanation="Three successful Passkey logins occurred within ten minutes.",
    )
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(payload))

    with pytest.raises(GeminiAnomalyError, match="GEMINI_INVALID_RESPONSE"):
        GeminiRiskScorer("key", "gemini-test")({"passkey_logins_10m": 2})


def test_minor_browser_version_change_does_not_support_new_device_rule(monkeypatch):
    monkeypatch.setattr(gemini_anomaly, "urlopen", lambda *_args, **_kwargs: response(result()))
    with pytest.raises(GeminiAnomalyError, match="GEMINI_INVALID_RESPONSE"):
        GeminiRiskScorer("key", "gemini-test")({
            "known_device": False,
            "fingerprint_change": "minor",
        })


def test_gemini_reports_missing_api_key_without_request():
    with pytest.raises(GeminiAnomalyError, match="GEMINI_API_KEY_MISSING"):
        GeminiRiskScorer("", "gemini-test")({"known_device": False})


def test_gemini_network_failure_does_not_fall_back_to_server_score(monkeypatch):
    calls = 0

    def fake_urlopen(*_args, **_kwargs):
        nonlocal calls
        calls += 1
        raise URLError("offline")

    monkeypatch.setattr(gemini_anomaly, "urlopen", fake_urlopen)
    with pytest.raises(GeminiAnomalyError) as error:
        GeminiRiskScorer("key", "gemini-test")({"known_device": False})
    assert error.value.error_code == "GEMINI_PROVIDER_ERROR"
    assert calls == 1
