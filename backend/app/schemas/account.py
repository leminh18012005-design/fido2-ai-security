from datetime import date
from typing import Literal

from pydantic import AliasChoices, BaseModel, ConfigDict, EmailStr, Field, SecretStr, field_validator, model_validator


class PasswordRegisterRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    username: str = Field(min_length=3, max_length=50, pattern=r"^[A-Za-z0-9_.-]+$")
    email: EmailStr
    display_name: str = Field(min_length=1, max_length=100)
    password: SecretStr = Field(min_length=12, max_length=128)
    confirm_password: SecretStr = Field(min_length=12, max_length=128)

    @model_validator(mode="after")
    def passwords_match(self) -> "PasswordRegisterRequest":
        if self.password.get_secret_value() != self.confirm_password.get_secret_value():
            raise ValueError("Mật khẩu xác nhận không khớp.")
        return self


class PasswordLoginRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)

    identifier: str = Field(validation_alias=AliasChoices("identifier", "email"), min_length=1, max_length=255)
    password: SecretStr = Field(min_length=1, max_length=128)

    @field_validator("identifier")
    @classmethod
    def normalize_identifier(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Hãy nhập username hoặc email.")
        return normalized


class ChangePasswordRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    current_password: SecretStr | None = None
    new_password: SecretStr = Field(min_length=12, max_length=128)
    confirm_password: SecretStr = Field(min_length=12, max_length=128)

    @model_validator(mode="after")
    def passwords_match(self) -> "ChangePasswordRequest":
        if self.new_password.get_secret_value() != self.confirm_password.get_secret_value():
            raise ValueError("Mật khẩu xác nhận không khớp.")
        return self


class ProfileUpdateRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")

    display_name: str | None = Field(default=None, min_length=1, max_length=100)
    contact_email: EmailStr | None = None
    birth_date: date | None = None
    gender: Literal["female", "male", "non_binary", "prefer_not_to_say"] | None = None
    country: str | None = Field(default=None, max_length=100)
    city: str | None = Field(default=None, max_length=100)
    bio: str | None = Field(default=None, max_length=500)
    phone: str | None = Field(default=None, max_length=32, pattern=r"^\+?[0-9 ()-]{5,32}$")

    @field_validator("birth_date")
    @classmethod
    def birth_date_not_in_future(cls, value: date | None) -> date | None:
        if value and value > date.today():
            raise ValueError("Ngày sinh không thể ở tương lai.")
        return value

    @field_validator("birth_date")
    @classmethod
    def birth_date_reasonable(cls, value: date | None) -> date | None:
        if value and value < date(1900, 1, 1):
            raise ValueError("Ngày sinh phải từ năm 1900 trở đi.")
        return value

    @model_validator(mode="after")
    def require_at_least_one_field(self) -> "ProfileUpdateRequest":
        if not self.model_fields_set:
            raise ValueError("Hãy nhập ít nhất một thông tin cần cập nhật.")
        return self
