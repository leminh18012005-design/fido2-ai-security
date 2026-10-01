from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    database_url: str
    rp_id: str = "localhost"
    rp_name: str = "FIDO2 AI Security System"
    origin: str = "http://localhost:5173"
    session_secret: str
    admin_setup_token: str | None = None
    mock_ai_enabled: bool = True
    step_up_otp_ttl_seconds: int = 300
    cors_origins: str = "http://localhost:5173"

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    @property
    def allowed_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
