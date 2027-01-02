"""Synthetic ASGI rate-limit regression tests; no Firebase/network access."""
import os

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

os.environ.setdefault("ENV", "development")
os.environ.setdefault("JWT_SECRET", "synthetic-test-only-jwt-secret-at-least-32-characters")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic-test-only")
os.environ.setdefault("DATABASE_URL", "postgresql://localhost/test")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-test-only")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic-test-only")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic-test-only")

from app.core.middleware import RateLimitMiddleware, setup_middleware
from app.core.config import settings


def create_client(monkeypatch):
    monkeypatch.setattr(settings, "RATE_LIMIT_REQUESTS_PER_MINUTE", 2)
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "https://example.invalid")
    app = FastAPI()
    setup_middleware(app)

    @app.get("/probe")
    async def probe():
        return {"ok": True}

    @app.get("/health")
    async def health():
        return {"ok": True}

    return TestClient(app, raise_server_exceptions=False)


def test_exhaustion_returns_429_with_headers(monkeypatch):
    with create_client(monkeypatch) as client:
        assert client.get("/probe").status_code == 200
        assert client.get("/probe").status_code == 200
        response = client.get("/probe", headers={"Origin": "https://example.invalid"})
        assert response.status_code == 429
        assert response.json()["status_code"] == 429
        assert 1 <= int(response.headers["Retry-After"]) <= 60
        assert response.headers["X-RateLimit-Remaining"] == "0"
        assert response.headers["Cache-Control"] == "no-store, max-age=0"
        assert response.headers["Access-Control-Allow-Origin"] == "https://example.invalid"


def test_untrusted_forwarded_for_cannot_bypass_limit(monkeypatch):
    with create_client(monkeypatch) as client:
        assert client.get("/probe", headers={"X-Forwarded-For": "192.0.2.1"}).status_code == 200
        assert client.get("/probe", headers={"X-Forwarded-For": "192.0.2.2"}).status_code == 200
        assert client.get("/probe", headers={"X-Forwarded-For": "192.0.2.3"}).status_code == 429


def test_health_stays_available(monkeypatch):
    with create_client(monkeypatch) as client:
        for _ in range(4):
            assert client.get("/health").status_code == 200
        assert client.get("/probe").status_code == 200


def test_window_expiry_and_retry_after(monkeypatch):
    from app.core import middleware

    now = [100.0]
    monkeypatch.setattr(middleware, "monotonic", lambda: now[0])
    with create_client(monkeypatch) as client:
        assert client.get("/probe").headers["X-RateLimit-Remaining"] == "1"
        now[0] = 120.0
        assert client.get("/probe").headers["X-RateLimit-Remaining"] == "0"
        response = client.get("/probe")
        assert response.status_code == 429
        assert response.headers["Retry-After"] == "40"
        now[0] = 160.0
        assert client.get("/probe").status_code == 200
        assert client.get("/probe").status_code == 429


@pytest.mark.asyncio
async def test_capacity_expiry_and_existing_clients(monkeypatch):
    import httpx
    from app.core import middleware

    now = [100.0]
    monkeypatch.setattr(middleware, "monotonic", lambda: now[0])
    app = FastAPI()

    @app.get("/probe")
    async def probe():
        return {"ok": True}

    limiter = RateLimitMiddleware(app, requests_per_minute=2, max_clients=2)

    async def request(ip):
        transport = httpx.ASGITransport(app=limiter, client=(ip, 1234))
        async with httpx.AsyncClient(transport=transport, base_url="http://test") as client:
            return await client.get("/probe")

    assert (await request("192.0.2.1")).status_code == 200
    assert (await request("192.0.2.2")).status_code == 200
    assert (await request("192.0.2.3")).status_code == 429
    assert len(limiter.requests) == 2
    assert (await request("192.0.2.1")).status_code == 200
    assert (await request("192.0.2.1")).status_code == 429
    now[0] = 161.0
    assert (await request("192.0.2.3")).status_code == 200
    assert len(limiter.requests) == 1


def test_preflight_and_denied_origin(monkeypatch):
    with create_client(monkeypatch) as client:
        response = client.options("/probe", headers={
            "Origin": "https://example.invalid", "Access-Control-Request-Method": "GET",
        })
        assert response.status_code == 200
        assert client.get("/probe").status_code == 200
        assert client.get("/probe").status_code == 200
        response = client.get("/probe", headers={"Origin": "https://untrusted.invalid"})
        assert response.status_code == 429
        assert "Access-Control-Allow-Origin" not in response.headers
        assert response.headers["X-Request-Id"]
