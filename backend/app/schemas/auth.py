from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator
from app.risk_constants import RISK_SCORE_MAX


class CreateUserRequest(BaseModel):
    username: str = Field(min_length=3, max_length=50, pattern=r"^[A-Za-z0-9_.-]+$")
    email: str = Field(min_length=5, max_length=255)
    display_name: str = Field(min_length=1, max_length=100)


class CreateUserResponse(BaseModel):
    user_id: UUID
    username: str
    recovery_code: str
    message: str
    requires_password_setup: bool = False


class UserIdRequest(BaseModel):
    user_id: UUID


class RegistrationOptionsRequest(BaseModel):
    user_id: UUID | None = None
    username: str | None = Field(default=None, min_length=1, max_length=255)
    setup_token: str | None = None

    @model_validator(mode="after")
    def require_identity(self) -> "RegistrationOptionsRequest":
        if (self.user_id is None) == (self.username is None):
            raise ValueError("Provide exactly one of user_id or username")
        return self


class WebAuthnCredential(BaseModel):
    model_config = ConfigDict(extra="allow")

    id: str
    rawId: str
    type: Literal["public-key"]
    response: dict[str, Any]


class RegisterVerifyRequest(BaseModel):
    user_id: UUID | None = None
    username: str | None = Field(default=None, min_length=1, max_length=255)
    setup_token: str | None = None
    credential: WebAuthnCredential

    @model_validator(mode="after")
    def require_identity(self) -> "RegisterVerifyRequest":
        if (self.user_id is None) == (self.username is None):
            raise ValueError("Provide exactly one of user_id or username")
        return self


class LoginOptionsRequest(BaseModel):
    user_id: UUID | None = None
    username: str | None = Field(default=None, min_length=1, max_length=255)

    @model_validator(mode="after")
    def require_identity(self) -> "LoginOptionsRequest":
        if (self.user_id is None) == (self.username is None):
            raise ValueError("Provide exactly one of user_id or username")
        return self


class PasskeyLoginFailureRequest(LoginOptionsRequest):
    challenge: str = Field(min_length=1, max_length=512)


class LoginVerifyRequest(BaseModel):
    user_id: UUID | None = None
    username: str | None = Field(default=None, min_length=1, max_length=255)
    credential: WebAuthnCredential

    @model_validator(mode="after")
    def require_identity(self) -> "LoginVerifyRequest":
        if (self.user_id is None) == (self.username is None):
            raise ValueError("Provide exactly one of user_id or username")
        return self


class LoginVerifyResponse(BaseModel):
    success: bool
    authentication: Literal["verified"]
    score: int = Field(ge=0, le=RISK_SCORE_MAX)
    risk_level: Literal["LOW", "MEDIUM", "HIGH", "CRITICAL"]
    action: Literal["ALLOW", "STEP_UP", "BLOCK"]
    engine: str = "RISK ENGINE V4.1 + GEMINI AI SCORING"
    explanation: str | None = None
    risk_v2: dict[str, Any] | None = None
    session_id: UUID | None = None
    access_token: str | None = None
    step_up_required: bool = False
    step_up_challenge_id: UUID | None = None
    step_up_options: dict[str, Any] | None = None
    message: str
    role: Literal["user", "admin"] | None = None
    requires_password_setup: bool = False


class LogoutRequest(BaseModel):
    session_id: UUID


class StepUpVerifyRequest(BaseModel):
    step_up_challenge_id: UUID
    code: str = Field(min_length=6, max_length=12)


class StepUpPasskeyVerifyRequest(BaseModel):
    step_up_challenge_id: UUID
    credential: WebAuthnCredential


class RecoveryRequest(BaseModel):
    username: str = Field(min_length=1, max_length=255)
    code: str = Field(min_length=8, max_length=100)


class SessionResponse(BaseModel):
    success: bool
    session_id: UUID
    access_token: str
    step_up_completed: bool
    role: Literal["user", "admin"]
    requires_password_setup: bool = False
