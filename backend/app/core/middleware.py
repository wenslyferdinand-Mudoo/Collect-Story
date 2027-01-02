"""
Collect Story - FastAPI Security Middleware
Rate limiting, CORS, security headers, and request logging
"""

import time
import uuid
from collections import OrderedDict, deque
from math import ceil
from time import monotonic
from typing import Callable

from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings
from app.core.logging_config import request_id_ctx
from app.core.security import get_security_headers, get_rate_limit_key


# ====================
# Request ID Middleware
# ====================

class RequestIdMiddleware(BaseHTTPMiddleware):
    """
    Generate (or accept from upstream) a unique request id and propagate it
    via a contextvar so all log lines and the response header carry it.

    Header:
        Incoming  X-Request-Id  → reused if present (LB / proxy correlation).
        Outgoing  X-Request-Id  → always set.
    """

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        rid = request.headers.get("X-Request-Id") or uuid.uuid4().hex
        token = request_id_ctx.set(rid)
        request.state.request_id = rid
        try:
            response = await call_next(request)
        finally:
            request_id_ctx.reset(token)
        response.headers["X-Request-Id"] = rid
        return response


# ====================
# Security Headers Middleware
# ====================

class SecurityHeadersMiddleware(BaseHTTPMiddleware):
    """Add security headers to all responses"""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        response = await call_next(request)

        # Add security headers
        headers = get_security_headers()
        for header, value in headers.items():
            response.headers[header] = value

        return response


# ====================
# Rate Limiting Middleware
# ====================

class RateLimitMiddleware(BaseHTTPMiddleware):
    """Bounded per-process, per-client sliding window (not a distributed quota)."""

    def __init__(
        self, app: FastAPI, requests_per_minute: int = 100, burst_size: int = 20,
        max_clients: int = 4096,
    ):
        super().__init__(app)
        if requests_per_minute < 1 or max_clients < 1:
            raise ValueError("Rate limit and client capacity must be positive")
        self.requests_per_minute = requests_per_minute
        self.burst_size = burst_size  # Existing configuration retained; window semantics unchanged.
        self.max_clients = max_clients
        # Ordered by the most recent admitted request. Expired idle keys can be
        # removed from the front without scanning the entire client map.
        self.requests: OrderedDict[str, deque[float]] = OrderedDict()

    def _reject(self, retry_after: int) -> Response:
        return JSONResponse(
            status_code=429,
            content={"error": "Rate limit exceeded. Please try again later.", "status_code": 429},
            headers={
                "Retry-After": str(max(1, min(60, retry_after))),
                "X-RateLimit-Limit": str(self.requests_per_minute),
                "X-RateLimit-Remaining": "0",
            },
        )

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        if request.url.path in {
            "/health", "/health/ready", "/health/auth", "/docs", "/redoc", "/openapi.json",
        }:
            return await call_next(request)

        # ASGI server owns the trusted proxy policy. Raw X-Forwarded-For is
        # client-controlled and must never select an independent rate bucket.
        client_ip = request.client.host if request.client else "unknown"
        key = get_rate_limit_key(ip=client_ip)
        current_time = monotonic()
        window_start = current_time - 60

        while self.requests:
            oldest_key, oldest_timestamps = next(iter(self.requests.items()))
            if oldest_timestamps[-1] > window_start:
                break
            del self.requests[oldest_key]

        timestamps = self.requests.get(key)
        if timestamps is None:
            if len(self.requests) >= self.max_clients:
                # Fail closed rather than evict active buckets and permit bypass.
                oldest = next(iter(self.requests.values()))
                return self._reject(ceil(oldest[-1] + 60 - current_time))
            timestamps = deque()
            self.requests[key] = timestamps

        while timestamps and timestamps[0] <= window_start:
            timestamps.popleft()
        if len(timestamps) >= self.requests_per_minute:
            return self._reject(ceil(timestamps[0] + 60 - current_time))

        timestamps.append(current_time)
        self.requests.move_to_end(key)
        remaining = self.requests_per_minute - len(timestamps)

        response = await call_next(request)
        response.headers["X-RateLimit-Limit"] = str(self.requests_per_minute)
        response.headers["X-RateLimit-Remaining"] = str(remaining)
        return response


# ====================
# Request Logging Middleware
# ====================

class RequestLoggingMiddleware(BaseHTTPMiddleware):
    """Log all requests with timing and metadata"""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        start_time = time.time()

        # Log request
        import structlog
        logger = structlog.get_logger("http")

        # Use the same ASGI-resolved client identity as the rate limiter.
        client_ip = request.client.host if request.client else "unknown"
        user_agent = request.headers.get("User-Agent", "Unknown")

        try:
            response = await call_next(request)
            process_time = time.time() - start_time

            # Log successful request
            logger.info(
                "Request completed",
                method=request.method,
                path=request.url.path,
                status_code=response.status_code,
                duration_ms=round(process_time * 1000, 2),
                client_ip=client_ip,
                user_agent=user_agent,
            )

            # Add timing header
            response.headers["X-Process-Time"] = str(round(process_time, 3))
            return response

        except Exception as e:
            process_time = time.time() - start_time
            logger.error(
                "Request failed",
                method=request.method,
                path=request.url.path,
                error=str(e),
                duration_ms=round(process_time * 1000, 2),
                client_ip=client_ip,
            )
            raise


# ====================
# User Context Middleware
# ====================

class UserContextMiddleware(BaseHTTPMiddleware):
    """Extract and attach user context to request state"""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        # Try to extract user from token
        auth_header = request.headers.get("Authorization")
        if auth_header and auth_header.startswith("Bearer "):
            token = auth_header.replace("Bearer ", "")

            # Try Firebase token first
            from app.core.firebase import verify_firebase_token
            firebase_user = await verify_firebase_token(token)

            if firebase_user:
                request.state.user_id = firebase_user["uid"]
                request.state.user_email = firebase_user.get("email")
                request.state.auth_provider = "firebase"
            else:
                # Try JWT
                from app.core.security import decode_token
                payload = decode_token(token)
                if payload:
                    request.state.user_id = payload.get("sub")
                    request.state.user_email = payload.get("email")
                    request.state.auth_provider = "jwt"

        return await call_next(request)


# ====================
# Setup All Middleware
# ====================

def setup_middleware(app: FastAPI):
    """Configure all middleware for the application.

    Middleware are applied in reverse registration order, so the *last*
    `add_middleware(...)` call is the outermost layer. We register the
    `RequestIdMiddleware` last so every other middleware (logging, rate
    limit, etc.) sees the contextvar populated.
    """

    # Context and logger stay inside the rate limit: rejected clients do not
    # trigger Firebase token verification or endpoint work.
    app.add_middleware(UserContextMiddleware)
    app.add_middleware(RequestLoggingMiddleware)
    app.add_middleware(
        RateLimitMiddleware,
        requests_per_minute=settings.RATE_LIMIT_REQUESTS_PER_MINUTE,
        burst_size=settings.RATE_LIMIT_BURST_SIZE,
    )
    # CORS wraps the limiter so an allowed browser origin can read a 429.
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"],
        allow_headers=["*"],
        expose_headers=[
            "X-RateLimit-Limit",
            "X-RateLimit-Remaining",
            "X-Process-Time",
            "X-Request-Id",
        ],
    )

    # Trusted Host. In production we only allow requests addressed to known
    # hostnames so attackers can't probe with arbitrary `Host:` headers.
    if settings.is_production:
        app.add_middleware(
            TrustedHostMiddleware,
            allowed_hosts=[
                "collectstory.app",
                "*.collectstory.app",
            ],
        )
    else:
        app.add_middleware(
            TrustedHostMiddleware,
            allowed_hosts=[
                "localhost",
                "127.0.0.1",
                "10.0.2.2",
                "*.collectstory.app",
                "*",
            ],
        )

    app.add_middleware(SecurityHeadersMiddleware)
    # MUST stay outermost so request_id is set before other middleware.
    app.add_middleware(RequestIdMiddleware)
