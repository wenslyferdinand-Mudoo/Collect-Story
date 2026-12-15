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
    from app.core import middleware as module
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
