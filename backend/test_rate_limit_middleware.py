"""Unit tests for rate limiting and trusted proxy behavior."""
import asyncio
import os

os.environ.setdefault("ENV", "testing")
os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_1234567890")
os.environ.setdefault("DATABASE_URL", "postgresql://user:pass@localhost:5432/db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "test-project")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\nMIIEvgIBADAN\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "test@collectstory.iam.gserviceaccount.com")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

from app.core.middleware import RateLimitMiddleware, get_client_ip, setup_middleware, UserContextMiddleware


def make_request(peer, forwarded=None):
    from starlette.requests import Request
    headers = []
    if forwarded is not None:
        headers.append((b"x-forwarded-for", forwarded.encode("ascii")))
    return Request({
        "type": "http", "http_version": "1.1", "method": "GET", "scheme": "http",
        "path": "/api/test", "raw_path": b"/api/test", "query_string": b"",
        "headers": headers, "server": ("testserver", 80), "client": (peer, 1234),
    })


def test_burst_size_is_enforced_and_bucket_refills():
    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  requests_per_minute=60, burst_size=2, storage_backend="memory")
    assert limiter._consume_memory("user:a", now=100)[0] is True
    assert limiter._consume_memory("user:a", now=100)[0] is True
    allowed, _, retry = limiter._consume_memory("user:a", now=100)
    assert not allowed and retry == 1
    assert limiter._consume_memory("user:a", now=101)[0] is True


def test_forwarded_header_is_ignored_by_default():
    assert get_client_ip(make_request("203.0.113.10", "198.51.100.20")) == "203.0.113.10"


def test_forwarded_header_requires_configured_trusted_peer():
    request = make_request("10.0.0.5", "198.51.100.20")
    assert get_client_ip(request, True, ["10.0.0.0/8"]) == "198.51.100.20"
    assert get_client_ip(request, True, ["192.168.0.0/16"]) == "10.0.0.5"


def test_forwarded_chain_skips_trusted_proxies():
    request = make_request("10.0.0.5", "198.51.100.20, 10.0.0.6")
    assert get_client_ip(request, True, ["10.0.0.0/8"]) == "198.51.100.20"


def test_malformed_forwarded_header_falls_back_to_peer():
    request = make_request("10.0.0.5", "not-an-ip")
    assert get_client_ip(request, True, ["10.0.0.0/8"]) == "10.0.0.5"


def test_user_context_executes_before_rate_limiter():
    registrations = []

    class FakeApp:
        def add_middleware(self, cls, **kwargs):
            registrations.append(cls)

    setup_middleware(FakeApp())
    execution_order = list(reversed(registrations))
    assert execution_order.index(UserContextMiddleware) < execution_order.index(RateLimitMiddleware)


def test_redis_error_falls_back_to_memory():
    class BrokenRedis:
        async def eval(self, *args):
            raise ConnectionError("redis unavailable")

    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  storage_backend="redis", redis_fallback=True, burst_size=1)
    limiter._redis = BrokenRedis()
    assert asyncio.run(limiter._consume("test:user"))[0] is True
    assert limiter._redis_failed is True
    assert asyncio.run(limiter._consume("test:user"))[0] is False


def test_redis_error_can_fail_closed():
    import pytest
    from fastapi import HTTPException

    class BrokenRedis:
        async def eval(self, *args):
            raise ConnectionError("redis unavailable")

    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  storage_backend="redis", redis_fallback=False)
    limiter._redis = BrokenRedis()
    with pytest.raises(HTTPException) as error:
        asyncio.run(limiter._consume("test:user"))
    assert error.value.status_code == 503


def test_invalid_rate_limit_values_are_rejected():
    import pytest
    limiter_args = {"requests_per_minute": 0}
    with pytest.raises(ValueError):
        RateLimitMiddleware(lambda scope, receive, send: None, **limiter_args)
    with pytest.raises(ValueError):
        RateLimitMiddleware(lambda scope, receive, send: None, burst_size=0)


from fastapi import FastAPI
from fastapi.testclient import TestClient
from app.core.config import settings

def create_client(monkeypatch):
    monkeypatch.setattr(settings, "RATE_LIMIT_REQUESTS_PER_MINUTE", 2)
    monkeypatch.setattr(settings, "RATE_LIMIT_BURST_SIZE", 2)
    monkeypatch.setattr(settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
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


def test_window_expiry_and_retry_after():
    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  requests_per_minute=2, burst_size=2, storage_backend="memory")
    assert limiter._consume_memory("a", now=100)[0]
    assert limiter._consume_memory("a", now=100)[0]
    assert limiter._consume_memory("a", now=120) == (False, 0, 10)
    assert limiter._consume_memory("a", now=130)[0]
    assert not limiter._consume_memory("a", now=130)[0]


def test_capacity_expiry_and_existing_clients():
    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  requests_per_minute=2, burst_size=2,
                                  storage_backend="memory", max_clients=2)
    assert limiter._consume_memory("a", now=100)[0]
    assert limiter._consume_memory("b", now=100)[0]
    assert not limiter._consume_memory("c", now=100)[0]
    assert len(limiter._buckets) == 2
    assert limiter._consume_memory("a", now=100)[0]
    assert not limiter._consume_memory("a", now=100)[0]
    assert limiter._consume_memory("c", now=161)[0]
    assert len(limiter._buckets) == 1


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


def test_redis_fallback_recovers_without_retry_storm(monkeypatch):
    class Redis:
        fails = True
        calls = 0
        async def eval(self, *args):
            self.calls += 1
            if self.fails:
                raise ConnectionError("synthetic unavailable")
            return [1, 1, 0]
    redis = Redis()
    limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                  storage_backend="redis", redis_fallback=True, burst_size=1)
    limiter._redis = redis
    now = [100.0]
    monkeypatch.setattr("app.core.middleware.time.monotonic", lambda: now[0])
    assert asyncio.run(limiter._consume("synthetic"))[0]
    assert limiter._redis_failed
    redis.fails = False
    now[0] = 101.0
    asyncio.run(limiter._consume("synthetic"))
    assert redis.calls == 1
    now[0] = 131.0
    assert asyncio.run(limiter._consume("synthetic"))[0]
    assert redis.calls == 2 and not limiter._redis_failed


def test_rate_limit_redis_keys_are_stable_pseudonyms():
    from app.core.security import get_rate_limit_key
    uid = "SYNTHETIC_PRIVATE_UID"
    ip = "203.0.113.10"
    user_key = get_rate_limit_key(uid, ip)
    ip_key = get_rate_limit_key(None, ip)
    assert uid not in user_key and ip not in ip_key
    assert user_key != ip_key
    assert user_key == get_rate_limit_key(uid, "203.0.113.11")
    assert ip_key == get_rate_limit_key(None, ip)


def test_production_storage_misconfiguration_rejects_non_health_traffic(monkeypatch):
    monkeypatch.setattr(settings, "ENV", "production")
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "")
    monkeypatch.setattr(settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(settings, "RATE_LIMIT_REDIS_FALLBACK", True)
    app = FastAPI()
    setup_middleware(app)
    @app.get("/probe")
    async def probe():
        return {"ok": True}
    with TestClient(app, base_url="https://api.synthetic.invalid") as client:
        assert client.get("/probe").status_code == 503


def test_redis_recovery_probe_is_single_flight(monkeypatch):
    class Redis:
        def __init__(self):
            self.calls = 0
            self.started = asyncio.Event()
            self.release = asyncio.Event()
        async def eval(self, *args):
            self.calls += 1
            self.started.set()
            await self.release.wait()
            return [1, 1, 0]
    async def run():
        limiter = RateLimitMiddleware(lambda scope, receive, send: None,
                                      storage_backend="redis", redis_fallback=False)
        redis = Redis()
        limiter._redis = redis
        limiter._redis_failed = True
        limiter._redis_retry_at = 0
        first = asyncio.create_task(limiter._consume("a"))
        await redis.started.wait()
        from fastapi import HTTPException
        import pytest
        with pytest.raises(HTTPException) as error:
            await limiter._consume("b")
        assert error.value.status_code == 503
        assert redis.calls == 1
        redis.release.set()
        assert (await first)[0]
        assert not limiter._redis_failed
    asyncio.run(run())


def test_health_probes_do_not_attempt_token_verification(monkeypatch):
    from unittest.mock import AsyncMock
    from app.core import security
    verify = AsyncMock(side_effect=AssertionError("public probe must skip verification"))
    monkeypatch.setattr(security, "verify_firebase_id_token", verify)
    with create_client(monkeypatch) as client:
        assert client.get("/health", headers={"Authorization":"Bearer synthetic"}).status_code == 200
    assert verify.await_count == 0


def test_bearer_admission_limits_before_authentication_and_keeps_user_quota(monkeypatch):
    from app.core import security
    calls = []

    async def fake_auth(request, token):
        calls.append(token)
        return {"id": "synthetic-" + token, "auth_provider": "firebase"}

    monkeypatch.setattr(security, "get_request_authentication", fake_auth)
    consume = RateLimitMiddleware._consume_memory
    monkeypatch.setattr(RateLimitMiddleware, "_consume_memory", lambda self, key, now=None: consume(self, key, now=100.0))
    monkeypatch.setattr(settings, "RATE_LIMIT_REQUESTS_PER_MINUTE", 100)
    monkeypatch.setattr(settings, "RATE_LIMIT_BURST_SIZE", 20)
    monkeypatch.setattr(settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(settings, "TRUST_PROXY_HEADERS", False)
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "https://example.invalid")
    app = FastAPI()
    setup_middleware(app)

    @app.get("/probe")
    async def probe():
        return {"ok": True}

    with TestClient(app) as client:
        for i in range(120):
            response = client.get("/probe", headers={"Authorization": f"Bearer synthetic-{i}", "X-Forwarded-For": f"192.0.2.{i+1}"})
            assert response.status_code == 200
            assert response.headers["X-RateLimit-Limit"] == "100"
        denied = client.get("/probe", headers={"Authorization": "Bearer synthetic-denied", "X-Forwarded-For": "192.0.2.250", "Origin": "https://example.invalid"})
        assert denied.status_code == 429
        assert len(calls) == 120
        assert "synthetic-denied" not in calls
        assert denied.headers["X-RateLimit-Limit"] == "600"
        assert denied.headers["Retry-After"]
        assert denied.headers["Access-Control-Allow-Origin"] == "https://example.invalid"
        assert denied.headers["Cache-Control"] == "no-store, max-age=0"
        assert denied.headers["X-Request-Id"]
        # Anonymous requests still use their own existing limiter, not a bearer bucket.
        assert client.get("/probe").status_code == 200


def test_production_rate_limit_unavailable_rejects_before_token_verification(monkeypatch):
    from app.core import security
    calls = []

    async def fake_auth(request, token):
        calls.append(token)
        return None

    monkeypatch.setattr(security, "get_request_authentication", fake_auth)
    monkeypatch.setattr(settings, "ENV", "production")
    monkeypatch.setattr(settings, "TRUSTED_HOSTS", "api.synthetic.invalid")
    monkeypatch.setattr(settings, "ALLOWED_ORIGINS", "")
    monkeypatch.setattr(settings, "RATE_LIMIT_STORAGE_BACKEND", "memory")
    monkeypatch.setattr(settings, "RATE_LIMIT_REDIS_FALLBACK", True)
    app = FastAPI()
    setup_middleware(app)

    @app.get("/probe")
    async def probe():
        return {"ok": True}

    with TestClient(app, base_url="https://api.synthetic.invalid") as client:
        assert client.get("/probe", headers={"Authorization": "Bearer synthetic"}).status_code == 503
        assert calls == []



def test_admission_uses_separate_pseudonymous_redis_key_and_preserves_response_quota():
    from starlette.responses import Response
    from app.core.middleware import AuthenticationAdmissionMiddleware
    from app.core.security import get_rate_limit_key

    class FakeRedis:
        def __init__(self):
            self.keys = []
        async def eval(self, script, count, key, *args):
            self.keys.append(key)
            return [1, 119, 0]

    limiter = AuthenticationAdmissionMiddleware(lambda scope, receive, send: None,
        requests_per_minute=600, burst_size=120, storage_backend="redis",
        redis_fallback=False, production_required=True)
    fake = FakeRedis()
    limiter._redis = fake
    request = make_request("203.0.113.10")
    request.scope["headers"].append((b"authorization", b"Bearer synthetic"))
    async def next_response(_):
        return Response(headers={"X-RateLimit-Limit": "100", "X-RateLimit-Remaining": "19"})
    response = asyncio.run(limiter.dispatch(request, next_response))
    assert fake.keys == ["auth_admission:" + get_rate_limit_key(None, "203.0.113.10")]
    assert "203.0.113.10" not in fake.keys[0] and "synthetic" not in fake.keys[0]
    assert response.headers["X-RateLimit-Limit"] == "100"
    assert response.headers["X-RateLimit-Remaining"] == "19"
