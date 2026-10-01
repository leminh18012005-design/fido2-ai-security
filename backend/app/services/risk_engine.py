from dataclasses import dataclass
from typing import Protocol


@dataclass(frozen=True)
class RiskResult:
    score: float
    level: str
    action: str
    explanation: str


class RiskEngine(Protocol):
    def evaluate(self, context: dict[str, object]) -> RiskResult:
        """Assess a login context without creating a session."""


class MockRiskEngine:
    """Fixed demo scenarios; this is not a trained AI model."""

    def evaluate(self, context: dict[str, object]) -> RiskResult:
        ip_address = str(context.get("ip_address", ""))

        if ip_address == "127.0.0.1":
            return RiskResult(
                score=0.12,
                level="LOW",
                action="ALLOW",
                explanation="Localhost matches the predefined low risk demo scenario.",
            )
        if ip_address == "192.168.1.20":
            return RiskResult(
                score=0.61,
                level="MEDIUM",
                action="STEP_UP",
                explanation="This address matches the predefined additional verification demo scenario.",
            )
        return RiskResult(
            score=0.94,
            level="HIGH",
            action="BLOCK",
            explanation="Unrecognized custom context uses the predefined high risk demo scenario.",
        )


class RealRiskEngine:
    """Adapter placeholder for the team's future risk service."""

    def evaluate(self, context: dict[str, object]) -> RiskResult:
        raise RuntimeError("The real risk service has not been connected yet.")


def get_risk_engine(mock_enabled: bool) -> RiskEngine:
    if mock_enabled:
        return MockRiskEngine()
    return RealRiskEngine()
