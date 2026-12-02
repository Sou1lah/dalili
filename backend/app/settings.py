from pathlib import Path
from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=Path(__file__).resolve().parents[1] / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: Literal["development", "production"] = "development"
    allow_unauthenticated_local: bool = False
    gemini_api_key: SecretStr | None = None
    gemini_generation_model: str = "gemini-3.5-flash-lite"
    gemini_embedding_model: str = "gemini-embedding-001"
    embedding_dimensions: Literal[1536] = 1536
    database_url: SecretStr | None = None
    supabase_url: str | None = None
    supabase_anon_key: SecretStr | None = None
    supabase_service_role_key: SecretStr | None = None
    supabase_storage_url: str | None = None
    supabase_storage_bucket: str = "university-documents"
    default_institution: str = "UBMA"
    # Tuned for gemini-embedding-001: off-topic questions score about 0.60.
    min_retrieval_similarity: float = 0.64
    max_requests_per_minute: int = 8
    max_requests_per_day: int = 80
    # Only behind a tunnel or proxy you control: take the client IP from X-Forwarded-For.
    trust_proxy_headers: bool = False

    @property
    def gemini_key(self) -> str | None:
        if self.gemini_api_key is None:
            return None
        value = self.gemini_api_key.get_secret_value().strip()
        return value or None

    @property
    def database_dsn(self) -> str | None:
        if self.database_url is None:
            return None
        value = self.database_url.get_secret_value().strip()
        return value or None

