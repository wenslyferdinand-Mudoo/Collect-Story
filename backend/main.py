"""
Collect Story - FastAPI Backend
Main application entry point with security layer
"""

import sentry_sdk
from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.responses import JSONResponse
from contextlib import asynccontextmanager

from app.core.config import settings
from app.core.middleware import setup_middleware
from app.core.security import get_current_user, get_current_user_optional, require_internal_api_key
from app.api.v1.router import api_router


# ====================
# Sentry Configuration
# ====================

if settings.SENTRY_DSN:
    sentry_sdk.init(
        dsn=settings.SENTRY_DSN,
        environment=settings.ENV,
        send_default_pii=True,
        traces_sample_rate=1.0 if settings.is_development else 0.1,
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
    """Health check endpoint"""
    return {
        "status": "healthy",
        "timestamp": "2024-01-01T00:00:00Z",  # Will use actual time
        "version": settings.APP_VERSION,
    }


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
# Test Endpoints
# ====================

@app.get("/test/auth", tags=["Testing"])
async def test_authentication(current_user: dict = Depends(get_current_user)):
    """Test endpoint to verify authentication is working"""
    return {
        "message": "Authentication successful",
        "user": {
            "id": current_user.get("id"),
            "email": current_user.get("email"),
            "auth_provider": current_user.get("auth_provider"),
        }
    }


@app.get("/test/api-key", tags=["Testing"])
async def test_api_key(api_key: str = Depends(require_internal_api_key)):
    """Test endpoint to verify internal API key"""
    return {
        "message": "API key valid",
        "key_preview": f"{api_key[:8]}...",
    }


@app.get("/sentry-debug", tags=["Testing"])
async def trigger_sentry_error():
    """Intentionally raises an error to verify Sentry error capture"""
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
