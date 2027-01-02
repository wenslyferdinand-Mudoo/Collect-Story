"""Readiness must verify dependencies; dev diagnostics must not disclose secrets."""
import os
import asyncio
import pytest

os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

import main
from app.core import firebase


@pytest.fixture(autouse=True)
def clear_probe_cache(monkeypatch):
    monkeypatch.setattr(main, "_readiness_cached", None)
    monkeypatch.setattr(main, "_readiness_expires", 0.0)
    monkeypatch.setattr(main, "_readiness_lock", asyncio.Lock())


class FakeStore:
    def __init__(self, fail=False):
        self.fail = fail
        self.reads = 0
        self.closed = False

    def collection(self, name):
        assert name == "serviceHealth"
        return self

    def document(self, name):
        assert name == "readiness-probe"
        return self

    def get(self, *, timeout, retry):
        assert timeout <= 3 and retry is None
        self.reads += 1
        if self.fail:
            raise RuntimeError("SYNTHETIC_PRIVATE_DATABASE")

    def close(self):
        self.closed = True


def test_firebase_app_initialized_is_not_readiness(monkeypatch):
    store = FakeStore(fail=True)
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(main.settings, "REDIS_URL", "")
    result = asyncio.run(main.readiness_check())
    assert result.status_code == 503
    assert store.reads == 1 and store.closed
    assert b"SYNTHETIC_PRIVATE_DATABASE" not in result.body


def test_memory_mode_does_not_probe_unused_redis(monkeypatch):
    store = FakeStore()
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "ENV", "testing")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(main.settings, "REDIS_URL", "redis://synthetic.invalid:6379")
    import redis.asyncio
    def forbid(*args, **kwargs):
        raise AssertionError("unused Redis must not be contacted")
    monkeypatch.setattr(redis.asyncio, "from_url", forbid)
    result = asyncio.run(main.readiness_check())
    assert result["status"] == "ready"
    assert store.reads == 1 and store.closed


def test_redis_failure_is_closed_when_required_in_development(monkeypatch):
    store = FakeStore()
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "ENV", "testing")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "redis")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_REDIS_FALLBACK", False)
    class Redis:
        closed = False
        async def ping(self):
            raise RuntimeError("SYNTHETIC_PRIVATE_REDIS")
        async def aclose(self):
            self.closed = True
    fake_redis = Redis()
    monkeypatch.setattr("redis.asyncio.from_url", lambda *a, **kw: fake_redis)
    result = asyncio.run(main.readiness_check())
    assert result.status_code == 503
    assert fake_redis.closed
    assert b"SYNTHETIC_PRIVATE_REDIS" not in result.body


def test_readiness_concurrent_and_cached_requests_use_one_probe(monkeypatch):
    calls = 0
    async def probe():
        nonlocal calls
        calls += 1
        await asyncio.sleep(0)
        return True, {"firestore": "ok"}
    monkeypatch.setattr(main, "_probe_readiness", probe)
    async def run():
        results = await asyncio.gather(*(main.readiness_check() for _ in range(5)))
        assert all(result["status"] == "ready" for result in results)
        assert len({result["checked_at"] for result in results}) == 1
    asyncio.run(run())
    assert calls == 1


def test_production_requires_shared_fail_closed_rate_limits(monkeypatch):
    store = FakeStore()
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "ENV", "production")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    result = asyncio.run(main.readiness_check())
    assert result.status_code == 503


def test_dev_debug_routes_require_key_and_do_not_echo_secret(monkeypatch):
    from fastapi import FastAPI
    from fastapi.testclient import TestClient
    from app.core.config import settings
    key = "SYNTHETIC_PRIVATE_KEY"
    monkeypatch.setattr(settings, "INTERNAL_API_KEY", key)
    monkeypatch.setattr(main, "_SENTRY_ACTIVE", False)
    app = FastAPI()
    app.add_api_route("/test/api-key", main.dev_test_api_key, methods=["GET"])
    app.add_api_route("/sentry-debug", main.dev_trigger_sentry_error, methods=["GET"])
    with TestClient(app) as client:
        assert client.get("/sentry-debug").status_code == 403
        result = client.get("/sentry-debug", headers={"X-API-Key": key})
        assert result.status_code == 503
        result = client.get("/test/api-key", headers={"X-API-Key": key})
        assert result.json() == {"message": "API key valid"}
        assert key not in result.text


@pytest.mark.skipif(os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1", reason="loopback demo emulator required")
def test_read_only_firestorm_probe_with_demo_database(monkeypatch):
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    client = Client(project="demo-collect-story-readiness", credentials=AnonymousCredentials(), database="default")
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: client)
    main._probe_firestore()


def test_production_readiness_must_not_claim_ready_without_approved_http_policy(monkeypatch):
    store = FakeStore()
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "ENV", "production")
    monkeypatch.setattr(main.settings, "TRUSTED_HOSTS", "")
    monkeypatch.setattr(main.settings, "ALLOWED_ORIGINS", "")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "redis")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_REDIS_FALLBACK", False)
    class Redis:
        async def ping(self):
            return True
        async def aclose(self):
            return None
    monkeypatch.setattr("redis.asyncio.from_url", lambda *args, **kwargs: Redis())
    result = asyncio.run(main.readiness_check())
    assert result.status_code == 503


def test_production_readiness_with_explicit_policy_and_dependencies(monkeypatch):
    store = FakeStore()
    monkeypatch.setattr(firebase, "is_firebase_initialized", lambda: True)
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: store)
    monkeypatch.setattr(main.settings, "ENV", "production")
    monkeypatch.setattr(main.settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    monkeypatch.setattr(main.settings, "ALLOWED_ORIGINS", "")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_STORAGE_BACKEND", "redis")
    monkeypatch.setattr(main.settings, "RATE_LIMIT_REDIS_FALLBACK", False)
    class Redis:
        async def ping(self):
            return True
        async def aclose(self):
            return None
    monkeypatch.setattr("redis.asyncio.from_url", lambda *args, **kwargs: Redis())
    result = asyncio.run(main.readiness_check())
    assert result["status"] == "ready"
    assert result["services"]["http_policy"] == "configured"
