"""
Collect Story - FastAPI Security Middleware
Rate limiting, CORS, security headers, and request logging
"""

import time
from typing import Callable, Optional

from fastapi import FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import settings
from app.core.security import get_security_headers, get_rate_limit_key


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
    """Simple in-memory rate limiting middleware"""
    
    def __init__(self, app: FastAPI, requests_per_minute: int = 100, burst_size: int = 20):
        super().__init__(app)
        self.requests_per_minute = requests_per_minute
        self.burst_size = burst_size
        self.requests = {}  # In-memory storage (use Redis in production)
    
    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        # Skip rate limiting for health checks
        if request.url.path in ["/health", "/docs", "/openapi.json"]:
            return await call_next(request)
        
        # Get client identifier
        client_ip = request.headers.get("X-Forwarded-For", request.client.host)
        user_id = getattr(request.state, "user_id", None)
        key = get_rate_limit_key(user_id, client_ip)
        
        # Check rate limit (simplified - use Redis in production)
        current_time = time.time()
        window_start = current_time - 60  # 1 minute window
        
        # Clean old requests
        if key in self.requests:
            self.requests[key] = [t for t in self.requests[key] if t > window_start]
        else:
            self.requests[key] = []
        
        # Check limit
        if len(self.requests[key]) >= self.requests_per_minute:
            from fastapi import HTTPException, status
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Rate limit exceeded. Please try again later.",
                headers={"Retry-After": "60"}
            )
        
        # Record request
        self.requests[key].append(current_time)
        
        # Add rate limit headers
        response = await call_next(request)
        response.headers["X-RateLimit-Limit"] = str(self.requests_per_minute)
        response.headers["X-RateLimit-Remaining"] = str(
            max(0, self.requests_per_minute - len(self.requests[key]))
        )
        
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
        logger = structlog.get_logger()
        
        # Get request details
        client_ip = request.headers.get("X-Forwarded-For", request.client.host)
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
    """Configure all middleware for the application"""
    
    # CORS - Must be first
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "DELETE", "PATCH", "OPTIONS"],
        allow_headers=["*"],
        expose_headers=["X-RateLimit-Limit", "X-RateLimit-Remaining", "X-Process-Time"],
    )
    
    # Trusted Host
    app.add_middleware(
        TrustedHostMiddleware,
        allowed_hosts=["*.collectstory.app", "localhost", "127.0.0.1", "*"] if settings.is_development else ["*.collectstory.app"]
    )
    
    # Custom middleware
    app.add_middleware(SecurityHeadersMiddleware)
    app.add_middleware(UserContextMiddleware)
    app.add_middleware(RequestLoggingMiddleware)
    app.add_middleware(
        RateLimitMiddleware,
        requests_per_minute=settings.RATE_LIMIT_REQUESTS_PER_MINUTE,
        burst_size=settings.RATE_LIMIT_BURST_SIZE
    )
