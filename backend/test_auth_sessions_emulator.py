"""Opt-in actual Firestore session tests, strictly loopback/demo project."""
import os
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from uuid import uuid4
from unittest.mock import AsyncMock

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import auth as endpoints
from app.core import firebase, security
from app.services import auth_sessions

pytestmark = pytest.mark.skipif(os.getenv("RUN_AUTH_SESSION_EMULATOR") != "1", reason="isolated demo emulator required")


@pytest.fixture
def demo(monkeypatch):
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client

    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    db = Client(project="demo-collect-story-sessions", credentials=AnonymousCredentials(), database="default")
    assert db.project == "demo-collect-story-sessions"
    uid = "synthetic-session-" + uuid4().hex
    parent = db.collection("users").document(uid)
    parent.set({"id": uid})
    anchor = int(datetime.now(timezone.utc).timestamp()) - 10
    account = {"uid": uid, "disabled": False, "tokens_valid_after_timestamp": anchor * 1000}
    monkeypatch.setattr(auth_sessions, "get_firestore_client", lambda: db)
    monkeypatch.setattr(firebase, "get_user_by_uid", AsyncMock(return_value=account))
    monkeypatch.setattr(endpoints, "get_user_by_uid", AsyncMock(return_value=account))
    monkeypatch.setattr(endpoints, "verify_firebase_token", AsyncMock(return_value={"uid": uid, "iat": anchor}))
    monkeypatch.setattr(security, "verify_firebase_id_token", AsyncMock(return_value=None))
    monkeypatch.setattr(firebase, "revoke_refresh_tokens", AsyncMock(return_value=True))
    app = FastAPI()
    app.include_router(endpoints.router)
    try:
        yield app, parent, db
    finally:
        db.recursive_delete(parent)
        db.close()


def request(app, method, path, body=None, token=None):
    with TestClient(app) as client:
        return client.request(method, path, json=body, headers={"Authorization": "Bearer " + token} if token else {})


def test_atomic_rotation_persistent_replay_logout_and_account_cleanup(demo):
    app, parent, db = demo
    issued = request(app, "POST", "/firebase", {"firebase_token": "synthetic"})
    assert issued.status_code == 200, issued.text
    tokens = issued.json()
    initial = security.decode_token(tokens["refresh_token"])
    assert initial is not None
    ref = parent.collection("authSessions").document(initial["sid"])
    saved = ref.get().to_dict()
    assert saved["refresh_hash"] == auth_sessions._jti_hash(initial["jti"])
    assert not any("token" in key for key in saved)
    assert request(app, "GET", "/me", token=tokens["access_token"]).status_code == 200
    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(lambda _: request(app, "POST", "/refresh", {
            "refresh_token": tokens["refresh_token"],
        }), range(4)))
    assert sorted(r.status_code for r in results) == [200, 401, 401, 401]
    rotated = next(r.json() for r in results if r.status_code == 200)
    assert len(list(parent.collection("authSessions").stream())) == 1
    # A new ASGI application and connection still sees persisted state.
    fresh_app = FastAPI()
    fresh_app.include_router(endpoints.router)
    assert request(fresh_app, "POST", "/refresh", {"refresh_token": tokens["refresh_token"]}).status_code == 401
    assert request(fresh_app, "GET", "/me", token=rotated["access_token"]).status_code == 200
    assert request(fresh_app, "POST", "/logout", {"refresh_token": rotated["refresh_token"]},
                   token=rotated["access_token"]).status_code == 200
    assert ref.get().to_dict()["revoked"] is True
    assert request(app, "GET", "/me", token=rotated["access_token"]).status_code == 401
    assert request(app, "POST", "/refresh", {"refresh_token": rotated["refresh_token"]}).status_code == 401
    # The account-deletion cascade uses recursive_delete on this parent.
    db.recursive_delete(parent)
    assert not ref.get().exists


def test_session_store_unavailable_is_not_an_auth_bypass(demo, monkeypatch):
    app, _, _ = demo
    issued = request(app, "POST", "/firebase", {"firebase_token": "synthetic"})
    assert issued.status_code == 200
    tokens = issued.json()

    def unavailable():
        raise RuntimeError("synthetic store outage")

    monkeypatch.setattr(auth_sessions, "get_firestore_client", unavailable)
    assert request(app, "POST", "/firebase", {"firebase_token": "synthetic"}).status_code == 503
    assert request(app, "GET", "/me", token=tokens["access_token"]).status_code == 503
    assert request(app, "POST", "/refresh", {"refresh_token": tokens["refresh_token"]}).status_code == 503
