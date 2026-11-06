from typing import Literal

from datetime import datetime
from decimal import Decimal
from uuid import UUID

from pydantic import BaseModel, Field, IPvAnyAddress, model_validator


class SimulationRequest(BaseModel):
    username: str = Field(min_length=1, max_length=50)
    scenario: Literal["LOW", "MEDIUM", "HIGH", "CUSTOM"]
    ip_address: IPvAnyAddress | None = None
    user_agent: str = Field(default="FIDO Guard Demo Browser", max_length=2000)
    device_id: UUID | None = None
    country_code: str | None = Field(default=None, min_length=2, max_length=2)
    city: str | None = Field(default=None, max_length=100)
    location: str | None = Field(default=None, max_length=200)
    latitude: Decimal | None = Field(default=None, ge=-90, le=90)
    longitude: Decimal | None = Field(default=None, ge=-180, le=180)
    previous_country: str | None = Field(default=None, min_length=2, max_length=2)
    previous_latitude: Decimal | None = Field(default=None, ge=-90, le=90)
    previous_longitude: Decimal | None = Field(default=None, ge=-180, le=180)
    login_time: datetime | None = None
    known_device: bool = False

    @model_validator(mode="after")
    def require_custom_address(self) -> "SimulationRequest":
        if self.scenario == "CUSTOM" and self.ip_address is None:
            raise ValueError("Custom scenario requires an IP address")
        return self


class SimulationResponse(BaseModel):
    login_attempt_id: str
    risk_score: float
    risk_level: Literal["LOW", "MEDIUM", "HIGH"]
    action: Literal["ALLOW", "STEP_UP", "BLOCK"]
    explanation: str
    engine: Literal["MOCK AI", "GEMINI AI"] = "MOCK AI"
