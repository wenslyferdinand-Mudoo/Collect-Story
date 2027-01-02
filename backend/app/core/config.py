"""
Collect Story - FastAPI Configuration
Centralized configuration management with Pydantic Settings
"""

import re
from functools import lru_cache
from urllib.parse import urlsplit
from typing import List, Optional

from pydantic_settings import BaseSettings
from pydantic import Field, validator


class Settings(BaseSettings):
    """Application settings loaded from environment variables"""

    # ====================
    # Environment
    # ====================
    ENV: str = Field(default="development", env="ENV")
    DEBUG: bool = Field(default=True, env="DEBUG")

    @validator("ENV")
    def validate_environment(cls, value):
        normalized = value.strip().lower()
        if normalized not in {"development", "testing", "test", "staging", "production"}:
            raise ValueError("ENV must identify a supported environment")
        return normalized

    @property
    def is_production(self) -> bool:
        return self.ENV.lower() == "production"

    @property
    def is_development(self) -> bool:
        return self.ENV.lower() == "development"

    # ====================
    # App Config
    # ====================
    APP_NAME: str = Field(default="Collect Story API", env="APP_NAME")
    APP_VERSION: str = Field(default="1.0.0", env="APP_VERSION")
    APP_HOST: str = Field(default="0.0.0.0", env="APP_HOST")
    APP_PORT: int = Field(default=8000, env="APP_PORT")

    # ====================
    # Security
    # ====================
    JWT_SECRET: str = Field(..., env="JWT_SECRET")  # Required
    JWT_ALGORITHM: str = Field(default="HS256", env="JWT_ALGORITHM")
    JWT_ACCESS_TOKEN_EXPIRE_MINUTES: int = Field(default=30, env="JWT_ACCESS_TOKEN_EXPIRE_MINUTES")
    JWT_REFRESH_TOKEN_EXPIRE_DAYS: int = Field(default=7, env="JWT_REFRESH_TOKEN_EXPIRE_DAYS")

    INTERNAL_API_KEY: str = Field(..., env="INTERNAL_API_KEY")  # Required

    @validator("JWT_SECRET")
    def validate_jwt_secret(cls, v):
        if len(v) < 32:
            raise ValueError("JWT_SECRET must be at least 32 characters long")
        return v

    # ====================
    # CORS
    # ====================
    ALLOWED_ORIGINS: str = Field(default="http://localhost:3000", env="ALLOWED_ORIGINS")
    TRUSTED_HOSTS: str = Field(default="", env="TRUSTED_HOSTS")

    @property
    def cors_origins(self) -> List[str]:
        return [origin.strip() for origin in self.ALLOWED_ORIGINS.split(",")]

    @staticmethod
    def _exact_host(value: str) -> bool:
        if not value or len(value) > 253:
            return False
        return all(
            re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", part) is not None
            for part in value.lower().split(".")
        )

    @property
    def production_http_policy(self) -> Optional[tuple[list[str], list[str]]]:
        """Explicit DNS hosts and HTTPS browser origins; no guessed domain."""
        hosts = list(dict.fromkeys(item.strip().lower() for item in self.TRUSTED_HOSTS.split(",")))
        if not hosts or not all(self._exact_host(host) for host in hosts):
            return None
        origins: list[str] = []
        configured = self.ALLOWED_ORIGINS.strip()
        if not configured:
            return hosts, origins  # Native-only API: no browser origins allowed.
        for value in configured.split(","):
            value = value.strip()
            if not value or any(ch.isspace() for ch in value) or "?" in value or "#" in value:
                return None
            try:
                parsed = urlsplit(value)
                host = parsed.hostname or ""
                port = parsed.port
            except ValueError:
                return None
            if (parsed.scheme != "https" or not self._exact_host(host)
                    or parsed.username is not None or parsed.password is not None
                    or parsed.path not in ("", "/")
                    or (port is not None and not 1 <= port <= 65535)):
                return None
            origin = f"https://{host}" + (f":{port}" if port not in (None, 443) else "")
            if origin not in origins:
                origins.append(origin)
        return hosts, origins

    # ====================
    # Database
    # ====================
    DATABASE_URL: str = Field(..., env="DATABASE_URL")  # Required
    REDIS_URL: str = Field(default="redis://localhost:6379/0", env="REDIS_URL")

    # ====================
    # Firebase
    # ====================
    FIREBASE_PROJECT_ID: str = Field(..., env="FIREBASE_PROJECT_ID")
    FIREBASE_PRIVATE_KEY: str = Field(..., env="FIREBASE_PRIVATE_KEY")
    FIREBASE_CLIENT_EMAIL: str = Field(..., env="FIREBASE_CLIENT_EMAIL")
    FIREBASE_CREDENTIALS_PATH: Optional[str] = Field(default=None, env="FIREBASE_CREDENTIALS_PATH")
    # Named database in this candidate; the canonical production project and
    # database must be explicitly approved and aligned with both clients.
    FIRESTORE_DATABASE_ID: str = Field(default="default", env="FIRESTORE_DATABASE_ID")

    # ====================
    # API Keys (External)
    # ====================
    TMDB_API_KEY: str = Field(..., env="TMDB_API_KEY")
    TMDB_READ_ACCESS_TOKEN: Optional[str] = Field(default=None, env="TMDB_READ_ACCESS_TOKEN")
    ANILIST_CLIENT_ID: Optional[str] = Field(default=None, env="ANILIST_CLIENT_ID")
    ANILIST_CLIENT_SECRET: Optional[str] = Field(default=None, env="ANILIST_CLIENT_SECRET")
    ANILIST_REDIRECT_URL: str = Field(
        default="https://anilist.co/api/v2/oauth/pin",
        env="ANILIST_REDIRECT_URL",
    )
    ANILIST_AUTHORIZE_URL: str = Field(
        default="https://anilist.co/api/v2/oauth/authorize",
        env="ANILIST_AUTHORIZE_URL",
    )
    ANILIST_TOKEN_URL: str = Field(
        default="https://anilist.co/api/v2/oauth/token",
        env="ANILIST_TOKEN_URL",
    )
    # Optional Fernet key for at-rest encryption of stored AniList tokens.
    # If unset, a key is derived deterministically from JWT_SECRET so existing
    # deployments keep working without an extra env var.
    ANILIST_TOKEN_ENCRYPTION_KEY: Optional[str] = Field(
        default=None, env="ANILIST_TOKEN_ENCRYPTION_KEY"
    )
    YOUTUBE_API_KEY: str = Field(..., env="YOUTUBE_API_KEY")  # Required — never expose in Flutter

    # ====================
    # Rate Limiting
    # ====================
    RATE_LIMIT_REQUESTS_PER_MINUTE: int = Field(default=100, env="RATE_LIMIT_REQUESTS_PER_MINUTE")
    RATE_LIMIT_BURST_SIZE: int = Field(default=20, env="RATE_LIMIT_BURST_SIZE")
    # A separate, generous IP allowance protects expensive verification even
    # when every supplied token is invalid or identifies a different account.
    AUTH_ADMISSION_REQUESTS_PER_MINUTE: int = Field(default=600, gt=0, env="AUTH_ADMISSION_REQUESTS_PER_MINUTE")
    AUTH_ADMISSION_BURST_SIZE: int = Field(default=120, gt=0, env="AUTH_ADMISSION_BURST_SIZE")
    RATE_LIMIT_STORAGE_BACKEND: str = Field(default="redis", env="RATE_LIMIT_STORAGE_BACKEND")
    RATE_LIMIT_REDIS_FALLBACK: bool = Field(default=True, env="RATE_LIMIT_REDIS_FALLBACK")
    TRUST_PROXY_HEADERS: bool = Field(default=False, env="TRUST_PROXY_HEADERS")
    TRUSTED_PROXY_IPS: str = Field(default="", env="TRUSTED_PROXY_IPS")

    @property
    def trusted_proxy_ips(self) -> List[str]:
        return [ip.strip() for ip in self.TRUSTED_PROXY_IPS.split(",") if ip.strip()]

    # ====================
    # External APIs
    # ====================
    TMDB_BASE_URL: str = Field(default="https://api.themoviedb.org/3", env="TMDB_BASE_URL")
    TMDB_IMAGE_BASE_URL: str = Field(default="https://image.tmdb.org/t/p", env="TMDB_IMAGE_BASE_URL")
    ANILIST_PROXY_QUERY_HASHES: str = Field(default="", env="ANILIST_PROXY_QUERY_HASHES")
    ANILIST_GRAPHQL_URL: str = Field(default="https://graphql.anilist.co", env="ANILIST_GRAPHQL_URL")
    YOUTUBE_API_BASE_URL: str = Field(default="https://www.googleapis.com/youtube/v3", env="YOUTUBE_API_BASE_URL")
    CACHE_TTL_YOUTUBE: int = Field(default=3600, env="CACHE_TTL_YOUTUBE")  # 1h — trailers don't change often

    # Cache TTL (seconds)
    CACHE_TTL_TMDB: int = Field(default=3600, env="CACHE_TTL_TMDB")
    CACHE_TTL_ANILIST: int = Field(default=1800, env="CACHE_TTL_ANILIST")
    CACHE_TTL_SEARCH: int = Field(default=300, env="CACHE_TTL_SEARCH")

    # ====================
    # Gamification
    # ====================
    XP_BASE_MULTIPLIER: int = Field(default=10, env="XP_BASE_MULTIPLIER")
    XP_STREAK_BONUS_MULTIPLIER: float = Field(default=0.5, env="XP_STREAK_BONUS_MULTIPLIER")
    XP_QUIZ_CORRECT_BONUS: int = Field(default=50, env="XP_QUIZ_CORRECT_BONUS")
    XP_MEMORY_TAG_BONUS: int = Field(default=20, env="XP_MEMORY_TAG_BONUS")
    XP_RECOMMENDATION_BONUS: int = Field(default=30, env="XP_RECOMMENDATION_BONUS")

    STREAK_RESET_HOURS: int = Field(default=48, env="STREAK_RESET_HOURS")
    STREAK_MAX_DAYS: int = Field(default=365, env="STREAK_MAX_DAYS")

    # ====================
    # Monitoring
    # ====================
    SENTRY_ENABLED: bool = Field(default=False, env="SENTRY_ENABLED")
    SENTRY_DSN: Optional[str] = Field(default=None, env="SENTRY_DSN")
    LOG_LEVEL: str = Field(default="INFO", env="LOG_LEVEL")
    LOG_FORMAT: str = Field(default="text", env="LOG_FORMAT")

    class Config:
        env_file = ".env"
        env_file_encoding = "utf-8"
        case_sensitive = True
        extra = "ignore"  # Allow extra fields in .env without validation errors


@lru_cache()
def get_settings() -> Settings:
    """Get cached settings instance"""
    return Settings()


# Global settings instance
settings = get_settings()
