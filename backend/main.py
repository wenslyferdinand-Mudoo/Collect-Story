"""
Collect Story - FastAPI Backend
Main application entry point with security layer
"""

import asyncio
import math
import time
import re
from datetime import datetime

import sentry_sdk
from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.responses import JSONResponse
from starlette.concurrency import run_in_threadpool
from contextlib import asynccontextmanager

from app.core.config import settings
from app.core.logging_config import configure_logging
from app.core.middleware import setup_middleware, request_log_route
from app.core.security import get_current_user, get_current_user_optional, require_internal_api_key
from app.api.v1.router import api_router

# Configure structlog as early as possible so every subsequent log line is
# JSON-formatted in production and human-readable in development.
configure_logging()


# ====================
# Sentry Configuration
# ====================

def _safe_code_symbol(value, pattern: str):
    if isinstance(value, str) and len(value) <= 128 and re.fullmatch(pattern, value):
        return value
    return None


def _sentry_before_send(event, hint):
    """Allow only minimal diagnostic data, never raw application/request values."""
    safe = {"platform": "python", "level": "error"}
    event_id = _safe_code_symbol(event.get("event_id"), r"[a-f0-9]{32}")
    if event_id:
        safe["event_id"] = event_id
    timestamp = event.get("timestamp")
    if type(timestamp) in (int, float) and math.isfinite(timestamp):
        safe["timestamp"] = timestamp
    elif isinstance(timestamp, str) and len(timestamp) <= 40:
        try:
            datetime.fromisoformat(timestamp.replace("Z", "+00:00"))
            safe["timestamp"] = timestamp
        except ValueError:
            pass

    if settings.ENV in {"development", "test", "staging", "production"}:
        safe["environment"] = settings.ENV
    release = _safe_code_symbol(settings.APP_VERSION, r"[0-9]+\.[0-9]+\.[0-9]+")
    if release:
        safe["release"] = release

    exception = event.get("exception")
    values = exception.get("values") if isinstance(exception, dict) else None
    sanitized = []
    if isinstance(values, list):
        for value in values[-5:]:
            if not isinstance(value, dict):
                continue
            kind = _safe_code_symbol(value.get("type"), r"[A-Za-z_][A-Za-z0-9_]*") or "Error"
            item = {"type": kind, "value": "Backend exception"}
            stacktrace = value.get("stacktrace")
            frames = stacktrace.get("frames") if isinstance(stacktrace, dict) else None
            clean_frames = []
            if isinstance(frames, list):
                for frame in frames[-30:]:
                    if not isinstance(frame, dict):
                        continue
                    # Keep code coordinates from this application, not caller
                    # values, filesystem paths, source context or frame locals.
                    module = _safe_code_symbol(frame.get("module"), r"(?:app(?:\.[A-Za-z_][A-Za-z0-9_]*)+|main)")
                    function = _safe_code_symbol(frame.get("function"), r"[A-Za-z_][A-Za-z0-9_.]*")
                    line = frame.get("lineno")
                    if module and function and type(line) is int and 0 < line < 1000000:
                        clean_frames.append({
                            "module": module,
                            "function": function,
                            "lineno": line,
                            "filename": module.replace(".", "/") + ".py",
                            "in_app": True,
                        })
            if clean_frames:
                item["stacktrace"] = {"frames": clean_frames}
            sanitized.append(item)
    if sanitized:
        safe["exception"] = {"values": sanitized}
    else:
        safe["message"] = "Backend error"

    # Discard everything not explicitly reconstructed above.
    event.clear()
    event.update(safe)
    return event


def _drop_telemetry(event, hint):
    return None


SENTRY_OPTIONS = {
    "before_send": _sentry_before_send,
    "before_breadcrumb": _drop_telemetry,
    "before_send_log": _drop_telemetry,
    "before_send_metric": _drop_telemetry,
    "before_send_check_in": _drop_telemetry,
    "default_integrations": False,
    "auto_enabling_integrations": False,
    "auto_session_tracking": False,
    "max_breadcrumbs": 0,
    "traces_sample_rate": None,
    "trace_propagation_targets": [],
    "attach_stacktrace": False,
    "max_request_body_size": "never",
    "data_collection": {
        "user_info": False,
        "cookies": {"mode": "off"},
        "http_headers": {"request": {"mode": "off"}},
        "http_bodies": [],
        "url_query_params": {"mode": "off"},
        "stack_frame_variables": False,
        "frame_context_lines": 0,
        "database_query_data": False,
        "queues": False,
        "graphql": {"document": False, "variables": False},
        "gen_ai": {"inputs": False, "outputs": False},
        "mcp": {"inputs": False, "outputs": False},
    },
}


def _configure_sentry(config) -> bool:
    """Off by default; a DSN alone is not consent to send diagnostics."""
    if not config.SENTRY_ENABLED or not config.SENTRY_DSN:
        return False
    try:
        sentry_sdk.init(dsn=config.SENTRY_DSN, **SENTRY_OPTIONS)
        return True
    except Exception:
        # Optional monitoring must never block the core API.
        return False


_SENTRY_ACTIVE = _configure_sentry(settings)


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
        headers=exc.headers,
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
    logger.error("Unhandled exception", path=request_log_route(request))
    if _SENTRY_ACTIVE:
        try:
            sentry_sdk.capture_exception(exc)
        except Exception:
            pass  # Optional telemetry may never alter the API response.

    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "error": "Internal server error",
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


_READINESS_CACHE_TTL = 30.0
_readiness_lock = asyncio.Lock()
_readiness_cached = None
_readiness_expires = 0.0


def _probe_firestore():
    """Read one dedicated non-user sentinel; its existence is not required."""
    from app.core.firebase import get_firestore_client
    client = get_firestore_client()
    try:
        client.collection("serviceHealth").document("readiness-probe").get(
            timeout=2.0, retry=None,
        )
    finally:
        client.close()


async def _probe_readiness():
    from app.core.firebase import is_firebase_initialized

    services = {}
    overall_ok = True
    if settings.is_production:
        if settings.production_http_policy is None:
            return False, {"http_policy": "invalid_configuration"}
        services["http_policy"] = "configured"
    try:
        initialized = is_firebase_initialized()
    except Exception:
        initialized = False
    services["firebase_admin"] = "initialized" if initialized else "down"
    if initialized:
        try:
            await run_in_threadpool(_probe_firestore)
            services["firestore"] = "ok"
        except Exception:
            services["firestore"] = "down"
            overall_ok = False
    else:
        services["firestore"] = "not_checked"
        overall_ok = False

    storage = settings.RATE_LIMIT_STORAGE_BACKEND
    if storage == "memory":
        services["redis"] = "not_required"
        if settings.is_production:
            services["rate_limit"] = "production_requires_shared_storage"
            overall_ok = False
        else:
            services["rate_limit"] = "memory"
    elif storage == "redis":
        client = None
        ok = False
        if settings.REDIS_URL:
            try:
                import redis.asyncio as redis_asyncio
                client = redis_asyncio.from_url(
                    settings.REDIS_URL, socket_connect_timeout=2, socket_timeout=2,
                )
                ok = bool(await asyncio.wait_for(client.ping(), timeout=3))
            except Exception:
                pass
            finally:
                if client is not None:
                    try:
                        await asyncio.wait_for(client.aclose(), timeout=1)
                    except Exception:
                        pass
        services["redis"] = "ok" if ok else "down"
        if settings.is_production and settings.RATE_LIMIT_REDIS_FALLBACK:
            services["rate_limit"] = "production_requires_fail_closed"
            overall_ok = False
        elif ok:
            services["rate_limit"] = "redis_reachable"
        elif settings.RATE_LIMIT_REDIS_FALLBACK and not settings.is_production:
            services["rate_limit"] = "memory_fallback_configured"
        else:
            services["rate_limit"] = "unavailable"
            overall_ok = False
    else:
        services["rate_limit"] = "invalid_configuration"
        overall_ok = False
    return overall_ok, services


@app.get("/health/ready", tags=["Health"])
async def readiness_check():
    """Bounded, read-only dependency probe; cached to limit readiness traffic."""
    from datetime import datetime, timezone
    global _readiness_cached, _readiness_expires
    async with _readiness_lock:
        now = time.monotonic()
        if _readiness_cached is None or now >= _readiness_expires:
            overall_ok, services = await _probe_readiness()
            _readiness_cached = {
                "status": "ready" if overall_ok else "degraded",
                "checked_at": datetime.now(timezone.utc).isoformat(),
                "environment": settings.ENV,
                "services": services,
            }
            _readiness_expires = time.monotonic() + _READINESS_CACHE_TTL
        payload = dict(_readiness_cached)
        payload["timestamp"] = datetime.now(timezone.utc).isoformat()
    if payload["status"] != "ready":
        return JSONResponse(status_code=503, content=payload)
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

async def dev_test_api_key(_api_key: str = Depends(require_internal_api_key)):
    """Authorized development key check; never echo the key."""
    return {"message": "API key valid"}


async def dev_trigger_sentry_error(_api_key: str = Depends(require_internal_api_key)):
    """Authorized development diagnostic, unavailable without opt-in."""
    if not _SENTRY_ACTIVE:
        raise HTTPException(status_code=503, detail="Diagnostics disabled")
    raise RuntimeError("Synthetic diagnostic event")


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

    app.add_api_route("/test/api-key", dev_test_api_key, methods=["GET"], tags=["Testing"])
    app.add_api_route("/sentry-debug", dev_trigger_sentry_error, methods=["GET"], tags=["Testing"])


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
        access_log=False,
        workers=1 if settings.is_development else 4,
    )
