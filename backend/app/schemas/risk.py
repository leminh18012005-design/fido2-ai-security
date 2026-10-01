from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, IPvAnyAddress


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
    risk_score: float = Field(ge=0, le=1)
    risk_level: Literal["LOW", "MEDIUM", "HIGH"]
    action: Literal["ALLOW", "STEP_UP", "BLOCK"]
    explanation: str
    engine: Literal["MOCK AI"] = "MOCK AI"
