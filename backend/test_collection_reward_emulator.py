"""Opt-in integration tests, restricted to a loopback Firestore demo emulator."""
import os
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone, timedelta
from uuid import uuid4

import pytest

from test_collection_reward_contract import payload
from app.api.v1.endpoints import collections
from app.core import firebase
from app.services import authoritative_gamification as rewards

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_COLLECTION_REWARD_EMULATOR") != "1",
    reason="requires isolated Firestore demo emulator",
)


@pytest.fixture
def emulator(monkeypatch):
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client

    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    # Explicit project and anonymous credentials; this suite cannot access
    # the real collect-story project or a production Firestore endpoint.
    firestore = Client(project="demo-collect-story-xp", credentials=AnonymousCredentials(), database="default")
    assert firestore.project == "demo-collect-story-xp"
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: firestore)
    monkeypatch.setattr(rewards, "get_firestore_client", lambda: firestore)
    service = firebase.FirestoreService()
    monkeypatch.setattr(collections, "get_db_service", lambda: service)

    async def network_forbidden(*args, **kwargs):
        raise AssertionError("External provider must not be accessed")

    for client, method in (
        (collections.tmdb_service, "get_movie_details"),
        (collections.tmdb_service, "get_tv_details"),
        (collections.anilist_service, "get_anime_details"),
        (collections.anilist_service, "get_manga_details"),
    ):
        monkeypatch.setattr(client, method, network_forbidden)

    uid = f"synthetic-xp-{uuid4().hex}"
    user = firestore.collection("users").document(uid)
    user.set({"id": uid, "totalXp": 0, "currentLevel": 1})
    cache = firestore.collection("contentCache").document("anime_42")
    cache.set({"content": {"id": 42, "title": "Synthetic anime"}, "cachedAt": datetime.now(timezone.utc), "ttl": 3600})
    try:
        yield user, service
    finally:
        firestore.recursive_delete(user)
        cache.delete()
        firestore.close()


def _run_http(uid, method, path, data=None):
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    app = FastAPI()
    app.include_router(collections.router)
    app.dependency_overrides[collections.get_current_firebase_user] = lambda: {"id": uid}
    with TestClient(app) as http:
        return http.request(method, path, json=data)


def test_firestore_wishlist_and_concurrent_transition_award_once(emulator):
    user, _ = emulator
    uid = user.id
    saved = _run_http(uid, "POST", "/items", payload("anime", "42", True, memoryTag="tag", review="review"))
    assert saved.status_code == 200, saved.text
    assert user.get().to_dict()["totalXp"] == 0
    assert list(user.collection("xpHistory").stream()) == []

    # Concurrent POST replay must keep the existing wishlist state.
    with ThreadPoolExecutor(max_workers=3) as pool:
        posts = list(pool.map(lambda _: _run_http(uid, "POST", "/items", payload("anime", "42")), range(3)))
    assert all(r.status_code == 200 and r.json()["watchlist"] is True for r in posts)
    assert user.get().to_dict()["totalXp"] == 0

    # True Firestore transactions with the same deterministic award IDs.
    with ThreadPoolExecutor(max_workers=4) as pool:
        updates = list(pool.map(
            lambda _: _run_http(uid, "PUT", "/items/anime_42", {"watchlist": False}),
            range(4),
        ))
    assert all(r.status_code == 200 for r in updates), [(r.status_code, r.text[:500]) for r in updates if r.status_code != 200]
    profile = user.get().to_dict()
    assert profile["totalAnime"] == profile["totalReviews"] == profile["totalMemoryTags"] == 1
    assert profile["totalXp"] == 12 + 8 + 7 + 10 + 15  # base, metadata, first-watch and anime badges
    event_map = {d.to_dict()["source"]: d.to_dict() for d in user.collection("xpHistory").stream()
                 if d.to_dict()["source"] != "badge_unlock"}
    assert set(event_map) == {"collection_item", "collection_review", "collection_memory_tag"}
    assert event_map["collection_item"]["awardedXp"] == 12
    item = user.collection("collection").document("anime_42").get().to_dict()
    assert item["reviewXpAwarded"] is item["memoryTagXpAwarded"] is True
    assert _run_http(uid, "PUT", "/items/anime_42", {"watchlist": True}).status_code == 200
    assert _run_http(uid, "PUT", "/items/anime_42", {"watchlist": False}).status_code == 200
    assert user.get().to_dict()["totalXp"] == profile["totalXp"]


def test_firestore_saved_state_guards_against_stale_snapshot(emulator):
    user, service = emulator
    uid = user.id
    saved = service.create_collection(uid, {
        "contentType": "anime", "contentId": "42", "watchlist": False, "review": "synthetic",
    })
    service.update_collection(uid, "anime_42", {"watchlist": True})
    outcome = collections._award_collection_progression(uid, "anime_42", saved)
    assert outcome["gamification"] is None
    assert user.get().to_dict()["totalXp"] == 0
    assert list(user.collection("xpHistory").stream()) == []


def test_stale_watched_snapshot_cannot_unlock_streak_badge_for_watchlist(emulator):
    user, service = emulator
    uid = user.id
    user.set({
        "currentStreak": 6,
        "longestStreak": 6,
        "lastActivityDate": datetime.now(timezone.utc) - timedelta(days=1),
        "preferences": {"timezone": "UTC"},
    }, merge=True)
    saved = service.create_collection(uid, {
        "contentType": "anime", "contentId": "42", "watchlist": False,
    })
    service.update_collection(uid, "anime_42", {"watchlist": True})
    before = user.get().to_dict()
    result = collections._award_collection_progression(uid, "anime_42", saved)
    assert result["gamification"] is None
    assert result["new_badges"] == []
    assert user.get().to_dict() == before
    assert list(user.collection("xpHistory").stream()) == []


def test_rewatch_wishlist_jumps_and_concurrent_single_increment(emulator):
    user, _ = emulator
    uid = user.id
    assert _run_http(uid, "POST", "/items", payload("anime", "42", True)).status_code == 200
    assert _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1}).status_code == 200
    assert user.get().to_dict()["totalXp"] == 0
    assert _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 10000}).status_code == 422
    assert _run_http(uid, "PUT", "/items/anime_42", {"watchlist": False}).status_code == 200
    before = user.get().to_dict()["totalXp"]
    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(
            lambda _: _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 2, "isRewatched": True}),
            range(4),
        ))
    assert all(r.status_code == 200 for r in results), [r.text for r in results]
    assert user.get().to_dict()["totalXp"] == before + 5
    item = user.collection("collection").document("anime_42").get().to_dict()
    assert item["rewatchCount"] == 2 and item["rewatch2XpAwarded"] is True
    assert "rewatchPendingIndex" not in item
    events = [d.to_dict() for d in user.collection("xpHistory").stream()
              if d.to_dict()["source"] == "collection_rewatch"]
    assert len(events) == 1 and events[0]["sourceId"] == "anime_42:2" and events[0]["awardedXp"] == 5


def test_rewatch_retry_recovers_interrupted_pending_reward(emulator, monkeypatch):
    user, _ = emulator
    uid = user.id
    assert _run_http(uid, "POST", "/items", payload("anime", "42")).status_code == 200
    before = user.get().to_dict()["totalXp"]
    original = collections.award_verified_event

    def interrupted(*args, **kwargs):
        if args[1] == "collection_rewatch":
            raise RuntimeError("synthetic interruption")
        return original(*args, **kwargs)

    monkeypatch.setattr(collections, "award_verified_event", interrupted)
    with pytest.raises(RuntimeError, match="synthetic interruption"):
        _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1})
    item_ref = user.collection("collection").document("anime_42")
    assert item_ref.get().to_dict()["rewatchPendingIndex"] == 1
    assert user.get().to_dict()["totalXp"] == before
    monkeypatch.setattr(collections, "award_verified_event", original)
    assert _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 2}).status_code == 422
    assert _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1}).status_code == 200
    assert user.get().to_dict()["totalXp"] == before + 5
    assert "rewatchPendingIndex" not in item_ref.get().to_dict()


def test_saved_collection_reports_progression_reconciliation_and_retry(emulator):
    user, _ = emulator
    uid = user.id
    user.set({"totalXp": "legacy-unknown"}, merge=True)
    result = _run_http(uid, "POST", "/items", payload("anime", "42", False))
    assert result.status_code == 200, result.text
    assert result.json()["id"] == "anime_42"
    assert result.json()["progression_status"] == "reconciliation_required"
    assert result.json()["gamification"] is None
    assert user.collection("collection").document("anime_42").get().exists
    assert list(user.collection("xpHistory").stream()) == []
    assert user.get().to_dict()["totalXp"] == "legacy-unknown"
    # Explicit synthetic repair; never automatic.
    user.set({"totalXp": 0}, merge=True)
    retry = _run_http(uid, "PUT", "/items/anime_42", {"watchlist": False})
    assert retry.status_code == 200
    assert retry.json()["progression_status"] == "confirmed"
    assert retry.json()["gamification"]["awardedXp"] == 12
    profile = user.get().to_dict()
    assert profile["totalXp"] == 12 + 10 + 15
    repeated = _run_http(uid, "PUT", "/items/anime_42", {"watchlist": False})
    assert repeated.status_code == 200
    assert user.get().to_dict()["totalXp"] == profile["totalXp"]


def test_pending_rewatch_is_not_lost_or_rewarded_twice(emulator):
    user, _ = emulator
    uid = user.id
    assert _run_http(uid, "POST", "/items", payload("anime", "42", False)).status_code == 200
    before = user.get().to_dict()["totalXp"]
    user.set({"totalXp": "legacy-unknown"}, merge=True)
    result = _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1})
    assert result.status_code == 200, result.text
    assert result.json()["progression_status"] == "reconciliation_required"
    assert result.json()["rewatchPendingIndex"] == 1
    assert result.json()["rewatchCount"] == 1
    user.set({"totalXp": before}, merge=True)
    retry = _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1})
    assert retry.status_code == 200
    assert retry.json()["progression_status"] == "confirmed"
    assert "rewatchPendingIndex" not in retry.json()
    assert retry.json()["rewatchCount"] == 1
    assert user.get().to_dict()["totalXp"] == before + rewards.REWATCH_XP
    again = _run_http(uid, "PUT", "/items/anime_42", {"rewatchCount": 1})
    assert again.status_code == 200
    assert user.get().to_dict()["totalXp"] == before + rewards.REWATCH_XP
