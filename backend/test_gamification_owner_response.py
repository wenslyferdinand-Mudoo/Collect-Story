"""Owner identity accompanies authoritative private progression snapshots."""
import os

os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import gamification
from test_lot_b_authoritative import FakeClient


def test_private_progression_response_has_current_authenticated_owner(monkeypatch):
    db = FakeClient()
    db.collection("users").document("synthetic-a").set({
        "totalXp": 200, "currentLevel": 1,
        "badges": [{"id": "synthetic"}],
    })
    db.collection("users").document("synthetic-b").set({"totalXp": 20, "currentLevel": 1})
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: db)
    monkeypatch.setattr(gamification, "get_xp_history", lambda uid, limit: [{"source": uid}])
    app = FastAPI()
    app.include_router(gamification.router)
    owner = {"id": "synthetic-a"}
    app.dependency_overrides[gamification.get_current_firebase_user] = lambda: owner
    with TestClient(app) as http:
        assert http.get("/stats").json()["userId"] == "synthetic-a"
        assert http.get("/stats").json()["total_xp"] == 200
        assert http.get("/xp-history").json()["userId"] == "synthetic-a"
        assert http.get("/badges/my").json()["userId"] == "synthetic-a"
        owner["id"] = "synthetic-b"
        assert http.get("/stats").json()["userId"] == "synthetic-b"
        assert http.get("/stats").json()["total_xp"] == 20
        assert http.get("/xp-history").json()["events"] == [{"source": "synthetic-b"}]
        assert http.get("/badges/my").json()["badges"] == []


def test_badge_progress_uses_authoritative_qualification_counters(monkeypatch):
    db = FakeClient()
    db.collection("users").document("synthetic-a").set({
        "totalMovies": 2, "totalAnime": 1, "perfectQuizCount": 1,
        "totalReviews": 5, "currentStreak": 3, "currentLevel": 2, "totalXp": 300,
    })
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: db)
    app = FastAPI()
    app.include_router(gamification.router)
    app.dependency_overrides[gamification.get_current_firebase_user] = lambda: {"id": "synthetic-a"}
    with TestClient(app) as http:
        progress = http.get("/stats").json()["badge_progress"]
        assert progress["first_watch"]["current"] == 3
        assert progress["cinema_explorer"] == {"current": 2, "target": 5, "max_bonus": 25}
        assert progress["quiz_wizard"] == {"current": 1, "target": 10, "max_bonus": 100}
        assert progress["streak_7"]["current"] == 3
        assert "genre_diversifier" not in progress
