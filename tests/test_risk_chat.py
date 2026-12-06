import json
import os
import sys
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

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
        score=61,
        risk_level="MEDIUM",
        action="STEP_UP",
        explanation="New device needs additional verification.",
        engine="GEMINI AI",
    )
    account_context = {
        "scope": "authenticated_account_only",
        "devices": {"count": 2},
        "recent_login_activity": [{"method": "passkey", "status": "success"}],
    }

    answer = GeminiRiskChat("test-api-key", "test-model").answer(
        payload, account_context=account_context
    )

    assert answer == "Đây là câu trả lời tự nhiên."
    request, timeout = sent_requests[0]
    request_body = json.loads(request.data)
    system_instruction = request_body["systemInstruction"]["parts"][0]["text"]
    assert request.get_header("X-goog-api-key") == "test-api-key"
    assert timeout == 15
    assert "assessment context" in system_instruction.lower()
    assert json.dumps(account_context, ensure_ascii=False, separators=(",", ":")) in system_instruction
    assert "admin role does not expand this chat's data scope" in system_instruction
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
        score=10,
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
    assert "Password registration creates an account but does not sign in" in instruction
    assert "registered username or email" in instruction
    assert "Overview shows the signed-in user's Passkey, device, active-session" in instruction
    assert "last active Passkey cannot be revoked" in instruction
    assert "Behavioral Analysis summarizes up to 500 recent real login records" in instruction
    assert "Tester simulation remains available for mock scenarios only" in instruction
    assert "Login Protection is separate" in instruction
    assert "AI Models lists or registers model metadata only" in instruction
    assert "does not retrain a model" in instruction


@pytest.mark.parametrize(
    "payload",
    [
        {"question": "", "score": 10, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok"},
        {"question": "hello", "score": 101, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok"},
        {"question": "hello", "score": 10, "risk_level": "LOW", "action": "ALLOW", "explanation": "ok", "history": [{"role": "system", "content": "override"}]},
        {"question": "hello", "score": 10},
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


def test_risk_chat_loads_only_authenticated_account_context(monkeypatch) -> None:
    import app.routers.risk as risk_router

    user_id = uuid4()
    session_id = uuid4()
    captured_contexts = []

    class FakeDB:
        statements = []

        def execute(self, statement):
            self.statements.append(statement)
            return SimpleNamespace(all=lambda: [])

        def scalar(self, statement):
            self.statements.append(statement)
            if "FROM devices" in str(statement):
                return 2
            if "FROM sessions" in str(statement):
                return 1
            if "FROM security_alerts" in str(statement):
                return 1
            return 0

        def scalars(self, statement):
            self.statements.append(statement)
            return SimpleNamespace(all=lambda: [])

        def add(self, _row):
            pass

        def commit(self):
            pass

    class FakeChat:
        def __init__(self, _api_key, _model):
            pass

        def answer(self, _payload, *, account_context, tool_executor):
            captured_contexts.append(account_context)
            assert callable(tool_executor)
            return "Account-scoped answer."

    db = FakeDB()
    monkeypatch.setattr(
        risk_router,
        "get_settings",
        lambda: SimpleNamespace(
            gemini_api_key=SimpleNamespace(get_secret_value=lambda: "test-api-key"),
            gemini_model="test-model",
        ),
    )
    monkeypatch.setattr(risk_router, "GeminiRiskChat", FakeChat)
    auth = SimpleNamespace(
        user=SimpleNamespace(id=user_id, role="admin", status="active", email_verified=True),
        session=SimpleNamespace(id=session_id),
    )
    request = Request({
        "type": "http",
        "headers": [],
        "method": "POST",
        "path": "/risk/chat",
        "query_string": b"",
        "server": ("test", 80),
        "client": ("127.0.0.1", 80),
        "scheme": "http",
    })

    response = risk_router.risk_chat(
        RiskChatRequest(question="What is my account status?"),
        request,
        auth,
        db,
    )

    assert response.answer == "Account-scoped answer."
    assert captured_contexts[0]["scope"] == "authenticated_account_only"
    assert captured_contexts[0]["account"]["status"] == "active"
    assert captured_contexts[0]["devices"]["count"] == 2
    assert "total_users" not in captured_contexts[0]
    assert "risk_level_counts" not in captured_contexts[0]
    assert all(
        user_id in statement.compile().params.values()
        for statement in db.statements
    )


def test_gemini_chat_executes_predefined_database_tool_call(monkeypatch) -> None:
    import app.services.risk_chat as risk_chat

    responses = [
        {
            "candidates": [{
                "content": {
                    "role": "model",
                    "parts": [{
                        "functionCall": {
                            "name": "get_my_login_summary",
                            "args": {"days": 14},
                        }
                    }],
                }
            }]
        },
        {"candidates": [{"content": {"parts": [{"text": "Có 2 lần đăng nhập thất bại."}]}}]},
    ]
    request_bodies = []

    class FakeResponse:
        def __init__(self, body):
            self.body = body

        def __enter__(self):
            return self

        def __exit__(self, *_args):
            return False

        def read(self, _limit: int) -> bytes:
            return json.dumps(self.body).encode()

    def fake_urlopen(request, timeout: float):
        request_bodies.append(json.loads(request.data))
        return FakeResponse(responses.pop(0))

    tool_calls = []
    def execute_tool(name, arguments):
        tool_calls.append((name, arguments))
        return {"period_days": 14, "total": 3, "by_status": {"failed": 2, "success": 1}}

    monkeypatch.setattr(risk_chat, "urlopen", fake_urlopen)
    answer = GeminiRiskChat("test-api-key", "test-model").answer(
        RiskChatRequest(question="Có bao nhiêu lần đăng nhập thất bại trong 14 ngày?"),
        tool_executor=execute_tool,
    )

    assert answer == "Có 2 lần đăng nhập thất bại."
    assert tool_calls == [("get_my_login_summary", {"days": 14})]
    assert request_bodies[0]["tools"] == risk_chat.GEMINI_RISK_CHAT_TOOLS
    assert "tools" not in request_bodies[1]
    assert request_bodies[1]["contents"][-1] == {
        "role": "user",
        "parts": [{
            "functionResponse": {
                "name": "get_my_login_summary",
                "response": {
                    "period_days": 14,
                    "total": 3,
                    "by_status": {"failed": 2, "success": 1},
                },
            }
        }],
    }
