"""FastAPI middleware: trusted proxy handling, token-bucket rate limiting and security headers."""
import asyncio
import ipaddress
import logging
import time
import uuid
from collections import OrderedDict
from math import ceil
from typing import Callable, Dict, List, Optional, Tuple

from fastapi import FastAPI, HTTPException, Request, Response, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings
from app.core.logging_config import request_id_ctx
from app.core.security import get_security_headers, get_rate_limit_key

logger = logging.getLogger(__name__)

_TOKEN_BUCKET_LUA = """
local values = redis.call('HMGET', KEYS[1], 'tokens', 'updated')
local capacity = tonumber(ARGV[1])
local refill_rate = tonumber(ARGV[2])
local parts = redis.call('TIME')
local now = tonumber(parts[1]) + tonumber(parts[2]) / 1000000
local tokens = tonumber(values[1])
local updated = tonumber(values[2])
if tokens == nil then
  tokens = capacity
  updated = now
else
  tokens = math.min(capacity, tokens + math.max(0, now - updated) * refill_rate)
end
local allowed = 0
if tokens >= 1 then
  tokens = tokens - 1
  allowed = 1
end
redis.call('HSET', KEYS[1], 'tokens', tokens, 'updated', now)
redis.call('PEXPIRE', KEYS[1], tonumber(ARGV[3]))
local retry_after = 0
if allowed == 0 then retry_after = math.ceil((1 - tokens) / refill_rate) end
return {allowed, tokens, retry_after}
"""


def _is_trusted_proxy(remote_addr: Optional[str], trusted_proxy_ips: List[str]) -> bool:
    if not remote_addr:
        return False
    try:
        address = ipaddress.ip_address(remote_addr)
        return any(address in ipaddress.ip_network(value, strict=False) for value in trusted_proxy_ips)
    except ValueError:
        return False


def get_client_ip(request: Request, trust_proxy_headers: bool = False,
                  trusted_proxy_ips: Optional[List[str]] = None) -> str:
    """Use X-Forwarded-For only when enabled and sent by an explicitly trusted peer."""
    peer = request.client.host if request.client else None
    trusted = trusted_proxy_ips or []
    forwarded = request.headers.get("X-Forwarded-For")
    if not (trust_proxy_headers and _is_trusted_proxy(peer, trusted) and forwarded):
        return peer or "unknown"
    try:
        chain = [str(ipaddress.ip_address(part.strip())) for part in forwarded.split(",")]
    except ValueError:
        return peer or "unknown"
    for address in reversed(chain):
        if not _is_trusted_proxy(address, trusted):
            return address
    return chain[0] if chain else (peer or "unknown")


class RequestIdMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        request_id = uuid.uuid4().hex  # Never echo arbitrary caller-controlled log content.
        token = request_id_ctx.set(request_id)
        request.state.request_id = request_id
        try:
            response = await call_next(request)
        finally:
            request_id_ctx.reset(token)
        response.headers["X-Request-Id"] = request_id
        return response


class SecurityHeadersMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        response = await call_next(request)
        for header, value in get_security_headers().items():
            response.headers[header] = value
        return response


class RateLimitMiddleware(BaseHTTPMiddleware):
    """Atomic Redis token bucket, with a configurable in-process fallback."""

    admission_only = False

    def __init__(self, app, requests_per_minute: int = 100, burst_size: int = 20,
                 storage_backend: str = "redis", redis_url: Optional[str] = None,
                 redis_fallback: bool = True, trust_proxy_headers: bool = False,
                 trusted_proxy_ips: Optional[List[str]] = None, max_clients: int = 4096,
                 production_required: bool = False):
        super().__init__(app)
        if requests_per_minute < 1 or burst_size < 1 or max_clients < 1:
            raise ValueError("Rate limit and burst size must be positive")
        if storage_backend not in {"redis", "memory"}:
            raise ValueError("storage_backend must be 'redis' or 'memory'")
        self.requests_per_minute = requests_per_minute
        self.burst_size = burst_size
        self.refill_rate = requests_per_minute / 60.0
        self.storage_backend = storage_backend
        self.redis_fallback = redis_fallback and not production_required
        self._production_invalid = production_required and (
            storage_backend != "redis" or redis_fallback
        )
        self._redis_url = redis_url or "redis://localhost:6379/0"
        self._redis_retry_at = 0.0
        self._redis_retry_lock = asyncio.Lock()
        self.trust_proxy_headers = trust_proxy_headers
        self.trusted_proxy_ips = trusted_proxy_ips or []
        self.max_clients = max_clients
        self._buckets: Dict[str, Tuple[float, float]] = OrderedDict()
        self._redis = None
        self._redis_failed = False
        if storage_backend == "redis" and not self._production_invalid:
            try:
                self._redis = self._create_redis()
            except Exception:
                self._record_redis_failure()

    def _create_redis(self):
        from redis.asyncio import Redis
        return Redis.from_url(
            self._redis_url, decode_responses=False,
            socket_connect_timeout=1, socket_timeout=1,
        )

    def _record_redis_failure(self):
        if not self._redis_failed:
            logger.error("Redis rate-limit storage unavailable")
        self._redis_failed = True
        self._redis_retry_at = time.monotonic() + 30.0

    def _fallback(self, key: str) -> Tuple[bool, int, int]:
        if not self.redis_fallback:
            raise HTTPException(status_code=503, detail="Rate limiting service unavailable")
        return self._consume_memory(key)

    async def _eval_redis(self, key: str) -> Tuple[bool, int, int]:
        ttl_ms = max(60000, int(self.burst_size / self.refill_rate * 2000))
        result = await asyncio.wait_for(self._redis.eval(
            _TOKEN_BUCKET_LUA, 1, key, self.burst_size, self.refill_rate, ttl_ms,
        ), timeout=2.0)
        allowed, remaining, retry_after = int(result[0]), int(float(result[1])), int(result[2])
        if allowed not in (0, 1) or not 0 <= remaining <= self.burst_size or retry_after < 0:
            raise ValueError("Invalid rate limiter response")
        return bool(allowed), remaining, retry_after

    def _consume_memory(self, key: str, now: Optional[float] = None) -> Tuple[bool, int, int]:
        current = now if now is not None else time.monotonic()
        expiry = self.burst_size / self.refill_rate
        while self._buckets:
            oldest_key, (_, oldest_seen) = next(iter(self._buckets.items()))
            if current - oldest_seen < expiry:
                break
            del self._buckets[oldest_key]
        if key not in self._buckets and len(self._buckets) >= self.max_clients:
            # Never evict a live quota bucket to make room for a new identity.
            oldest_seen = next(iter(self._buckets.values()))[1]
            return False, 0, max(1, ceil(expiry - (current - oldest_seen)))
        tokens, updated = self._buckets.get(key, (float(self.burst_size), current))
        tokens = min(float(self.burst_size), tokens + max(0.0, current - updated) * self.refill_rate)
        allowed = tokens >= 1.0 - 1e-9
        if allowed:
            tokens = max(0.0, tokens - 1.0)
        self._buckets[key] = (tokens, current)
        # Reinsert to preserve insertion order without depending on a Dict-only type.
        self._buckets[key] = self._buckets.pop(key)
        retry = 0 if allowed else max(1, ceil(round((1.0 - tokens) / self.refill_rate, 9)))
        return allowed, int(tokens), retry

    async def _consume(self, key: str) -> Tuple[bool, int, int]:
        if self._production_invalid:
            raise HTTPException(status_code=503, detail="Rate limiting configuration unavailable")
        if self.storage_backend == "memory":
            return self._consume_memory(key)
        if self._redis_failed:
            if time.monotonic() < self._redis_retry_at:
                return self._fallback(key)
            # One request probes recovery; concurrent requests never storm Redis.
            if self._redis_retry_lock.locked():
                return self._fallback(key)
            async with self._redis_retry_lock:
                if self._redis_failed:
                    if time.monotonic() < self._redis_retry_at:
                        return self._fallback(key)
                    try:
                        if self._redis is None:
                            self._redis = self._create_redis()
                        result = await self._eval_redis(key)
                        self._redis_failed = False
                        self._redis_retry_at = 0.0
                        return result
                    except Exception:
                        self._record_redis_failure()
                        return self._fallback(key)
        try:
            return await self._eval_redis(key)
        except Exception:
            self._record_redis_failure()
            return self._fallback(key)

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        if request.url.path in {"/health", "/health/ready", "/docs", "/redoc", "/openapi.json"}:
            return await call_next(request)
        client_ip = get_client_ip(request, self.trust_proxy_headers, self.trusted_proxy_ips)
        if self.admission_only:
            scheme, _, token = request.headers.get("Authorization", "").partition(" ")
            if scheme.lower() != "bearer" or not token:
                return await call_next(request)
            # A distinct pseudonymous IP bucket, never an unverified token or
            # UID. The ordinary account/IP quota still runs after verification.
            key = "auth_admission:" + get_rate_limit_key(None, client_ip)
        else:
            user_id = getattr(request.state, "user_id", None)
            key = get_rate_limit_key(user_id, client_ip)
        try:
            allowed, remaining, retry_after = await self._consume(key)
        except HTTPException as exc:
            return JSONResponse(
                status_code=exc.status_code,
                content={"detail": exc.detail, "error": exc.detail, "status_code": exc.status_code},
                headers=exc.headers,
            )
        if not allowed:
            return JSONResponse(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                content={
                    "detail": "Rate limit exceeded. Please try again later.",
                    "error": "Rate limit exceeded. Please try again later.", "status_code": 429,
                },
                headers={
                    "Retry-After": str(retry_after), "X-RateLimit-Limit": str(self.requests_per_minute),
                    "X-RateLimit-Burst": str(self.burst_size), "X-RateLimit-Remaining": str(remaining),
                },
            )
        response = await call_next(request)
        if not self.admission_only:
            response.headers["X-RateLimit-Limit"] = str(self.requests_per_minute)
            response.headers["X-RateLimit-Burst"] = str(self.burst_size)
            response.headers["X-RateLimit-Remaining"] = str(remaining)
        return response


class AuthenticationAdmissionMiddleware(RateLimitMiddleware):
    """Bound bearer verification work before attempting authenticated identity."""

    admission_only = True


def request_log_route(request: Request) -> str:
    """Log only the matched route template, never the caller's URL."""
    route = request.scope.get("route")
    template = getattr(route, "path", None)
    return template if isinstance(template, str) else "unmatched"


def request_log_method(request: Request) -> str:
    return request.method if request.method in {
        "GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS",
    } else "OTHER"


class RequestLoggingMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        started = time.time()
        import structlog
        logger_http = structlog.get_logger("http")
        try:
            response = await call_next(request)
            elapsed = time.time() - started
            logger_http.info(
                "Request completed", method=request_log_method(request), path=request_log_route(request),
                status_code=response.status_code, duration_ms=round(elapsed * 1000, 2),
            )
            response.headers["X-Process-Time"] = str(round(elapsed, 3))
            return response
        except Exception:
            logger_http.error(
                "Request failed", method=request_log_method(request), path=request_log_route(request),
                duration_ms=round((time.time() - started) * 1000, 2),
            )
            raise


class UserContextMiddleware(BaseHTTPMiddleware):
    """Populate the authenticated user context before rate limiting executes."""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        # Public infrastructure probes must not trigger expensive token checks
        # from arbitrary Authorization headers.
        if request.url.path in {"/health", "/health/ready", "/docs", "/redoc", "/openapi.json"}:
            return await call_next(request)
        auth_header = request.headers.get("Authorization")
        if auth_header:
            scheme, _, token = auth_header.partition(" ")
            if scheme.lower() == "bearer" and token:
                from app.core.security import get_request_authentication
                try:
                    user = await get_request_authentication(request, token)
                except HTTPException:
                    # Protected dependencies propagate the cached, controlled
                    # authentication outage; no unverified user quota is chosen.
                    user = None
                if user:
                    request.state.user_id = user["id"]
                    request.state.auth_provider = user["auth_provider"]
        return await call_next(request)


def setup_middleware(app: FastAPI):
    """Register middleware in reverse execution order (Starlette semantics)."""
    # Last registered executes first. UserContext must wrap RateLimit.
    app.add_middleware(
        RateLimitMiddleware,
        requests_per_minute=settings.RATE_LIMIT_REQUESTS_PER_MINUTE,
        burst_size=settings.RATE_LIMIT_BURST_SIZE,
        storage_backend=settings.RATE_LIMIT_STORAGE_BACKEND,
        redis_url=settings.REDIS_URL,
        redis_fallback=settings.RATE_LIMIT_REDIS_FALLBACK,
        trust_proxy_headers=settings.TRUST_PROXY_HEADERS,
        trusted_proxy_ips=settings.trusted_proxy_ips,
        production_required=settings.is_production,
    )
    app.add_middleware(RequestLoggingMiddleware)
    app.add_middleware(UserContextMiddleware)
    # A higher, separate IP allowance wraps all bearer verification; successful
    # requests keep the ordinary post-authentication user quota headers.
    app.add_middleware(
        AuthenticationAdmissionMiddleware,
        requests_per_minute=settings.AUTH_ADMISSION_REQUESTS_PER_MINUTE,
        burst_size=settings.AUTH_ADMISSION_BURST_SIZE,
        storage_backend=settings.RATE_LIMIT_STORAGE_BACKEND,
        redis_url=settings.REDIS_URL,
        redis_fallback=settings.RATE_LIMIT_REDIS_FALLBACK,
        trust_proxy_headers=settings.TRUST_PROXY_HEADERS,
        trusted_proxy_ips=settings.trusted_proxy_ips,
        production_required=settings.is_production,
    )
    # CORS must wrap quota failures; host validation remains outside CORS.
    # Production is closed until its exact hosts/origins have been configured.
    hosts, origins = (settings.production_http_policy or ([], [])) if settings.is_production else (
        ["*"], settings.cors_origins,
    )
    app.add_middleware(
        CORSMiddleware, allow_origins=origins, allow_credentials=not settings.is_production,
        allow_methods=["GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"],
        allow_headers=["*"],
        expose_headers=["X-RateLimit-Limit", "X-RateLimit-Burst", "X-RateLimit-Remaining",
                        "X-Process-Time", "X-Request-Id", "X-History-Has-More", "X-History-Next-Cursor"],
    )
    app.add_middleware(TrustedHostMiddleware, allowed_hosts=hosts, www_redirect=False)

    app.add_middleware(SecurityHeadersMiddleware)
    app.add_middleware(RequestIdMiddleware)
