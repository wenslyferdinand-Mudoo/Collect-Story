"""
Collect Story - Authentication Schemas
Pydantic models for auth endpoints
"""

from typing import Optional
from pydantic import BaseModel, Field


class FirebaseAuthRequest(BaseModel):
    """Request to authenticate with Firebase token"""
    firebase_token: str = Field(..., description="Firebase ID token from client")


class RefreshTokenRequest(BaseModel):
    """Request to refresh access token"""
    refresh_token: str = Field(..., description="Refresh token")


class TokenResponse(BaseModel):
    """Response with JWT tokens"""
    access_token: str
    token_type: str = "bearer"
    expires_in: int = Field(..., description="Token expiry in seconds")
    refresh_token: str
    user_id: str
    email: Optional[str] = None


class UserInfo(BaseModel):
    """User information"""
    id: str
    email: Optional[str] = None
    display_name: Optional[str] = None
    photo_url: Optional[str] = None
    auth_provider: str = "firebase"
