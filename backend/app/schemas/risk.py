from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, IPvAnyAddress, model_validator
from app.risk_constants import RISK_SCORE_MAX


class RiskEvaluationRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    user_id: UUID
    login_attempt_id: UUID
    credential_id: str | None = None
    device_id: UUID | None = None
    ip_address: IPvAnyAddress
    user_agent: str = Field(min_length=1, max_length=2000)
    location: str | None = Field(default=None, max_length=200)
    login_time: datetime


class RiskEvaluationResponse(BaseModel):
    success: bool = True
    score: int = Field(ge=0, le=RISK_SCORE_MAX)
    risk_level: Literal["LOW", "MEDIUM", "HIGH", "CRITICAL"]
    action: Literal["ALLOW", "STEP_UP", "BLOCK"]
    explanation: str
    engine: str = "RISK ENGINE V4.1 + GEMINI AI SCORING"
    risk_v2: dict[str, object] | None = None


class RiskChatMessage(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=1000)


class RiskChatRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    question: str = Field(min_length=1, max_length=1000)
    history: list[RiskChatMessage] = Field(default_factory=list, max_length=12)
    score: int | None = Field(default=None, ge=0, le=RISK_SCORE_MAX)
    risk_level: Literal["LOW", "MEDIUM", "HIGH", "CRITICAL"] | None = None
    action: Literal["ALLOW", "STEP_UP", "BLOCK"] | None = None
    explanation: str | None = Field(default=None, min_length=1, max_length=500)
    engine: str | None = Field(default=None, max_length=100)

    @model_validator(mode="after")
    def validate_assessment_context(self) -> "RiskChatRequest":
        context_values = (self.score, self.risk_level, self.action, self.explanation)
        if any(value is not None for value in context_values) and any(value is None for value in context_values):
            raise ValueError("Risk assessment context must be complete or omitted")
        return self


class RiskChatResponse(BaseModel):
    answer: str = Field(min_length=1, max_length=2000)
    suggested_questions: list[str] = Field(default_factory=list, max_length=3)
