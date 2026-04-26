"""
Collect Story - Authentication Endpoints
Handles Firebase token verification and custom JWT generation
"""

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPBearer

from app.core.security import (
    create_access_token, 
    create_refresh_token, 
    get_current_user,
    verify_internal_api_key
)
from app.core.firebase import verify_firebase_token, get_user_by_uid
from app.schemas.auth import TokenResponse, FirebaseAuthRequest, RefreshTokenRequest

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
    user_info = await get_user_by_uid(uid)
    
    # Create custom JWT tokens
    token_data = {
        "sub": uid,
        "email": email,
        "firebase_claims": firebase_user.get("custom_claims", {})
    }
    
    access_token = create_access_token(token_data)
    refresh_token = create_refresh_token(token_data)
    
    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="bearer",
        expires_in=1800,  # 30 minutes
        user_id=uid,
        email=email,
    )


@router.post("/refresh", response_model=TokenResponse)
async def refresh_access_token(refresh_request: RefreshTokenRequest):
    """
    Refresh access token using refresh token.
    """
    from app.core.security import decode_token, verify_token_type
    
    payload = decode_token(refresh_request.refresh_token)
    
    if not payload or not verify_token_type(payload, "refresh"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired refresh token"
        )
    
    # Create new tokens
    token_data = {
        "sub": payload["sub"],
        "email": payload.get("email"),
        "firebase_claims": payload.get("firebase_claims", {})
    }
    
    access_token = create_access_token(token_data)
    refresh_token = create_refresh_token(token_data)
    
    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="bearer",
        expires_in=1800,
        user_id=payload["sub"],
        email=payload.get("email"),
    )


@router.post("/logout")
async def logout(current_user: dict = Depends(get_current_user)):
    """
    Logout user - revokes Firebase tokens.
    Note: JWT tokens can't be revoked server-side, use short expiry.
    """
    from app.core.firebase import revoke_refresh_tokens
    
    await revoke_refresh_tokens(current_user["id"])
    
    return {"message": "Logged out successfully"}


@router.get("/me")
async def get_current_user_info(current_user: dict = Depends(get_current_user)):
    """
    Get current authenticated user information.
    """
    return {
        "id": current_user["id"],
        "email": current_user.get("email"),
        "auth_provider": current_user.get("auth_provider"),
    }
