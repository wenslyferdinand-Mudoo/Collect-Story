"""Isolated auth contract tests; no real account or Firebase network."""
import os
from datetime import datetime, timezone, timedelta
from unittest.mock import AsyncMock, Mock

import jwt
import pytest
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials
from firebase_admin import auth as firebase_auth

for key, value in {
    "JWT_SECRET": "synthetic-test-only-jwt-32-character-secret",
    "INTERNAL_API_KEY": "synthetic",
    "DATABASE_URL": "postgresql://localhost/test",
    "FIREBASE_PROJECT_ID": "demo-collect-story",
    "FIREBASE_PRIVATE_KEY": "synthetic",
    "FIREBASE_CLIENT_EMAIL": "test@example.invalid",
    "TMDB_API_KEY": "synthetic",
    "YOUTUBE_API_KEY": "synthetic",
}.items():
    os.environ.setdefault(key, value)

from app.core import firebase, security
from app.api.v1.endpoints import auth as endpoints
from app.schemas.auth import FirebaseAuthRequest, RefreshTokenRequest
from app.core.config import settings


@pytest.mark.asyncio
async def test_invalid_id_token_is_not_internal_error(monkeypatch):
    monkeypatch.setattr(firebase, "initialize_firebase", lambda: None)
    mock = Mock(side_effect=firebase_auth.InvalidIdTokenError("bad test token"))
    monkeypatch.setattr(firebase.auth, "verify_id_token", mock)
    assert await firebase.verify_firebase_token("test-invalid") is None


@pytest.mark.asyncio
async def test_firebase_revocation_check_is_required(monkeypatch):
    monkeypatch.setattr(firebase, "initialize_firebase", lambda: None)
    mock = Mock(return_value={"uid": "alice", "iat": 100})
    monkeypatch.setattr(firebase.auth, "verify_id_token", mock)
    assert await firebase.verify_firebase_token("test-token") == {"uid": "alice", "iat": 100}
    mock.assert_called_once_with("test-token", check_revoked=True)


@pytest.mark.asyncio
async def test_malformed_signed_refresh_rejected(monkeypatch):
    now = datetime.now(timezone.utc)
    malformed = jwt.encode({"sub": "alice", "type": "refresh", "iat": now, "exp": now + timedelta(minutes=5)},
                           settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)
    with pytest.raises(HTTPException) as error:
        await endpoints.refresh_access_token(RefreshTokenRequest(refresh_token=malformed))
    assert error.value.status_code == 401


@pytest.mark.asyncio
async def test_deleted_or_disabled_user_cannot_exchange(monkeypatch):
    monkeypatch.setattr(endpoints, "verify_firebase_token", AsyncMock(return_value={"uid": "alice", "iat": 100}))
    monkeypatch.setattr(endpoints, "get_user_by_uid", AsyncMock(return_value=None))
    with pytest.raises(HTTPException) as error:
        await endpoints.authenticate_with_firebase(FirebaseAuthRequest(firebase_token="test"))
    assert error.value.status_code == 401


@pytest.mark.asyncio
async def test_signed_access_cannot_outlive_revoked_firebase_session(monkeypatch):
    monkeypatch.setattr(security, "verify_firebase_id_token", AsyncMock(return_value=None))
    monkeypatch.setattr(firebase, "get_user_by_uid", AsyncMock(return_value={
        "uid": "alice", "disabled": False, "tokens_valid_after_timestamp": 101000,
    }))
    token = security.create_access_token({"sub": "alice", "firebase_iat": 100, "sid": "a" * 32})
    credentials = HTTPAuthorizationCredentials(scheme="Bearer", credentials=token)
    with pytest.raises(HTTPException) as error:
        await security.get_current_user(credentials)
    assert error.value.status_code == 401


@pytest.mark.asyncio
@pytest.mark.parametrize("exception", [firebase_auth.RevokedIdTokenError, firebase_auth.UserDisabledError])
async def test_revoked_or_disabled_firebase_token_fails_closed(monkeypatch, exception):
    monkeypatch.setattr(firebase, "initialize_firebase", lambda: None)
    monkeypatch.setattr(firebase.auth, "verify_id_token", Mock(side_effect=exception("test")))
    assert await firebase.verify_firebase_token("test") is None


@pytest.mark.asyncio
async def test_valid_exchange_refresh_and_access_preserve_original_anchor(monkeypatch):
    account = {"uid": "alice", "disabled": False, "tokens_valid_after_timestamp": 100000}
    monkeypatch.setattr(endpoints, "verify_firebase_token", AsyncMock(return_value={"uid": "alice", "iat": 100}))
    monkeypatch.setattr(endpoints, "get_user_by_uid", AsyncMock(return_value=account))
    monkeypatch.setattr(firebase, "get_user_by_uid", AsyncMock(return_value=account))
    monkeypatch.setattr(security, "verify_firebase_id_token", AsyncMock(return_value=None))
    # Boundary fakes here; backend Firestore concurrency is exercised by the separate
    # opt-in demo emulator integration tests.
    sessions = {}
    async def create(payload):
        sessions[payload["sid"]] = payload["jti"]
    async def rotate(previous, replacement):
        if sessions.get(previous["sid"]) != previous["jti"]:
            return False
        sessions[previous["sid"]] = replacement["jti"]
        return True
    monkeypatch.setattr(endpoints, "create_session", create)
    monkeypatch.setattr(endpoints, "rotate_session", rotate)
    from app.services import auth_sessions
    monkeypatch.setattr(auth_sessions, "active_session", AsyncMock(return_value=True))
    issued = await endpoints.authenticate_with_firebase(FirebaseAuthRequest(firebase_token="test"))
    assert issued.expires_in == settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60
    assert security.decode_token(issued.access_token)["firebase_iat"] == 100
    rotated = await endpoints.refresh_access_token(RefreshTokenRequest(refresh_token=issued.refresh_token))
    assert security.decode_token(rotated.refresh_token)["firebase_iat"] == 100
    assert rotated.refresh_token != issued.refresh_token
    with pytest.raises(HTTPException) as error:
        await endpoints.refresh_access_token(RefreshTokenRequest(refresh_token=issued.refresh_token))
    assert error.value.status_code == 401
    credentials = HTTPAuthorizationCredentials(scheme="Bearer", credentials=rotated.access_token)
    assert (await security.get_current_user(credentials))["id"] == "alice"
    account["tokens_valid_after_timestamp"] = 101000
    with pytest.raises(HTTPException) as error:
        await endpoints.refresh_access_token(RefreshTokenRequest(refresh_token=rotated.refresh_token))
    assert error.value.status_code == 401


@pytest.mark.asyncio
async def test_logout_refuses_another_accounts_refresh(monkeypatch):
    revoked = AsyncMock()
    monkeypatch.setattr(firebase, "revoke_refresh_tokens", revoked)
    other = security.create_refresh_token({"sub": "bob", "firebase_iat": 100, "sid": "b" * 32})
    with pytest.raises(HTTPException) as error:
        await endpoints.logout(current_user={"id": "alice"}, refresh_request=RefreshTokenRequest(refresh_token=other))
    assert error.value.status_code == 403
    revoked.assert_not_called()


@pytest.mark.asyncio
async def test_admin_requires_verified_top_level_firebase_claim():
    assert await security.require_admin({"auth_provider": "firebase", "firebase_user": {"admin": True}})
    for user in [
        {"auth_provider": "jwt", "firebase_user": None},
        {"auth_provider": "firebase", "firebase_user": {"admin": "true"}},
        {"auth_provider": "firebase", "firebase_user": {"custom_claims": {"admin": True}}},
    ]:
        with pytest.raises(HTTPException) as error:
            await security.require_admin(user)
        assert error.value.status_code == 403
