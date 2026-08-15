"""
Collect Story - FastAPI Security Middleware
Rate limiting, CORS, security headers, and request logging
"""

import time
import uuid
from typing import Callable, Dict, List, Optional

from fastapi import FastAPI, HTTPException, Request, Response, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings
from app.core.logging_config import request_id_ctx
from app.core.redis_client import get_redis_client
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
    """Redis-backed sliding-window rate limiting middleware.

    Uses Redis sorted sets to track requests per client over the last 60
    seconds. Falls back to an in-memory dict if Redis is unavailable.
    """

    def __init__(self, app: FastAPI, requests_per_minute: int = 100, burst_size: int = 20):
        super().__init__(app)
        self.requests_per_minute = requests_per_minute
        self.burst_size = burst_size
        self.client = get_redis_client()
        self.requests: Dict[str, List[float]] = {}

    async def _in_memory_dispatch(
        self,
        request: Request,
        call_next: Callable,
        key: str,
        current_time: float,
    ) -> Response:
        """Fallback in-memory sliding-window rate limiting."""
        window_start = current_time - 60
        requests = self.requests.get(key, [])
        requests = [t for t in requests if t > window_start]

        if len(requests) >= self.requests_per_minute:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Rate limit exceeded. Please try again later.",
                headers={"Retry-After": "60"},
            )

        requests.append(current_time)
        self.requests[key] = requests

        response = await call_next(request)
        response.headers["X-RateLimit-Limit"] = str(self.requests_per_minute)
        response.headers["X-RateLimit-Remaining"] = str(
            max(0, self.requests_per_minute - len(requests))
        )
        return response

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        # Skip rate limiting for health and docs (and the new readiness probe).
        if request.url.path in {
            "/health",
            "/health/ready",
            "/health/auth",
            "/docs",
            "/redoc",
            "/openapi.json",
        }:
            return await call_next(request)

        # Get client identifier — `request.client` can be None in some proxy
        # configurations, so guard against AttributeError.
        forwarded = request.headers.get("X-Forwarded-For")
        client_ip = (
            forwarded.split(",")[0].strip()
            if forwarded
            else (request.client.host if request.client else "unknown")
        )
        user_id = getattr(request.state, "user_id", None)
        key = get_rate_limit_key(user_id, client_ip)
        current_time = time.time()

        if self.client is None:
            return await self._in_memory_dispatch(request, call_next, key, current_time)

        window_key = f"rate_limit:{key}"
        try:
            # Remove stale entries and count the current window.
            pipeline = self.client.pipeline()
            pipeline.zremrangebyscore(window_key, 0, current_time - 60)
            pipeline.zcard(window_key)
            _, count = await pipeline.execute()

            if count >= self.requests_per_minute:
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Rate limit exceeded. Please try again later.",
                    headers={"Retry-After": "60"},
                )

            # Record the current request and set the key TTL.
            await self.client.zadd(
                window_key,
                {str(current_time): current_time},
            )
            await self.client.expire(window_key, 60)

            response = await call_next(request)
            response.headers["X-RateLimit-Limit"] = str(self.requests_per_minute)
            response.headers["X-RateLimit-Remaining"] = str(
                max(0, self.requests_per_minute - count - 1)
            )
            return response
        except HTTPException:
            raise
        except Exception:
            # Fallback to in-memory if Redis is misbehaving.
            return await self._in_memory_dispatch(request, call_next, key, current_time)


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

        # Get request details (resilient to None request.client / proxy chains).
        forwarded = request.headers.get("X-Forwarded-For")
        client_ip = (
            forwarded.split(",")[0].strip()
            if forwarded
            else (request.client.host if request.client else "unknown")
        )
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

    # CORS - Must be first to register, but it ends up inside the middleware
    # stack; that is the correct position for preflight handling.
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

    # Custom middleware (added inside-out; outermost is registered last).
    app.add_middleware(SecurityHeadersMiddleware)
    app.add_middleware(UserContextMiddleware)
    app.add_middleware(RequestLoggingMiddleware)
    app.add_middleware(
        RateLimitMiddleware,
        requests_per_minute=settings.RATE_LIMIT_REQUESTS_PER_MINUTE,
        burst_size=settings.RATE_LIMIT_BURST_SIZE,
    )
    # MUST stay outermost so request_id is set before any other middleware
    # tries to log.
    app.add_middleware(RequestIdMiddleware)
