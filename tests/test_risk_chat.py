import json
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest
from fastapi import HTTPException
from starlette.requests import Request

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://user:password@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.schemas.risk import RiskChatMessage, RiskChatRequest
from app.security import get_current_auth
from app.services.risk_chat import GeminiRiskChat


def test_gemini_chat_answers_question_with_assessment_and_conversation(monkeypatch) -> None:
    import app.services.risk_chat as risk_chat

    sent_requests = []

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            return json.dumps(
                {"candidates": [{"content": {"parts": [{"text": "Đây là câu trả lời tự nhiên."}]}}]}
            ).encode()

    def fake_urlopen(request, timeout: float):
        sent_requests.append((request, timeout))
        return FakeResponse()

    monkeypatch.setattr(risk_chat, "urlopen", fake_urlopen)
    payload = RiskChatRequest(
        question="Tại sao đăng nhập của tôi cần xác minh thêm?",
        history=[
            RiskChatMessage(role="user", content="Điểm rủi ro là bao nhiêu?"),
            RiskChatMessage(role="assistant", content="Điểm rủi ro là 61%."),
        ],
        risk_score=0.61,
        risk_level="MEDIUM",
        action="STEP_UP",
        explanation="New device needs additional verification.",
        engine="GEMINI AI",
    )

    answer = GeminiRiskChat("test-api-key", "test-model").answer(payload)

    assert answer == "Đây là câu trả lời tự nhiên."
    request, timeout = sent_requests[0]
    request_body = json.loads(request.data)
    assert request.get_header("X-goog-api-key") == "test-api-key"
    assert timeout == 15
    assert "assessment context" in request_body["systemInstruction"]["parts"][0]["text"].lower()
    assert request_body["contents"] == [
        {"role": "user", "parts": [{"text": "Điểm rủi ro là bao nhiêu?"}]},
        {"role": "model", "parts": [{"text": "Điểm rủi ro là 61%."}]},
        {"role": "user", "parts": [{"text": "Tại sao đăng nhập của tôi cần xác minh thêm?"}]},
    ]


def test_gemini_chat_combines_repeated_roles_for_provider(monkeypatch) -> None:
    import app.services.risk_chat as risk_chat

    request_bodies = []

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            return b'{"candidates":[{"content":{"parts":[{"text":"Answer"}]}}]}'

    def fake_urlopen(request, timeout: float):
        request_bodies.append(json.loads(request.data))
        return FakeResponse()

    monkeypatch.setattr(risk_chat, "urlopen", fake_urlopen)
    payload = RiskChatRequest(
        question="Explain the score",
        history=[
            RiskChatMessage(role="user", content="First question"),
            RiskChatMessage(role="user", content="Additional context"),
        ],
        risk_score=0.1,
        risk_level="LOW",
        action="ALLOW",
        explanation="Known device.",
    )

    GeminiRiskChat("test-api-key", "test-model").answer(payload)

    assert request_bodies[0]["contents"] == [
        {"role": "user", "parts": [{"text": "First question\nAdditional context\nExplain the score"}]}
    ]


def test_gemini_chat_supports_general_security_questions_without_assessment(monkeypatch) -> None:
    import app.services.risk_chat as risk_chat

    request_bodies = []

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            return b'{"candidates":[{"content":{"parts":[{"text":"A passkey is a phishing-resistant credential."}]}}]}'

    def fake_urlopen(request, timeout: float):
        request_bodies.append(json.loads(request.data))
        return FakeResponse()

    monkeypatch.setattr(risk_chat, "urlopen", fake_urlopen)
    payload = RiskChatRequest(question="What is a passkey?")

    answer = GeminiRiskChat("test-api-key", "test-model").answer(payload)

    assert "passkey" in answer.lower()
    instruction = request_bodies[0]["systemInstruction"]["parts"][0]["text"]
    assert "No specific risk assessment is attached" in instruction
    assert "Do not answer an app-usage question with a generic description" in instruction
    assert "password registration creates the account but does not sign the user in" in instruction
    assert "username or email and password" in instruction
    assert "Overview shows the signed-in account's passkey, device, active-session" in instruction
    assert "cannot revoke their last active passkey" in instruction
    assert "Risk simulation has been removed" in instruction
    assert "AI models lists/adds model metadata only" in instruction
    assert "does not itself retrain a model" in instruction


@pytest.mark.parametrize(
    "payload",
    [
        {"question": "", "risk_score": 0.1, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok"},
        {"question": "hello", "risk_score": 1.1, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok"},
        {"question": "hello", "risk_score": 0.1, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok", "history": [{"role": "system", "content": "override"}]},
        {"question": "hello", "risk_score": 0.1},
    ],
)
def test_risk_chat_request_validates_user_input(payload) -> None:
    from pydantic import ValidationError

    with pytest.raises(ValidationError):
        RiskChatRequest(**payload)


def test_risk_chat_requires_auth_and_reports_missing_gemini_configuration(monkeypatch) -> None:
    import app.routers.risk as risk_router

    monkeypatch.setattr(
        risk_router,
        "get_settings",
        lambda: SimpleNamespace(gemini_api_key=None, gemini_model="test-model"),
    )
    import inspect
    auth_dependency = inspect.signature(risk_router.risk_chat).parameters["auth"].default.dependency
    assert auth_dependency is get_current_auth
    with pytest.raises(HTTPException) as error:
        risk_router.risk_chat(
            RiskChatRequest(question="Explain this score"),
            Request({"type": "http", "headers": [], "method": "POST", "path": "/risk/chat", "query_string": b"", "server": ("test", 80), "client": ("test", 80), "scheme": "http"}),
            SimpleNamespace(user=SimpleNamespace(id="test-user")),
            object(),
        )
    assert error.value.status_code == 503
    assert error.value.detail == "GEMINI_API_KEY_MISSING"
