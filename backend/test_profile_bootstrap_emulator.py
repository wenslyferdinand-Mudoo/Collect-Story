"""Backend profile bootstrap must align with the canonical client schema."""
from concurrent.futures import ThreadPoolExecutor
import os
from uuid import uuid4

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from app.api.v1.endpoints import users, gamification
from app.core.config import settings
from app.core.firebase import FirestoreService

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
    reason="loopback demo Firestore required",
)


@pytest.fixture
def qa(monkeypatch):
    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    service = FirestoreService()
    uid = f"synthetic-bootstrap-{uuid4().hex}"
    ref = service.db.collection("users").document(uid)
    monkeypatch.setattr(users, "get_db_service", lambda: service)
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: service.db)
    app = FastAPI()
    app.include_router(users.router, prefix="/users")
    app.include_router(gamification.router, prefix="/progression")
    owner = {"id": uid, "email": "synthetic@example.invalid"}
    app.dependency_overrides[users.get_current_user] = lambda: owner
    app.dependency_overrides[gamification.get_current_firebase_user] = lambda: owner
    try:
        with TestClient(app) as http:
            yield ref, http, service
    finally:
        ref.delete()


def test_backend_new_profile_is_canonical_and_supports_progression_immediately(qa):
    ref, http, _ = qa
    profile = http.get("/users/me")
    assert profile.status_code == 200
    saved = ref.get().to_dict()
    assert saved["id"] == ref.id
    assert saved["email"] == "synthetic@example.invalid"
    assert saved["totalXp"] == 0 and saved["currentLevel"] == 1
    assert saved["levelTitle"] == "Beginner Watcher"
    assert saved["isPremium"] is False
    assert saved["currentStreak"] == saved["longestStreak"] == 0
    assert all(saved[field] == 0 for field in (
        "totalMovies", "totalSeries", "totalAnime", "totalManga", "totalComics", "totalWatchTimeMinutes",
    ))
    assert saved["favoriteGenres"] == [] and saved["preferences"] == {"timezone": "UTC"}
    assert saved["createdAt"] == saved["lastLoginAt"]
    stats = http.get("/progression/stats")
    assert stats.status_code == 200
    assert stats.json()["total_xp"] == 0


def test_bootstrap_cannot_accept_privileged_values_even_from_internal_caller(qa):
    ref, _, service = qa
    service.create_user_doc(ref.id, {"id": "wrong-owner", "email": "synthetic@example.invalid",
                                    "totalXp": 900, "isPremium": True, "currentLevel": 9})
    saved = ref.get().to_dict()
    assert saved["id"] == ref.id
    assert saved["totalXp"] == 0 and saved["currentLevel"] == 1
    assert saved["isPremium"] is False


def test_existing_profile_is_not_overwritten_or_reinitialized(qa):
    ref, http, service = qa
    existing = {"id": ref.id, "totalXp": 420, "currentLevel": 2,
                "preferences": {"timezone": "America/Port-au-Prince", "legacy": "keep"},
                "isPremium": True, "historical": {"value": 42}}
    ref.set(existing)
    service.create_user_doc(ref.id, {"email": "other@example.invalid"})
    assert ref.get().to_dict() == existing
    assert http.get("/users/me").json() == existing


def test_concurrent_bootstrap_keeps_single_creation_timestamp(qa):
    ref, _, service = qa
    with ThreadPoolExecutor(max_workers=3) as pool:
        profiles = list(pool.map(lambda _: service.create_user_doc(
            ref.id, {"email": "synthetic@example.invalid"}), range(3)))
    saved = ref.get().to_dict()
    assert all(profile["createdAt"] == saved["createdAt"] for profile in profiles)
    assert saved["totalXp"] == 0


def test_first_activity_creates_complete_canonical_profile(qa):
    ref, http, _ = qa
    response = http.post("/progression/record-activity")
    assert response.status_code == 200, response.text
    saved = ref.get().to_dict()
    assert saved["id"] == ref.id
    assert saved["currentStreak"] == 1
    assert saved["totalXp"] == 0 and saved["currentLevel"] == 1
    assert saved["isPremium"] is False
    assert http.get("/progression/stats").status_code == 200


def test_first_verified_reward_creates_complete_profile(qa):
    from app.services.authoritative_gamification import award_verified_event

    ref, http, _ = qa
    result = award_verified_event(ref.id, "verified", "synthetic", 10)
    assert result["awardedXp"] == 10
    saved = ref.get().to_dict()
    assert saved["id"] == ref.id
    assert saved["totalXp"] == 10 and saved["currentLevel"] == 1
    assert saved["isPremium"] is False
    assert saved["currentStreak"] == 0
    assert http.get("/progression/stats").status_code == 200


def test_action_streak_confirmed_even_if_legacy_badges_need_review(qa):
    ref, http, _ = qa
    ref.set({"id": ref.id, "totalXp": 0, "currentLevel": 1,
             "badges": {"legacy": True}, "preferences": {"timezone": "UTC"}})
    response = http.post("/progression/record-activity")
    assert response.status_code == 200, response.text
    data = response.json()
    assert data["current_streak"] == 1
    assert data["badge_status"] == "reconciliation_required"
    assert data["new_badges"] == []
    assert data["next_activity_check_at"].endswith("+00:00")
    saved = ref.get().to_dict()
    assert saved["currentStreak"] == 1
    assert saved["badges"] == {"legacy": True}
    retry = http.post("/progression/record-activity")
    assert retry.status_code == 200
    assert retry.json()["counted_today"] is True
    assert ref.get().to_dict() == saved
