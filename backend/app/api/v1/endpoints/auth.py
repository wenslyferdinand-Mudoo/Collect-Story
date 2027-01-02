"""
Collect Story - Authentication Endpoints
Handles Firebase token verification and custom JWT generation
"""

from typing import Optional
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPBearer

from app.core.security import (
    create_access_token,
    create_refresh_token,
    get_current_user,
    decode_token,
    verify_token_type,
    validate_firebase_session,
)
from app.core.firebase import verify_firebase_token, get_user_by_uid
from app.core.config import settings
from app.services.auth_sessions import create_session, rotate_session, revoke_session
from app.schemas.auth import TokenResponse, FirebaseAuthRequest, RefreshTokenRequest
from app.schemas.account import AuthIdentityResponse, MessageResponse

router = APIRouter()
security = HTTPBearer()


@router.post("/firebase", response_model=TokenResponse)
async def authenticate_with_firebase(auth_request: FirebaseAuthRequest):
    """
    Authenticate using Firebase ID token.

    The Flutter app sends Firebase ID token after user signs in.
    We verify it and return our custom JWT tokens for API access.
    """
    # Verify Firebase token
    firebase_user = await verify_firebase_token(auth_request.firebase_token)

    if not firebase_user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Firebase token"
        )

    uid = firebase_user["uid"]
    email = firebase_user.get("email")

    # Get additional user info from Firebase
    try:
        account = await get_user_by_uid(uid)
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication service unavailable") from exc
    firebase_iat = firebase_user.get("iat")
    if (not account or account.get("disabled") is not False
            or type(firebase_iat) is not int or type(account.get("tokens_valid_after_timestamp")) is not int
            or firebase_iat * 1000 < account["tokens_valid_after_timestamp"]):
        raise HTTPException(status_code=401, detail="Invalid Firebase session")

    # Create custom JWT tokens
    token_data = {
        "sub": uid,
        "email": email,
        "firebase_iat": firebase_iat,
        "sid": uuid4().hex
    }

    access_token = create_access_token(token_data)
    refresh_token = create_refresh_token(token_data)
    refresh_payload = decode_token(refresh_token)
    if refresh_payload is None:
        raise HTTPException(status_code=503, detail="Authentication token issuance failed")
    await create_session(refresh_payload)

    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="bearer",
        expires_in=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        user_id=uid,
        email=email,
    )


@router.post("/refresh", response_model=TokenResponse)
async def refresh_access_token(refresh_request: RefreshTokenRequest):
    """Rotate refresh and access tokens using a persistent atomic compare-and-set."""
    payload = decode_token(refresh_request.refresh_token)
    if not payload or not verify_token_type(payload, "refresh") or not await validate_firebase_session(payload):
        raise HTTPException(status_code=401, detail="Invalid or expired refresh token")

    token_data = {
        "sub": payload["sub"],
        "email": payload.get("email"),
        "firebase_iat": payload["firebase_iat"],
        "sid": payload["sid"],
    }

    access_token = create_access_token(token_data)
    refresh_token = create_refresh_token(token_data)
    replacement = decode_token(refresh_token)
    if replacement is None:
        raise HTTPException(status_code=503, detail="Authentication token issuance failed")
    if not await rotate_session(payload, replacement):
        raise HTTPException(status_code=401, detail="Refresh token has been revoked or already used")

    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="bearer",
        expires_in=settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        user_id=payload["sub"],
        email=payload.get("email"),
    )


@router.post("/logout", response_model=MessageResponse)
async def logout(
    current_user: dict = Depends(get_current_user),
    refresh_request: Optional[RefreshTokenRequest] = None,
):
    """Revoke the authenticated session and Firebase refresh tokens."""
    from app.core.firebase import revoke_refresh_tokens

    sessions = set()
    if current_user.get("session_id"):
        sessions.add(current_user["session_id"])
    if refresh_request and refresh_request.refresh_token:
        payload = decode_token(refresh_request.refresh_token)
        if payload and verify_token_type(payload, "refresh"):
            if payload["sub"] != current_user["id"]:
                raise HTTPException(status_code=403, detail="Refresh token belongs to another account")
            sessions.add(payload["sid"])
    for sid in sessions:
        await revoke_session(current_user["id"], sid)

    await revoke_refresh_tokens(current_user["id"])

    return {"message": "Logged out successfully"}


@router.get("/me", response_model=AuthIdentityResponse)
async def get_current_user_info(current_user: dict = Depends(get_current_user)):
    """
    Get current authenticated user information.
    """
    return {
        "id": current_user["id"],
        "email": current_user.get("email"),
        "auth_provider": current_user.get("auth_provider"),
    }
