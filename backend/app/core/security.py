"""
Collect Story - Security Layer
JWT authentication, API key validation, and security utilities
"""

import secrets
import uuid
from datetime import datetime, timedelta
from typing import Optional, Dict, Any, Set

import jwt
from fastapi import Depends, HTTPException, Security, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials, APIKeyHeader
from passlib.context import CryptContext

from app.core.config import settings
from app.core.firebase import verify_firebase_token

# Password hashing context (for future use if needed)
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

# Security schemes
security_bearer = HTTPBearer(auto_error=False)
api_key_header = APIKeyHeader(name="X-API-Key", auto_error=False)
internal_key_header = APIKeyHeader(name="X-Internal-Key", auto_error=False)


# ====================
# JWT Utilities
# ====================

# ─────────────────────────────────────────────────────────────────────────────
# Refresh token revocation list
# ─────────────────────────────────────────────────────────────────────────────
# In-memory list of revoked refresh-token JTIs (jwt id). Production deployments
# should swap this for Redis (set with TTL = refresh expiry) so revocations
# survive restarts and are shared across workers. The interface intentionally
# stays a tiny set of free functions so the swap is a one-file change.

_revoked_refresh_jtis: Set[str] = set()


def revoke_refresh_jti(jti: str) -> None:
    """Mark a refresh token's JTI as revoked. No-op if already revoked."""
    if jti:
        _revoked_refresh_jtis.add(jti)


def is_refresh_jti_revoked(jti: str) -> bool:
    """Check whether a refresh token has been revoked."""
    return bool(jti) and jti in _revoked_refresh_jtis


def create_access_token(data: Dict[str, Any], expires_delta: Optional[timedelta] = None) -> str:
    """Create JWT access token"""
    to_encode = data.copy()

    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(minutes=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES)

    to_encode.update({
        "exp": expire,
        "iat": datetime.utcnow(),
        "type": "access",
        "jti": uuid.uuid4().hex,
    })
    encoded_jwt = jwt.encode(to_encode, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)
    return encoded_jwt


def create_refresh_token(data: Dict[str, Any]) -> str:
    """Create JWT refresh token with a unique `jti` so it can be revoked."""
    to_encode = data.copy()
    expire = datetime.utcnow() + timedelta(days=settings.JWT_REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({
        "exp": expire,
        "iat": datetime.utcnow(),
        "type": "refresh",
        "jti": uuid.uuid4().hex,
    })
    encoded_jwt = jwt.encode(to_encode, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)
    return encoded_jwt


def decode_token(token: str) -> Optional[Dict[str, Any]]:
    """Decode and validate JWT token"""
    try:
        payload = jwt.decode(
            token, settings.JWT_SECRET, algorithms=[settings.JWT_ALGORITHM],
            options={"require": ["exp", "iat", "sub", "type", "jti", "firebase_iat"]},
        )
        uid, jti = payload.get("sub"), payload.get("jti")
        if (not isinstance(uid, str) or not uid or len(uid) > 128 or "/" in uid
                or not isinstance(jti, str) or not jti or len(jti) > 128
                or type(payload.get("firebase_iat")) is not int
                or payload["firebase_iat"] < 0 or payload["firebase_iat"] > payload["iat"]):
            return None
        return payload
    except jwt.ExpiredSignatureError:
        return None
    except (jwt.InvalidTokenError, TypeError, ValueError):
        return None


async def validate_firebase_session(payload: Dict[str, Any]) -> bool:
    """Backend JWTs cannot outlive the Firebase account/session that issued them."""
    from app.core.firebase import get_user_by_uid

    try:
        account = await get_user_by_uid(payload["sub"])
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication service unavailable") from exc
    if not account or account.get("disabled") is not False:
        return False
    valid_after = account.get("tokens_valid_after_timestamp")
    return type(valid_after) is int and payload["firebase_iat"] * 1000 >= valid_after


def verify_token_type(payload: Dict[str, Any], expected_type: str) -> bool:
    """Verify token type (access or refresh)"""
    return payload.get("type") == expected_type


# ====================
# Password Utilities
# ====================

def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify password against hash"""
    return pwd_context.verify(plain_password, hashed_password)


def get_password_hash(password: str) -> str:
    """Hash password"""
    return pwd_context.hash(password)


# ====================
# API Key Validation
# ====================

def verify_internal_api_key(api_key: str) -> bool:
    """Verify internal API key for Flutter communication"""
    if not api_key:
        return False
    # Use constant-time comparison to prevent timing attacks
    return secrets.compare_digest(api_key, settings.INTERNAL_API_KEY)


# ====================
# Firebase Token Validation
# ====================

async def verify_firebase_id_token(token: str) -> Optional[Dict[str, Any]]:
    """Verify Firebase ID token"""
    return await verify_firebase_token(token)


# ====================
# FastAPI Dependencies
# ====================

async def get_current_user(
    credentials: HTTPAuthorizationCredentials = Security(security_bearer)
) -> Dict[str, Any]:
    """
    Dependency to get current authenticated user from JWT or Firebase token.
    Accepts both custom JWT tokens and Firebase ID tokens.
    """
    if not credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )

    token = credentials.credentials

    # First try Firebase token (preferred for Flutter clients)
    firebase_user = await verify_firebase_id_token(token)
    if firebase_user:
        return {
            "id": firebase_user["uid"],
            "email": firebase_user.get("email"),
            "firebase_user": firebase_user,
            "auth_provider": "firebase"
        }

    # Then try custom JWT
    payload = decode_token(token)
    if payload and verify_token_type(payload, "access") and await validate_firebase_session(payload):
        return {
            "id": payload.get("sub"),
            "email": payload.get("email"),
            "firebase_user": None,
            "auth_provider": "jwt"
        }

    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or expired token",
        headers={"WWW-Authenticate": "Bearer"},
    )


async def get_current_user_optional(
    credentials: HTTPAuthorizationCredentials = Security(security_bearer)
) -> Optional[Dict[str, Any]]:
    """Optional authentication - returns None if not authenticated"""
    if not credentials:
        return None

    try:
        return await get_current_user(credentials)
    except HTTPException:
        return None


async def get_current_firebase_user(
    credentials: HTTPAuthorizationCredentials = Security(security_bearer),
) -> Dict[str, Any]:
    """Require a valid Firebase ID token; custom backend JWTs are not accepted."""
    if not credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Firebase authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )

    firebase_user = await verify_firebase_id_token(credentials.credentials)
    if not firebase_user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired Firebase ID token",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return {
        "id": firebase_user["uid"],
        "email": firebase_user.get("email"),
        "firebase_user": firebase_user,
        "auth_provider": "firebase",
    }


async def require_internal_api_key(
    api_key: str = Security(api_key_header)
) -> str:
    """Dependency to verify internal API key"""
    if not api_key or not verify_internal_api_key(api_key):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Invalid or missing API key"
        )
    return api_key


async def require_admin(
    current_user: Dict[str, Any] = Depends(get_current_user)
) -> Dict[str, Any]:
    """Dependency to require admin privileges"""
    # Check Firebase custom claims for admin
    firebase_user = current_user.get("firebase_user") or {}

    # Firebase ID tokens carry custom claims at the signed top level.
    if current_user.get("auth_provider") != "firebase" or firebase_user.get("admin") is not True:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin access required"
        )

    return current_user


# ====================
# Rate Limiting Keys
# ====================

def get_rate_limit_key(user_id: Optional[str] = None, ip: Optional[str] = None) -> str:
    """Generate rate limiting key"""
    if user_id:
        return f"rate_limit:user:{user_id}"
    return f"rate_limit:ip:{ip or 'anonymous'}"


# ====================
# Security Headers
# ====================

def get_security_headers() -> Dict[str, str]:
    """Get recommended security headers for defense-in-depth protection."""
    return {
        "X-Content-Type-Options": "nosniff",
        "X-Frame-Options": "DENY",
        "X-XSS-Protection": "1; mode=block",
        "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
        "Content-Security-Policy": "default-src 'self'",
        "Referrer-Policy": "strict-origin-when-cross-origin",
        # Restrict browser capabilities and access to sensitive hardware/APIs
        "Permissions-Policy": "geolocation=(), camera=(), microphone=(), payment=()",
        # Prevent intermediate proxies and browsers from caching sensitive API responses
        "Cache-Control": "no-store, max-age=0",
        "Pragma": "no-cache",
    }


# ====================
# Input Sanitization
# ====================

def sanitize_string(value: str, max_length: int = 1000) -> str:
    """Sanitize string input"""
    if not value:
        return ""
    # Remove null bytes and limit length
    sanitized = value.replace("\x00", "")[:max_length]
    return sanitized.strip()


def validate_email(email: str) -> bool:
    """Basic email validation"""
    import re
    pattern = r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$'
    return re.match(pattern, email) is not None
