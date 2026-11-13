from functools import lru_cache
from typing import Literal

from pydantic import SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    rp_id: str = "localhost"
    rp_name: str = "FIDO2 AI Security System"
    origin: str = "http://localhost:5173"
    session_secret: str
    admin_setup_token: str | None = None
    gemini_api_key: SecretStr | None = None
    gemini_model: str = "gemini-2.5-flash"
    step_up_otp_ttl_seconds: int = 300
    cors_origins: str = "http://localhost:5173"
    frontend_url: str = "http://localhost:5173"
    google_client_id: str | None = None
    google_client_secret: str | None = None
    google_redirect_uri: str | None = None
    auth_cookie_name: str = "fido_session"
    auth_cookie_secure: bool = False
    auth_cookie_samesite: Literal["lax", "strict", "none"] = "lax"
    avatar_storage_dir: str = "uploads/avatars"
    avatar_max_size_bytes: int = 5_242_880
    security_alert_email_enabled: bool = False
    smtp_host: str | None = None
    smtp_port: int = 587
    smtp_username: str | None = None
    smtp_password: SecretStr | None = None
    smtp_from_email: str | None = None
    smtp_from_name: str = "FIDO2 AI Security"
    smtp_use_tls: bool = True
    security_alert_failed_login_threshold: int = 5
    security_alert_failed_login_window_minutes: int = 10
    security_alert_email_cooldown_minutes: int = 15

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    @model_validator(mode="after")
    def validate_cookie_settings(self) -> "Settings":
        if self.auth_cookie_samesite == "none" and not self.auth_cookie_secure:
            raise ValueError("AUTH_COOKIE_SECURE must be true when AUTH_COOKIE_SAMESITE=none")
        if self.avatar_max_size_bytes < 1024:
            raise ValueError("AVATAR_MAX_SIZE_BYTES must be at least 1024")
        return self

    @property
    def allowed_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    @property
    def google_is_configured(self) -> bool:
        return bool(self.google_client_id and self.google_client_secret and self.google_redirect_uri)


@lru_cache
def get_settings() -> Settings:
    return Settings()
