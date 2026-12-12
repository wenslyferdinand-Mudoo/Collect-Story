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

import app.core.security as security


@pytest.mark.asyncio
async def test_firebase_proxy_dependency_accepts_verified_firebase_id_token(monkeypatch):
    monkeypatch.setattr(
        security,
        "verify_firebase_id_token",
        AsyncMock(return_value={"uid": "alice", "email": "alice@example.test"}),
    )
    # The request middleware independently verifies Firebase tokens before
    # FastAPI dependency resolution, so mock that verification path as well.
    from app.core import firebase as firebase_module

    monkeypatch.setattr(
        firebase_module,
        "verify_firebase_token",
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


@pytest.mark.asyncio
@pytest.mark.parametrize(
    ("path", "service_method"),
    [
        ("/api/v1/content/anime/trending", "get_trending_anime"),
        ("/api/v1/content/anime/popular", "get_popular_anime"),
    ],
)
async def test_anime_static_routes_are_not_captured_by_anime_id(
    monkeypatch, path, service_method
):
    """Static anime paths must resolve and return 200 with a mocked Firebase ID token."""
    from httpx import ASGITransport, AsyncClient
    from app.api.v1.endpoints import content as content_endpoints
    from main import app

    monkeypatch.setattr(
        security,
        "verify_firebase_id_token",
        AsyncMock(return_value={"uid": "alice", "email": "alice@example.test"}),
    )
    from app.core import firebase as firebase_module

    monkeypatch.setattr(
        firebase_module,
        "verify_firebase_token",
        AsyncMock(return_value={"uid": "alice", "email": "alice@example.test"}),
    )
    # Replace the bound async service method itself so the test does not call AniList.
    monkeypatch.setattr(
        content_endpoints.anilist_service,
        service_method,
        AsyncMock(return_value=[]),
    )

    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        response = await client.get(
            path,
            headers={"Authorization": "Bearer mocked-firebase-id-token"},
        )

    assert response.status_code == 200, response.text
    assert response.status_code != 422
