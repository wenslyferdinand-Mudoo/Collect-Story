"""Collection XP contract: synthetic data only, no provider or Firebase network."""
import os
from datetime import datetime, timezone

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import collections
from app.services import authoritative_gamification as rewards
from test_lot_b_authoritative import FakeClient, install_fake_transactions

UID = "synthetic-alice"
NOW = datetime(2027, 1, 2, tzinfo=timezone.utc)


class MemoryCollections:
    """Use the same synthetic document store as the transaction test double."""

    def __init__(self, firestore):
        self.firestore = firestore

    def doc(self, uid, item_id):
        return self.firestore.collection("users").document(uid).collection("collection").document(item_id)

    def get_cached_content(self, cid, kind):
        return {"id": cid, "title": "Verified synthetic media"}

    def get_collection_by_id(self, uid, item_id):
        snap = self.doc(uid, item_id).get()
        return snap.to_dict() if snap.exists else None

    def create_collection(self, uid, data):
        item_id = f"{data['contentType']}_{data['contentId']}"
        doc = self.doc(uid, item_id)
        if not doc.get().exists:
            doc.set({**data, "id": item_id, "userId": uid, "addedAt": NOW})
        return doc.get().to_dict()

    def update_collection(self, uid, item_id, data):
        doc = self.doc(uid, item_id)
        doc.set({**data, "updatedAt": NOW}, merge=True)
        return doc.get().to_dict()

    def delete_collection(self, uid, item_id):
        self.doc(uid, item_id).data = {}
        return {"message": "Item removed", "item_id": item_id}


@pytest.fixture
def qa(monkeypatch):
    firestore = FakeClient()
    install_fake_transactions(monkeypatch, firestore)
    monkeypatch.setattr(rewards.firestore, "SERVER_TIMESTAMP", NOW)
    store = MemoryCollections(firestore)
    user = firestore.collection("users").document(UID)
    user.set({"id": UID, "totalXp": 0, "currentLevel": 1})
    monkeypatch.setattr(collections, "get_db_service", lambda: store)
    app = FastAPI()
    app.include_router(collections.router)
    app.dependency_overrides[collections.get_current_firebase_user] = lambda: {"id": UID}
    with TestClient(app) as client:
        yield client, store, user


def payload(content_type="movie", content_id="12", watchlist=False, **extra):
    return {
        "contentType": content_type, "contentId": content_id,
        "title": "Synthetic", "watchlist": watchlist, **extra,
    }


def profile_event(user, source, item):
    return user.collection("xpHistory").document(rewards.event_document_id(source, item)).get()


@pytest.mark.parametrize("kind,points", [("movie", 10), ("tv", 10), ("comic", 10), ("anime", 12), ("manga", 12)])
def test_watched_base_xp_by_type(qa, kind, points):
    http, _, user = qa
    r = http.post("/items", json=payload(kind))
    assert r.status_code == 200, r.text
    assert r.json()["gamification"]["awardedXp"] == points
    assert profile_event(user, "collection_item", f"{kind}_12").to_dict()["awardedXp"] == points


def test_watchlist_never_rewards_or_changes_progression(qa):
    http, _, user = qa
    before = dict(user.data)
    r = http.post("/items", json=payload(watchlist=True, review="Synthetic review", memoryTag=["tag"]))
    assert r.status_code == 200, r.text
    assert r.json()["watchlist"] is True
    assert user.data == before
    assert not profile_event(user, "collection_item", "movie_12").exists
    assert not profile_event(user, "collection_review", "movie_12").exists
    assert not profile_event(user, "collection_memory_tag", "movie_12").exists
    edit = http.put("/items/movie_12", json={"review": "Updated review", "isFavorite": True})
    assert edit.status_code == 200, edit.text
    assert user.data == before


def test_watchlist_transition_awards_once_and_survives_retries(qa):
    http, _, user = qa
    assert http.post("/items", json=payload("anime", watchlist=True)).status_code == 200
    # Reposting a different desired state must not mutate the saved item implicitly.
    retry = http.post("/items", json=payload("anime", watchlist=False, review="unpersisted"))
    assert retry.status_code == 200 and retry.json()["watchlist"] is True
    assert user.data["totalXp"] == 0
    first = http.put("/items/anime_12", json={"watchlist": False})
    assert first.status_code == 200, first.text
    assert first.json()["gamification"]["awardedXp"] == 12
    after = dict(user.data)
    assert after["totalAnime"] == 1
    assert http.put("/items/anime_12", json={"watchlist": False}).status_code == 200
    assert http.put("/items/anime_12", json={"watchlist": True}).status_code == 200
    assert http.put("/items/anime_12", json={"watchlist": False}).status_code == 200
    assert http.delete("/items/anime_12").status_code == 200
    assert http.post("/items", json=payload("anime")).status_code == 200
    assert user.data == after


def test_post_existing_does_not_reward_unpersisted_metadata(qa):
    http, _, user = qa
    assert http.post("/items", json=payload()).status_code == 200
    before = dict(user.data)
    r = http.post("/items", json=payload(review="Not saved", memoryTag=["not-saved"]))
    assert r.status_code == 200
    assert user.data == before
    assert not profile_event(user, "collection_review", "movie_12").exists


def test_legacy_missing_state_and_null_update_fail_closed(qa):
    http, db, user = qa
    db.doc(UID, "movie_12").set({"id": "movie_12", "userId": UID, "contentId": "12", "contentType": "movie"})
    before = dict(user.data)
    r = http.put("/items/movie_12", json={"isFavorite": True})
    assert r.status_code == 200
    assert user.data == before
    assert http.put("/items/movie_12", json={"watchlist": None}).status_code == 422
    assert user.data == before


def test_flutter_string_memory_tag_and_deferred_bonuses(qa):
    http, db, user = qa
    response = http.post("/items", json=payload(watchlist=True, memoryTag="cinéma", review="Valid review"))
    assert response.status_code == 200, response.text
    assert response.json()["memoryTag"] == "cinéma"
    assert user.data["totalXp"] == 0
    assert http.put("/items/movie_12", json={"watchlist": False}).status_code == 200
    assert profile_event(user, "collection_item", "movie_12").to_dict()["awardedXp"] == 10
    assert profile_event(user, "collection_review", "movie_12").to_dict()["awardedXp"] == 8
    assert profile_event(user, "collection_memory_tag", "movie_12").to_dict()["awardedXp"] == 7
    assert db.doc(UID, "movie_12").get().to_dict()["memoryTagXpAwarded"] is True
    before = dict(user.data)
    assert http.put("/items/movie_12", json={"watchlist": False}).status_code == 200
    assert user.data == before


def test_reward_transaction_checks_latest_status_and_ownership(qa):
    _, db, user = qa
    item = {"id": "movie_12", "userId": UID, "contentId": "12", "contentType": "movie", "watchlist": True}
    doc = db.doc(UID, "movie_12")
    doc.set(item)
    before = dict(user.data)
    # Stale watched result in route, but the transaction sees the stored wishlist.
    response = collections._award_collection_progression(UID, "movie_12", {**item, "watchlist": False})
    assert response["gamification"] is None
    assert user.data == before
    doc.set({**item, "watchlist": False, "userId": "other-synthetic"})
    assert rewards.award_verified_event(UID, "collection_item", "movie_12", 1000,
                                        require_watched_collection=True) is None
    assert user.data == before


def test_legacy_bonus_marker_without_event_is_not_reissued(qa):
    http, db, user = qa
    assert http.post("/items", json=payload()).status_code == 200
    # An old marker is evidence to preserve, not an instruction to mint XP again.
    doc = db.doc(UID, "movie_12")
    doc.set({"review": "Legacy review", "reviewXpAwarded": True}, merge=True)
    baseline = dict(user.data)
    assert http.put("/items/movie_12", json={"isFavorite": True}).status_code == 200
    assert user.data == baseline
    assert not profile_event(user, "collection_review", "movie_12").exists


def test_post_reward_failure_can_retry_without_duplicate_item(qa, monkeypatch):
    http, db, user = qa
    award = collections.award_verified_event
    calls = 0

    def fail_once(*args, **kwargs):
        nonlocal calls
        calls += 1
        if calls == 1:
            raise RuntimeError("Synthetic transient failure after item saved")
        return award(*args, **kwargs)

    monkeypatch.setattr(collections, "award_verified_event", fail_once)
    with pytest.raises(RuntimeError, match="Synthetic transient"):
        http.post("/items", json=payload("manga"))
    assert db.doc(UID, "manga_12").get().exists
    assert user.data["totalXp"] == 0
    retry = http.post("/items", json=payload("manga"))
    assert retry.status_code == 200
    assert retry.json()["gamification"]["awardedXp"] == 12
    assert user.data["totalManga"] == 1
    total = user.data["totalXp"]
    assert http.post("/items", json=payload("manga")).status_code == 200
    assert user.data["totalXp"] == total


def test_prior_legacy_xp_ledger_is_preserved(qa):
    http, db, user = qa
    db.doc(UID, "anime_12").set({
        "id": "anime_12", "userId": UID, "contentId": "12",
        "contentType": "anime", "watchlist": True,
    })
    user.set({"totalXp": 17, "totalAnime": 1}, merge=True)
    user.collection("xpHistory").document(rewards.event_document_id("collection_item", "anime_12")).set({
        "awardedXp": 10, "source": "collection_item", "sourceId": "anime_12", "createdAt": NOW,
    })
    assert http.post("/items", json=payload("anime", watchlist=True)).status_code == 200
    assert user.data["totalXp"] == 17
    transition = http.put("/items/anime_12", json={"watchlist": False})
    assert transition.status_code == 200
    assert transition.json()["gamification"]["awardedXp"] == 10
    assert user.data["totalAnime"] == 1
    assert profile_event(user, "collection_item", "anime_12").to_dict()["awardedXp"] == 10


def test_partial_collection_does_not_mask_account_deletion(monkeypatch):
    from fastapi import HTTPException
    import pytest
    from app.api.v1.endpoints import collections

    def deletion(*args):
        raise HTTPException(status_code=409, detail="Account deletion in progress")

    monkeypatch.setattr(collections, "_award_collection_progression", deletion)
    with pytest.raises(HTTPException) as error:
        collections._saved_item_progression("synthetic", "movie_42", {"watchlist": False})
    assert error.value.status_code == 409
    assert error.value.detail == "Account deletion in progress"


def test_unresolved_saved_rewatch_marker_is_not_reported_confirmed(monkeypatch):
    from app.api.v1.endpoints import collections

    monkeypatch.setattr(collections, "_award_pending_rewatch", lambda *args: {})
    monkeypatch.setattr(collections, "_award_collection_progression",
                        lambda *args: {"gamification": None, "new_badges": []})
    result = collections._saved_item_progression(
        "synthetic", "movie_42", {"watchlist": False, "rewatchCount": 1, "rewatchPendingIndex": 1},
    )
    assert result["progression_status"] == "retry_pending"
    assert result["rewatchPendingIndex"] == 1
