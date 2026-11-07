from decimal import Decimal
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator


class UserStatusUpdate(BaseModel):
    status: Literal["pending", "active", "locked", "disabled"]


class RiskPolicyUpdate(BaseModel):
    allow_threshold: Decimal | None = Field(default=None, ge=0, le=1)
    deny_threshold: Decimal | None = Field(default=None, ge=0, le=1)
    max_failed_attempts: int | None = Field(default=None, ge=1, le=100)
    lockout_minutes: int | None = Field(default=None, ge=1, le=10080)
    step_up_methods: list[Literal["passkey", "email_otp", "recovery_code"]] | None = None
    otp_ttl_seconds: int | None = Field(default=None, ge=30, le=3600)
    session_ttl_minutes: int | None = Field(default=None, ge=1, le=10080)
    blocked_countries: list[str] | None = None
    is_active: bool | None = None

    @model_validator(mode="after")
    def check_threshold_order(self) -> "RiskPolicyUpdate":
        if self.allow_threshold is not None and self.deny_threshold is not None and self.allow_threshold >= self.deny_threshold:
            raise ValueError("allow_threshold must be lower than deny_threshold")
        return self


class DeviceTrustPolicyUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    name: str | None = Field(default=None, min_length=3, max_length=100)
    min_device_trust_score: int | None = Field(default=None, ge=0, le=100)
    low_trust_action: Literal["step_up", "revoke_sessions"] | None = None
    high_login_risk_threshold: float | None = Field(default=None, ge=0, le=1)
    high_risk_action: Literal["block", "step_up", "revoke_sessions"] | None = None
    inactive_after_days: int | None = Field(default=None, ge=1, le=3650)
    suspicious_drop_points: int | None = Field(default=None, ge=1, le=100)
    is_active: bool | None = None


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
