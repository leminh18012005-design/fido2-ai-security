import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))

from app.services.risk_engine import MockRiskEngine


def test_low_risk_localhost_scenario() -> None:
    result = MockRiskEngine().evaluate({"ip_address": "127.0.0.1"})
    assert (result.score, result.level, result.action) == (0.12, "LOW", "ALLOW")


def test_medium_risk_scenario_requires_step_up() -> None:
    result = MockRiskEngine().evaluate({"ip_address": "192.168.1.20"})
    assert (result.score, result.level, result.action) == (0.61, "MEDIUM", "STEP_UP")


def test_custom_context_uses_high_risk_scenario() -> None:
    result = MockRiskEngine().evaluate({"ip_address": "203.0.113.8"})
    assert (result.score, result.level, result.action) == (0.94, "HIGH", "BLOCK")
