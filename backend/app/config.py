from functools import lru_cache
from email_validator import EmailNotValidError, validate_email
from typing import Literal
from urllib.parse import urlparse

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
    gemini_risk_timeout_seconds: float = 10.0
    trusted_proxy_cidrs: str = ""
    geoip_mmdb_path: str | None = None
    network_intel_url: str | None = None
    network_intel_api_key: SecretStr | None = None
    network_intel_timeout_seconds: float = 2.0
    network_intel_min_confidence: float = 0.8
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
    admin_alert_emails: str = ""
    email_outbox_worker_enabled: bool = False
    email_outbox_poll_interval_seconds: float = 5
    email_outbox_batch_size: int = 10
    email_outbox_concurrency: int = 5
    email_outbox_lease_timeout_seconds: int = 120
    email_outbox_max_attempts: int = 5
    email_outbox_retry_base_seconds: float = 30
    email_outbox_retry_max_seconds: float = 3600
    email_outbox_shutdown_timeout_seconds: float = 120
    email_smtp_timeout_seconds: float = 10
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
        if self.geoip_mmdb_path is not None and not self.geoip_mmdb_path.strip():
            self.geoip_mmdb_path = None
        if self.network_intel_url is not None and not self.network_intel_url.strip():
            self.network_intel_url = None
        if self.network_intel_api_key is not None and not self.network_intel_api_key.get_secret_value().strip():
            self.network_intel_api_key = None
        if self.auth_cookie_samesite == "none" and not self.auth_cookie_secure:
            raise ValueError("AUTH_COOKIE_SECURE must be true when AUTH_COOKIE_SAMESITE=none")
        if self.avatar_max_size_bytes < 1024:
            raise ValueError("AVATAR_MAX_SIZE_BYTES must be at least 1024")
        if not 0.1 <= self.network_intel_timeout_seconds <= 5:
            raise ValueError("NETWORK_INTEL_TIMEOUT_SECONDS must be between 0.1 and 5")
        if not 0 <= self.network_intel_min_confidence <= 1:
            raise ValueError("NETWORK_INTEL_MIN_CONFIDENCE must be between 0 and 1")
        if bool(self.network_intel_url) != bool(self.network_intel_api_key):
            raise ValueError("NETWORK_INTEL_URL and NETWORK_INTEL_API_KEY must be configured together")
        if self.network_intel_url:
            provider_url = urlparse(self.network_intel_url)
            local_http = provider_url.scheme == "http" and provider_url.hostname in {"localhost", "127.0.0.1", "::1"}
            if not provider_url.hostname or provider_url.username or provider_url.password or (provider_url.scheme != "https" and not local_http):
                raise ValueError("NETWORK_INTEL_URL must be HTTPS (HTTP is allowed only for localhost) and must not include credentials")
        if self.email_outbox_poll_interval_seconds <= 0 or self.email_outbox_batch_size <= 0:
            raise ValueError("Email outbox polling interval and batch size must be positive")
        if self.email_outbox_batch_size > 100:
            raise ValueError("Email outbox batch size cannot exceed 100")
        if self.email_outbox_concurrency <= 0 or self.email_outbox_concurrency > 25:
            raise ValueError("Email outbox concurrency must be between 1 and 25")
        if (self.email_outbox_worker_enabled and self.smtp_host and self.smtp_from_email
                and not 1 <= self.smtp_port <= 65535):
            raise ValueError("SMTP port must be between 1 and 65535 when the outbox worker is enabled")
        if self.email_outbox_worker_enabled and self.email_outbox_lease_timeout_seconds <= self.email_smtp_timeout_seconds:
            raise ValueError("Email outbox lease timeout must exceed the SMTP timeout")
        if self.email_outbox_max_attempts <= 0 or self.email_outbox_retry_base_seconds <= 0:
            raise ValueError("Email outbox retry attempts and base delay must be positive")
        if self.email_outbox_retry_max_seconds < self.email_outbox_retry_base_seconds:
            raise ValueError("Email outbox maximum retry delay must be at least the base delay")
        if self.email_outbox_shutdown_timeout_seconds <= 0 or self.email_smtp_timeout_seconds <= 0:
            raise ValueError("Email outbox shutdown and SMTP timeouts must be positive")
        if (self.email_outbox_worker_enabled
                and self.email_outbox_shutdown_timeout_seconds < self.email_outbox_batch_size * self.email_smtp_timeout_seconds):
            raise ValueError("Email outbox shutdown timeout must allow the current batch to drain")
        return self

    @property
    def smtp_is_configured(self) -> bool:
        if not (self.security_alert_email_enabled and self.smtp_host and self.smtp_from_email):
            return False
        if not (1 <= self.smtp_port <= 65535) or any(char.isspace() for char in self.smtp_host):
            return False
        try:
            validate_email(self.smtp_from_email, check_deliverability=False)
        except EmailNotValidError:
            return False
        return (
            bool(self.smtp_username) == bool(self.smtp_password)
            and self.smtp_use_tls
        )

    @property
    def allowed_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    @property
    def google_is_configured(self) -> bool:
        return bool(self.google_client_id and self.google_client_secret and self.google_redirect_uri)


@lru_cache
def get_settings() -> Settings:
    return Settings()
