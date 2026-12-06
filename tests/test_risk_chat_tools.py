import os
import sys
from datetime import datetime, timezone
from pathlib import Path
from types import SimpleNamespace
from uuid import uuid4

import pytest

os.environ.setdefault("DATABASE_URL", "postgresql+psycopg://user:password@localhost:5432/fidofinal_db")
os.environ.setdefault("SESSION_SECRET", "local-validation-secret-not-for-use")
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.services.risk_chat_tools import RiskChatDatabaseTools


class FakeDB:
    def __init__(self) -> None:
        self.statements = []

    def execute(self, statement):
        self.statements.append(statement)
        attempt = SimpleNamespace(
            created_at=datetime(2026, 12, 1, tzinfo=timezone.utc),
            method="passkey",
            status="failed",
            is_simulated=False,
        )
        assessment = SimpleNamespace(
            v2_score_fraction=0.65,
            risk_level="high",
            decision="deny",
        )
        return SimpleNamespace(all=lambda: [(attempt, assessment)])


def test_login_history_tool_is_bounded_and_scoped_to_authenticated_user() -> None:
    db = FakeDB()
    user_id = uuid4()
    tools = RiskChatDatabaseTools(db, user_id, uuid4())

    result = tools.execute("get_my_login_history", {"days": 14, "limit": 5})

    statement = db.statements[0]
    compiled = statement.compile()
    assert user_id in compiled.params.values()
    assert "is_simulated IS false" in str(compiled)
    assert 5 in compiled.params.values()
    assert result["period_days"] == 14
    assert result["records"][0]["risk_score"] == 65.0
    assert result["records"][0]["decision"] == "deny"


@pytest.mark.parametrize(
    ("name", "arguments"),
    [
        ("arbitrary_sql", {}),
        ("get_my_login_history", {"days": 91}),
        ("get_my_devices", {"limit": 500}),
        ("get_my_login_summary", {"days": True}),
    ],
)
def test_database_tools_reject_unknown_or_unbounded_requests(name, arguments) -> None:
    db = FakeDB()
    tools = RiskChatDatabaseTools(db, uuid4(), uuid4())

    with pytest.raises(ValueError):
        tools.execute(name, arguments)

    assert db.statements == []
