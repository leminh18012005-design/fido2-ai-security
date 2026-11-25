from decimal import Decimal
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator


class UserStatusUpdate(BaseModel):
    status: Literal["pending", "active", "locked", "disabled"]


class RiskPolicyUpdate(BaseModel):
    max_failed_attempts: int | None = Field(default=None, ge=1, le=100)
    lockout_minutes: int | None = Field(default=None, ge=1, le=10080)
    step_up_methods: list[Literal["passkey", "email_otp", "recovery_code"]] | None = None
    otp_ttl_seconds: int | None = Field(default=None, ge=30, le=3600)
    session_ttl_minutes: int | None = Field(default=None, ge=1, le=10080)
    is_active: bool | None = None


class RiskEngineV2ConfigUpdate(BaseModel):
    config: dict[str, Any]

    @model_validator(mode="after")
    def validate_config(self) -> "RiskEngineV2ConfigUpdate":
        from app.services.risk_v2 import validate_risk_config

        validate_risk_config(self.config)
        return self


class LockdownRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    scope: Literal["device", "account"]
    device_id: UUID | None = None
    reason: str = Field(min_length=5, max_length=300)

    @model_validator(mode="after")
    def validate_scope(self) -> "LockdownRequest":
        if self.scope == "device" and self.device_id is None:
            raise ValueError("device_id is required for device lockdown")
        if self.scope == "account" and self.device_id is not None:
            raise ValueError("device_id must be omitted for account lockdown")
        return self


class RiskFeedbackCreate(BaseModel):
    risk_assessment_id: UUID
    label: Literal["legitimate", "fraud"]
    note: str | None = Field(default=None, max_length=2000)


class AIModelCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    version: str = Field(min_length=1, max_length=30)
    algorithm: str = Field(min_length=1, max_length=50)
    artifact_path: str = Field(min_length=1, max_length=2000)
    feature_schema: dict[str, Any]
    metrics: dict[str, Any] | None = None
    training_samples: int | None = Field(default=None, ge=0)
    status: Literal["training", "active", "archived"] = "training"
