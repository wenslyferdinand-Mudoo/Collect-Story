"""Synthetic HTTP policy tests; no outbound network or user records."""
import os
os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.core.config import settings
from app.core.middleware import setup_middleware


def _app(monkeypatch):
    monkeypatch.setattr(settings, "ENV", "production")
    monkeypatch.setattr(settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(settings, "RATE_LIMIT_REDIS_FALLBACK", True)
    app = FastAPI()
    setup_middleware(app)

    @app.get("/health")
    async def health():
        return {"ok": True}

    return app


def test_production_without_approved_host_does_not_assume_brand_domain(monkeypatch):
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "")
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "")
    app = _app(monkeypatch)
    with TestClient(app, base_url="https://collectstory.app") as client:
        assert client.get("/health").status_code == 400


def test_production_wildcard_cors_cannot_reflect_untrusted_origin(monkeypatch):
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "*")
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    app = _app(monkeypatch)
    with TestClient(app, base_url="https://api.synthetic.invalid") as client:
        response = client.options("/health", headers={
            "Origin": "https://untrusted.example.invalid",
            "Access-Control-Request-Method": "GET",
        })
        assert response.status_code == 400
        assert "access-control-allow-origin" not in response.headers


def test_explicit_production_host_and_origin_are_exact(monkeypatch):
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "https://web.synthetic.invalid")
    app = _app(monkeypatch)
    with TestClient(app, base_url="https://api.synthetic.invalid") as client:
        assert client.get("/health").status_code == 200
        allowed = client.options("/health", headers={
            "Origin": "https://web.synthetic.invalid",
            "Access-Control-Request-Method": "GET",
        })
        assert allowed.status_code == 200
        assert allowed.headers["access-control-allow-origin"] == "https://web.synthetic.invalid"
        assert "access-control-allow-credentials" not in allowed.headers
        denied = client.options("/health", headers={
            "Origin": "https://untrusted.example.invalid",
            "Access-Control-Request-Method": "GET",
        })
        assert denied.status_code == 400
        assert "access-control-allow-origin" not in denied.headers
        for host in ("collectstory.app", "sub.api.synthetic.invalid", "www.api.synthetic.invalid"):
            unwanted = client.get("/health", headers={"Host": host}, follow_redirects=False)
            assert unwanted.status_code == 400


def test_native_only_production_can_explicitly_disable_all_cors(monkeypatch):
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "")
    app = _app(monkeypatch)
    with TestClient(app, base_url="https://api.synthetic.invalid") as client:
        assert client.get("/health").status_code == 200
        response = client.options("/health", headers={
            "Origin": "https://any.synthetic.invalid",
            "Access-Control-Request-Method": "GET",
        })
        assert response.status_code == 400


def test_production_http_policy_rejects_ambiguous_hosts_and_origins(monkeypatch):
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "")
    for bad_host in ("*", "*.synthetic.invalid", "https://synthetic.invalid", "name:443", "name,,other"):
        monkeypatch.setattr(settings, "TRUSTED_HOSTS", bad_host)
        assert settings.production_http_policy is None
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    for invalid in ("http://web.synthetic.invalid", "https://user@web.synthetic.invalid",
                    "https://web.synthetic.invalid/path", "https://web.synthetic.invalid:99999",
                    "https://web.synthetic.invalid?secret=value", "https://*.synthetic.invalid"):
        monkeypatch.setattr(settings, "ALLOWED_ORIGINS", invalid)
        assert settings.production_http_policy is None


def test_environment_typo_is_rejected():
    import pytest
    from pydantic import ValidationError
    from app.core.config import Settings
    with pytest.raises(ValidationError):
        Settings(ENV="prod", _env_file=None)
