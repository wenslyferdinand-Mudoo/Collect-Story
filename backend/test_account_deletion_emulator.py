"""Firebase Auth + Firestore Emulator integration test for account deletion.

Run with RUN_FIREBASE_EMULATOR_INTEGRATION=1 and both emulator hosts configured.
"""
import os
from datetime import datetime, timezone

import pytest
from fastapi import HTTPException
from firebase_admin import auth as firebase_auth

from app.api.v1.endpoints import users


pytestmark = pytest.mark.skipif(
    os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
    reason="requires Firebase Auth and Firestore emulators",
)


@pytest.fixture(autouse=True)
def require_demo_loopback():
    # Never exercise destructive account tests against a real project or host.
    from app.core.config import settings
    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    for name in ("FIREBASE_AUTH_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST"):
        host = os.environ.get(name, "")
        assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()


class FailOnceFirestore:
    def __init__(self, client):
        self._client = client
        self._failed = False

    def __getattr__(self, name):
        return getattr(self._client, name)

    def recursive_delete(self, reference):
        self._client.recursive_delete(reference)
        if not self._failed:
            self._failed = True
            raise RuntimeError("simulated partial cleanup failure")


def _seed(client, uid):
    client.collection("users").document(uid).set({"id": uid, "totalXp": 42})
    user = client.collection("users").document(uid)
    user.collection("collection").document("movie_1").set({"userId": uid})
    user.collection("xpHistory").document("event_1").set({"awardedXp": 10})
    user.collection("authSessions").document("synthetic-session").set({"revoked": False})
    user.collection("viewingHistoryRequests").document("synthetic-request").set({"entryId": "opaque-synthetic"})
    user.collection("integrations").document("anilist").collection("tokens").document("primary").set({"token": "test"})
    client.collection("userStats").document(uid).set({"totalXp": 42})
    client.collection("streaks").document(uid).set({"currentStreak": 3})
    results = client.collection("userQuizResults").document(uid)
    results.set({"userId": uid})
    results.collection("results").document("quiz_1").set({"score": 10})
    client.collection("collections").document("legacy_1").set({"userId": uid})
    client.collection("viewingHistory").document("history_1").set({"userId": uid})
    client.collection("collections").document("other_user").set({"userId": "other"})
    client.collection("viewingHistory").document("other_history").set({"userId": "other"})


def _exists(client, path):
    return client.document(path).get().exists


def test_delete_account_emulator_cleans_all_data_and_retries_idempotently(monkeypatch):
    from app.core.firebase import get_firestore_client, initialize_firebase

    initialize_firebase()
    uid = "delete-flow-emulator-user"
    try:
        firebase_auth.delete_user(uid)
    except firebase_auth.UserNotFoundError:
        pass
    firebase_auth.create_user(uid=uid, email=f"{uid}@example.test")
    client = get_firestore_client()
    client.collection("accountDeletionLocks").document(uid).delete()
    client.recursive_delete(client.collection("users").document(uid))
    for name in ("userStats", "streaks", "userQuizResults"):
        client.collection(name).document(uid).delete()
    _seed(client, uid)

    claims = {
        "id": uid,
        "firebase_user": {"auth_time": datetime.now(timezone.utc).timestamp()},
    }
    failing_client = FailOnceFirestore(client)
    monkeypatch.setattr(users, "get_firestore_client", lambda: failing_client)

    with pytest.raises(HTTPException) as first:
        users.delete_my_account(current_user=claims)
    assert first.value.status_code == 503
    # Auth remains for retry; the write barrier is already durable.
    assert firebase_auth.get_user(uid).uid == uid
    assert client.collection("accountDeletionLocks").document(uid).get().to_dict()["status"] == "pending"

    monkeypatch.setattr(users, "get_firestore_client", lambda: client)
    assert users.delete_my_account(current_user=claims) == {"deleted": True}

    for path in (
        f"users/{uid}",
        f"users/{uid}/collection/movie_1",
        f"users/{uid}/xpHistory/event_1",
        f"users/{uid}/authSessions/synthetic-session",
        f"users/{uid}/viewingHistoryRequests/synthetic-request",
        f"users/{uid}/integrations/anilist/tokens/primary",
        f"userStats/{uid}",
        f"streaks/{uid}",
        f"userQuizResults/{uid}",
        f"userQuizResults/{uid}/results/quiz_1",
        "collections/legacy_1",
        "viewingHistory/history_1",
    ):
        assert not _exists(client, path), path

    # Ownership isolation: unrelated users' documents survive.
    assert _exists(client, "collections/other_user")
    assert _exists(client, "viewingHistory/other_history")

    # Confirm Firebase Auth was deleted only after all Firestore paths.
    with pytest.raises(firebase_auth.UserNotFoundError):
        firebase_auth.get_user(uid)

    # A repeat request is safe even though the Auth account is already gone.
    assert users.delete_my_account(current_user=claims) == {"deleted": True}
    lock = client.collection("accountDeletionLocks").document(uid)
    marker = lock.get().to_dict()
    assert marker["status"] == "completed"
    assert set(marker) == {"status", "startedAt", "completedAt", "purgeAfter"}
    assert marker["purgeAfter"] > marker["completedAt"]
    lock.delete()


def test_collection_api_writes_only_canonical_path_and_rewards_once():
    import asyncio

    from app.api.v1.endpoints.collections import CollectionItemCreate, add_to_collection
    from app.core.firebase import FirestoreService, get_firestore_client, initialize_firebase

    initialize_firebase()
    uid = "collection-canonical-emulator-user"
    client = get_firestore_client()
    client.recursive_delete(client.collection("users").document(uid))
    for doc in client.collection("collections").where("userId", "==", uid).stream():
        doc.reference.delete()
    client.collection("users").document(uid).set({"totalXp": 0, "currentLevel": 1})
    client.collection("contentCache").document("movie_42").set({
        "content": {"id": 42, "title": "Verified emulator fixture"},
        "cachedAt": datetime.now(timezone.utc),
        "ttl": 3600,
    })

    payload = CollectionItemCreate(
        content_id="42",
        content_type="movie",
        title="Canonical test",
        poster_url="/poster.jpg",
        rating="adoré",
        memory_tags=["enfance"],
        notes="Emulator review",
    )
    first = asyncio.run(add_to_collection(payload, current_user={"id": uid}))
    first_profile = client.collection("users").document(uid).get().to_dict()
    second = asyncio.run(add_to_collection(payload, current_user={"id": uid}))
    second_profile = client.collection("users").document(uid).get().to_dict()

    item_ref = client.collection("users").document(uid).collection("collection").document("movie_42")
    assert item_ref.get().exists
    assert item_ref.get().to_dict()["review"] == "Emulator review"
    assert item_ref.get().to_dict()["memoryTag"] == "enfance"
    assert client.collection("collections").where("userId", "==", uid).get() == []
    assert first_profile["totalXp"] == second_profile["totalXp"]
    assert first_profile["totalMovies"] == second_profile["totalMovies"] == 1
    assert first["id"] == second["id"] == "movie_42"
    service = FirestoreService()
    assert service.get_all_user_collections(uid)[0]["id"] == "movie_42"
    assert service.get_collection_by_id("another-user", "movie_42") is None
    updated = service.update_collection(uid, "movie_42", {"isFavorite": True})
    assert updated["isFavorite"] is True
    service.delete_collection(uid, "movie_42")
    assert not item_ref.get().exists


def test_collection_cursor_pagination_returns_all_120_items(monkeypatch):
    import asyncio
    from app.core.firebase import FirestoreService, get_firestore_client, initialize_firebase
    from app.api.v1.endpoints import collections as collection_endpoint
    from datetime import timedelta

    initialize_firebase()
    uid = "collection-pagination-emulator-user"
    client = get_firestore_client()
    collection_ref = client.collection("users").document(uid).collection("collection")
    client.recursive_delete(client.collection("users").document(uid))
    now = datetime.now(timezone.utc)
    batch = client.batch()
    for index in range(120):
        item_id = f"movie_{index:03d}"
        batch.set(collection_ref.document(item_id), {
            "id": item_id,
            "userId": uid,
            "contentId": str(index + 1),
            "contentType": "movie",
            "title": f"Pagination item {index}",
            "addedAt": now - timedelta(seconds=index),
        })
    batch.commit()

    service = FirestoreService()
    monkeypatch.setattr(collection_endpoint, "get_db_service", lambda: service)

    collected = []
    cursor = None
    while True:
        page = asyncio.run(collection_endpoint.get_my_collections(
            limit=50,
            start_after=cursor,
            current_user={"id": uid},
        ))
        collected.extend(page["collections"])
        if not page["has_more"]:
            break
        cursor = page["next_cursor"]

    assert len(collected) == 120
    assert len({item["id"] for item in collected}) == 120
    assert collected[0]["id"] == "movie_000"
    assert collected[-1]["id"] == "movie_119"
    client.recursive_delete(client.collection("users").document(uid))


def test_real_demo_auth_exchange_rotation_and_logout():
    """Auth emulator + named Firestore; never a production credential or account."""
    import time
    from uuid import uuid4
    import httpx
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from app.api.v1.endpoints import auth as auth_endpoints
    from app.core.firebase import initialize_firebase, get_firestore_client

    initialize_firebase()
    host = os.environ["FIREBASE_AUTH_EMULATOR_HOST"]
    email = f"synthetic-{uuid4().hex}@example.test"
    # Ephemeral emulator-only credential, never emitted to output.
    auth_url = f"http://{host}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo"
    response = httpx.post(auth_url, json={
        "email": email, "password": "Synthetic-Password-Only-For-Emulator!", "returnSecureToken": True,
    }, timeout=10, trust_env=False)
    assert response.status_code == 200
    body = response.json()
    uid, firebase_token = body["localId"], body["idToken"]
    db = get_firestore_client()
    app = FastAPI()
    app.include_router(auth_endpoints.router)
    try:
        with TestClient(app) as client:
            issued = client.post("/firebase", json={"firebase_token": firebase_token})
            assert issued.status_code == 200, issued.status_code
            tokens = issued.json()
            auth_header = {"Authorization": f"Bearer {tokens['access_token']}"}
            assert client.get("/me", headers=auth_header).status_code == 200
            refreshed = client.post("/refresh", json={"refresh_token": tokens["refresh_token"]})
            assert refreshed.status_code == 200
            assert client.post("/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 401
            newer = refreshed.json()
            # Firebase's token revocation time has second precision.
            time.sleep(1.1)
            assert client.post("/logout", json={"refresh_token": newer["refresh_token"]},
                               headers={"Authorization": f"Bearer {newer['access_token']}"}).status_code == 200
            assert client.get("/me", headers={"Authorization": f"Bearer {newer['access_token']}"}).status_code == 401
            assert client.get("/me", headers={"Authorization": f"Bearer {firebase_token}"}).status_code == 401
    finally:
        db.recursive_delete(db.collection("users").document(uid))
        try:
            firebase_auth.delete_user(uid)
        except firebase_auth.UserNotFoundError:
            pass
        db.close()


def test_inflight_writes_cannot_recreate_account_during_final_deletion(monkeypatch):
    import asyncio
    from uuid import uuid4
    from app.services import authoritative_gamification, auth_sessions, anilist_token_service
    from app.core.firebase import FirestoreService, get_firestore_client, initialize_firebase

    initialize_firebase()
    uid = "synthetic-deletion-race-" + uuid4().hex
    firebase_auth.create_user(uid=uid, email=f"{uid}@example.test")
    client = get_firestore_client()
    service = FirestoreService()
    client.collection("users").document(uid).set({"id": uid})
    original_delete = firebase_auth.delete_user
    original_auth_time = datetime.now(timezone.utc).timestamp()
    attempts = []

    def delete_after_inflight_attempt(target):
        # Represents handlers that passed authentication before deletion began.
        for write in (
            lambda: service.create_user_doc(uid, {"id": uid}),
            lambda: service.create_viewing_history(uid, {
                "contentId": "42", "contentType": "movie", "title": "Synthetic in-flight",
            }),
            lambda: service.create_collection(uid, {"contentId": "42", "contentType": "movie"}),
            lambda: authoritative_gamification.award_verified_event(uid, "synthetic", "late", 10),
            lambda: asyncio.run(auth_sessions.create_session({
                "sub": uid, "sid": uuid4().hex, "jti": "synthetic",
                "firebase_iat": int(original_auth_time), "exp": int(original_auth_time) + 60,
            })),
            lambda: anilist_token_service.save_tokens(uid, access_token="synthetic-only",
                refresh_token=None, expires_in=60),
        ):
            with pytest.raises(HTTPException) as error:
                write()
            assert error.value.status_code == 409
            attempts.append(error.value.status_code)
        original_delete(target)

    monkeypatch.setattr(firebase_auth, "delete_user", delete_after_inflight_attempt)
    try:
        assert users.delete_my_account({
            "id": uid, "firebase_user": {"auth_time": original_auth_time},
        }) == {"deleted": True}
        assert attempts == [409] * 6
        assert not client.collection("users").document(uid).get().exists
        assert list(client.collection("viewingHistory").where("userId", "==", uid).stream()) == []
    finally:
        monkeypatch.setattr(firebase_auth, "delete_user", original_delete)
        try:
            original_delete(uid)
        except firebase_auth.UserNotFoundError:
            pass
        client.recursive_delete(client.collection("users").document(uid))
        for doc in client.collection("viewingHistory").where("userId", "==", uid).stream():
            doc.reference.delete()
        client.collection("accountDeletionLocks").document(uid).delete()
