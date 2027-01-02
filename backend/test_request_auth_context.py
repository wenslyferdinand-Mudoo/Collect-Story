"""Authentication identity must be validated once per request, never signature-only."""
import os
from unittest.mock import AsyncMock

os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

import pytest
from fastapi import FastAPI, Depends, Request
from fastapi.testclient import TestClient
from app.core import security, firebase
from app.core.middleware import UserContextMiddleware


def test_firebase_identity_is_verified_once_per_request(monkeypatch):
    verify = AsyncMock(return_value={"uid": "synthetic-a"})
    monkeypatch.setattr(security, "verify_firebase_id_token", verify)
    monkeypatch.setattr(firebase, "verify_firebase_token", verify)
    app = FastAPI()
    app.add_middleware(UserContextMiddleware)

    @app.get("/owner")
    async def owner(request: Request, user=Depends(security.get_current_firebase_user)):
        return {"context": request.state.user_id, "owner": user["id"]}

    with TestClient(app) as client:
        for index in range(2):
            result = client.get("/owner", headers={"Authorization": "Bearer synthetic-token"})
            assert result.json() == {"context": "synthetic-a", "owner": "synthetic-a"}
            assert verify.await_count == index + 1


def test_revoked_backend_token_cannot_claim_rate_limit_identity(monkeypatch):
    verify = AsyncMock(return_value=None)
    monkeypatch.setattr(security, "verify_firebase_id_token", verify)
    monkeypatch.setattr(firebase, "verify_firebase_token", verify)
    monkeypatch.setattr(security, "validate_firebase_session", AsyncMock(return_value=False))
    token = security.create_access_token({"sub": "synthetic-a", "firebase_iat": 100, "sid": "a" * 32})
    app = FastAPI()
    app.add_middleware(UserContextMiddleware)

    @app.get("/inspect")
    async def inspect(request: Request):
        return {"owner": getattr(request.state, "user_id", None)}

    with TestClient(app) as client:
        assert client.get("/inspect", headers={"Authorization": "Bearer " + token}).json()["owner"] is None


def test_provider_infrastructure_error_is_not_an_invalid_token(monkeypatch):
    def unavailable():
        raise RuntimeError("SYNTHETIC_PRIVATE_AUTH")
    monkeypatch.setattr(firebase, "initialize_firebase", unavailable)
    app = FastAPI()
    app.add_middleware(UserContextMiddleware)

    @app.get("/owner")
    async def owner(user=Depends(security.get_current_firebase_user)):
        return {"owner": user["id"]}

    with TestClient(app) as client:
        response = client.get("/owner", headers={"Authorization": "Bearer synthetic-token"})
        assert response.status_code == 503
        assert "SYNTHETIC_PRIVATE_AUTH" not in response.text


@pytest.mark.asyncio
async def test_cached_proof_is_bound_to_exact_bearer(monkeypatch):
    from fastapi.security import HTTPAuthorizationCredentials
    verify = AsyncMock(side_effect=[{"uid": "synthetic-a"}, {"uid": "synthetic-b"}])
    monkeypatch.setattr(security, "verify_firebase_id_token", verify)
    request = Request({"type": "http", "headers": []})
    first = HTTPAuthorizationCredentials(scheme="Bearer", credentials="token-a")
    second = HTTPAuthorizationCredentials(scheme="Bearer", credentials="token-b")
    assert (await security.get_current_firebase_user(first, request))["id"] == "synthetic-a"
    assert (await security.get_current_firebase_user(first, request))["id"] == "synthetic-a"
    assert (await security.get_current_firebase_user(second, request))["id"] == "synthetic-b"
    assert verify.await_count == 2


def test_jwt_session_is_checked_once_and_not_accepted_as_firebase(monkeypatch):
    from app.services import auth_sessions
    verify = AsyncMock(return_value=None)
    account = AsyncMock(return_value=True)
    session = AsyncMock(return_value=True)
    monkeypatch.setattr(security, "verify_firebase_id_token", verify)
    monkeypatch.setattr(security, "validate_firebase_session", account)
    monkeypatch.setattr(auth_sessions, "active_session", session)
    token = security.create_access_token({"sub": "synthetic-a", "firebase_iat": 100, "sid": "a" * 32})
    headers = {"Authorization": "Bearer " + token}
    app = FastAPI()
    app.add_middleware(UserContextMiddleware)

    @app.get("/jwt")
    async def jwt_owner(user=Depends(security.get_current_user)):
        return {"owner": user["id"]}

    @app.get("/firebase")
    async def firebase_owner(user=Depends(security.get_current_firebase_user)):
        return {"owner": user["id"]}

    with TestClient(app) as client:
        assert client.get("/jwt", headers=headers).json()["owner"] == "synthetic-a"
        assert account.await_count == session.await_count == 1
        assert client.get("/firebase", headers=headers).status_code == 401
        assert account.await_count == session.await_count == 2
        assert verify.await_count == 0
