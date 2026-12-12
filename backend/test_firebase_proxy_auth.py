"""Tests for Firebase-only authentication on external provider proxy routes."""

import os

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials
from unittest.mock import AsyncMock

from app import core.security as security


@pytest.mark.asyncio
async def test_firebase_proxy_dependency_accepts_verified_firebase_id_token(monkeypatch):
    monkeypatch.setattr(
        security,
        "verify_firebase_id_token",
        AsyncMock(return_value={"uid": "alice", "email": "alice@example.test"}),
    )
    credentials = HTTPAuthorizationCredentials(
        scheme="Bearer",
        credentials="firebase-id-token",
    )

    user = await security.get_current_firebase_user(credentials)

    assert user["id"] == "alice"
    assert user["email"] == "alice@example.test"
    assert user["auth_provider"] == "firebase"


@pytest.mark.asyncio
async def test_firebase_proxy_dependency_rejects_invalid_or_custom_tokens(monkeypatch):
    monkeypatch.setattr(
        security,
        "verify_firebase_id_token",
        AsyncMock(return_value=None),
    )
    credentials = HTTPAuthorizationCredentials(
        scheme="Bearer",
        credentials="custom-backend-jwt-is-not-a-firebase-token",
    )

    with pytest.raises(HTTPException) as exc:
        await security.get_current_firebase_user(credentials)

    assert exc.value.status_code == 401


@pytest.mark.asyncio
async def test_firebase_proxy_dependency_rejects_missing_credentials():
    with pytest.raises(HTTPException) as exc:
        await security.get_current_firebase_user(None)

    assert exc.value.status_code == 401
