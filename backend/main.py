"""
Collect Story - FastAPI Backend
Main application entry point with security layer
"""

import sentry_sdk
from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.responses import JSONResponse
from contextlib import asynccontextmanager

from app.core.config import settings
from app.core.logging_config import configure_logging
from app.core.middleware import setup_middleware
from app.core.security import get_current_user, get_current_user_optional, require_internal_api_key
from app.api.v1.router import api_router

# Configure structlog as early as possible so every subsequent log line is
# JSON-formatted in production and human-readable in development.
configure_logging()


# ====================
# Sentry Configuration
# ====================

_SENTRY_SENSITIVE_FIELDS = {
    "authorization",
    "proxy-authorization",
    "cookie",
    "set-cookie",
    "x-api-key",
    "api-key",
    "x-auth-token",
    "x-access-token",
    "access-token",
    "x-csrf-token",
    "x-xsrf-token",
    "forwarded",
    "x-forwarded-for",
    "x-real-ip",
    "x-client-ip",
    "cf-connecting-ip",
    "true-client-ip",
    "fastly-client-ip",
    "x-cluster-client-ip",
    "remote-addr",
    "client-ip",
}


def _is_sensitive_sentry_field(name):
    normalized = str(name).strip().lower().replace("_", "-")
    if normalized.startswith("http-"):
        normalized = normalized[5:]
    return (
        normalized in _SENTRY_SENSITIVE_FIELDS
        or "token" in normalized
        or "secret" in normalized
        or "api-key" in normalized
        or "authorization" in normalized
        or "cookie" in normalized
    )


def _sentry_before_send(event, hint):
    """Remove credentials, request bodies and client IP data before Sentry ingestion."""
    request = event.get("request")
    if isinstance(request, dict):
        for field in ("data", "body", "cookies", "remote_addr", "client_ip", "ip_address"):
            request.pop(field, None)

        for field in ("headers", "env"):
            values = request.get(field)
            if isinstance(values, dict):
                request[field] = {
                    key: value
                    for key, value in values.items()
                    if not _is_sensitive_sentry_field(key)
                }
            elif isinstance(values, list):
                request[field] = [
                    item
                    for item in values
                    if not (
                        isinstance(item, (list, tuple))
                        and item
                        and _is_sensitive_sentry_field(item[0])
                    )
                ]

    user = event.get("user")
    if isinstance(user, dict):
        user.pop("ip_address", None)

    event.pop("ip_address", None)
    contexts = event.get("contexts")
    if isinstance(contexts, dict):
        client = contexts.get("client")
        if isinstance(client, dict):
            client.pop("ip_address", None)

    return event


SENTRY_OPTIONS = {
    "send_default_pii": False,
    "before_send": _sentry_before_send,
}

if settings.SENTRY_DSN:
    sentry_sdk.init(
        dsn=settings.SENTRY_DSN,
        environment=settings.ENV,
        traces_sample_rate=1.0 if settings.is_development else 0.1,
        **SENTRY_OPTIONS,
    )


# ====================
# Lifespan Events
# ====================

@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan events"""
    # Startup
    from app.core.firebase import initialize_firebase
    initialize_firebase()

    yield

    # Shutdown
    # Cleanup code if needed


# ====================
# Create FastAPI App
# ====================

app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description="SaaS backend for Collect Story - Gamified collection tracking app",
    docs_url="/docs" if settings.is_development else None,
    redoc_url="/redoc" if settings.is_development else None,
    openapi_url="/openapi.json" if settings.is_development else None,
    lifespan=lifespan,
)

# Setup middleware
setup_middleware(app)


# ====================
# Exception Handlers
# ====================

@app.exception_handler(HTTPException)
async def http_exception_handler(request, exc):
    """Custom HTTP exception handler"""
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "error": exc.detail,
            "status_code": exc.status_code,
        },
    )


@app.exception_handler(Exception)
async def general_exception_handler(request, exc):
    """General exception handler"""
    import structlog
    logger = structlog.get_logger()
    logger.error("Unhandled exception", error=str(exc), path=request.url.path)

    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "error": "Internal server error" if settings.is_production else str(exc),
            "status_code": 500,
        },
    )


# ====================
# Root Endpoints
# ====================

@app.get("/", tags=["Health"])
async def root():
    """Root endpoint"""
    return {
        "name": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "environment": settings.ENV,
        "docs": "/docs" if settings.is_development else None,
    }


@app.get("/health", tags=["Health"])
async def health_check():
    """Lightweight liveness probe. Used by load balancers and uptime monitors."""
    from datetime import datetime, timezone
    return {
        "status": "healthy",
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "version": settings.APP_VERSION,
        "environment": settings.ENV,
    }


@app.get("/health/ready", tags=["Health"])
async def readiness_check():
    """
    Deep readiness probe — verifies the backend can talk to its dependencies
    (Firebase Admin, optionally Redis/DB). Returns 503 if any required
    component is down so orchestrators (k8s, ECS) stop routing traffic.
    """
    from datetime import datetime, timezone

    services: dict = {}
    overall_ok = True

    # Firebase Admin SDK
    try:
        from app.core.firebase import is_firebase_initialized
        services["firebase"] = "ok" if is_firebase_initialized() else "down"
        if services["firebase"] != "ok":
            overall_ok = False
    except Exception as e:  # pragma: no cover
        services["firebase"] = f"error: {type(e).__name__}"
        overall_ok = False

    # Redis (optional — only fail readiness if REDIS_URL is set & we can't ping)
    if settings.REDIS_URL:
        try:
            import redis.asyncio as redis_asyncio
            client = redis_asyncio.from_url(settings.REDIS_URL,
                                            socket_connect_timeout=2)
            pong = await client.ping()
            services["redis"] = "ok" if pong else "down"
            await client.close()
        except Exception as e:
            services["redis"] = f"unavailable: {type(e).__name__}"
            # Redis is not strictly required for readiness in dev.
            if settings.is_production:
                overall_ok = False

    payload = {
        "status": "ready" if overall_ok else "degraded",
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "environment": settings.ENV,
        "services": services,
    }
    if not overall_ok:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content=payload,
        )
    return payload


@app.get("/health/auth", tags=["Health"])
async def auth_health_check(current_user: dict = Depends(get_current_user_optional)):
    """Authenticated health check - validates JWT/Firebase token"""
    return {
        "status": "healthy",
        "authenticated": current_user is not None,
        "user_id": current_user.get("id") if current_user else None,
    }


# ====================
# API Routes
# ====================

# Include all API routes
app.include_router(api_router, prefix="/api/v1")


# ====================
# Test / debug endpoints — REGISTERED ONLY IN DEVELOPMENT
# ====================
# Apple/Play store reviewers and prod traffic must NEVER see these. We mount
# them conditionally instead of using runtime guards so they don't even appear
# in OpenAPI in production.

if settings.is_development:

    @app.get("/test/auth", tags=["Testing"])
    async def test_authentication(current_user: dict = Depends(get_current_user)):
        """Test endpoint to verify authentication is working (dev only)."""
        return {
            "message": "Authentication successful",
            "user": {
                "id": current_user.get("id"),
                "email": current_user.get("email"),
                "auth_provider": current_user.get("auth_provider"),
            },
        }

    @app.get("/test/api-key", tags=["Testing"])
    async def test_api_key(api_key: str = Depends(require_internal_api_key)):
        """Test endpoint to verify internal API key (dev only)."""
        return {
            "message": "API key valid",
            "key_preview": f"{api_key[:8]}...",
        }

    @app.get("/sentry-debug", tags=["Testing"])
    async def trigger_sentry_error():
        """Intentionally raises to verify Sentry error capture (dev only)."""
        _ = 1 / 0


# ====================
# Run Server
# ====================

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "main:app",
        host=settings.APP_HOST,
        port=settings.APP_PORT,
        reload=settings.is_development,
        workers=1 if settings.is_development else 4,
    )
