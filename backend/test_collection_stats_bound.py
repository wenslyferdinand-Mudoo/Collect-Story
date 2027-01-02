"""Collection aggregate contract: synthetic data and isolated emulator only."""
import os
from datetime import datetime, timezone

os.environ.setdefault("ENV", "testing")
os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from app.api.v1.endpoints import collections

UID = "synthetic-collection-stats-owner"


class Store:
    def __init__(self, rows):
        self.rows = rows
        self.calls = []

    def get_all_user_collections(self, uid):
        self.calls.append((uid, None))
        return self.rows

    def get_collection_stat_rows(self, uid, limit):
        self.calls.append((uid, limit))
        return self.rows[:limit]


def client_for(monkeypatch, store):
    monkeypatch.setattr(collections, "get_db_service", lambda: store)
    app = FastAPI()
    app.include_router(collections.router)
    app.dependency_overrides[collections.get_current_firebase_user] = lambda: {"id": UID}
    return TestClient(app, raise_server_exceptions=False)


def test_stats_rejects_large_collection_without_returning_partial_total(monkeypatch):
    monkeypatch.setattr(collections, "COLLECTION_STATS_MAX_ITEMS", 2, raising=False)
    store = Store([{"contentType": "movie"}] * 4)
    with client_for(monkeypatch, store) as http:
        res = http.get("/stats")
    assert res.status_code == 422
    assert store.calls == [(UID, 3)]
    assert "total_items" not in res.json()


def test_stats_unknown_ratings_are_not_zero_and_no_unbounded_read(monkeypatch):
    store = Store([{"contentType": "movie", "rating": "adoré"}, {"contentType": "anime"}])
    with client_for(monkeypatch, store) as http:
        res = http.get("/stats")
    assert res.status_code == 200
    assert res.json()["average_rating"] is None
    assert res.json()["rating_count"] == 0
    assert res.json()["favorite_genres_confirmed"] is False
    assert store.calls == [(UID, collections.COLLECTION_STATS_MAX_ITEMS + 1)]


def test_stats_ignores_malformed_ratings_and_normalizes_legacy_type(monkeypatch):
    store = Store([
        {"contentType": "series", "rating": 8},
        {"contentType": "tv", "rating": 6.5},
        {"contentType": "movie", "rating": True},
        {"contentType": "manga", "rating": float("nan")},
        {"contentType": "anime", "rating": 12},
        {"contentType": {"malformed": True}, "rating": -1},
    ])
    with client_for(monkeypatch, store) as http:
        res = http.get("/stats")
    assert res.status_code == 200
    body = res.json()
    assert body["total_items"] == 6
    assert body["by_type"] == {"tv": 2, "movie": 1, "manga": 1, "anime": 1, "unknown": 1}
    assert body["rating_count"] == 2
    assert body["average_rating"] == 7.2


@pytest.mark.skipif(os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
                    reason="isolated loopback demo emulator required")
def test_real_projection_includes_legacy_missing_date_and_excludes_other_owner(monkeypatch):
    from app.core.config import settings
    from app.core.firebase import FirestoreService, get_firestore_client

    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    db = get_firestore_client()
    own = db.collection("users").document(UID).collection("collection")
    foreign = db.collection("users").document("synthetic-collection-stats-other").collection("collection")
    own.document("movie_1").set({"userId": UID, "contentType": "movie", "rating": 8,
                                 "review": "private synthetic review",
                                 "addedAt": datetime.now(timezone.utc)})
    own.document("series_2").set({"userId": UID, "contentType": "series", "rating": "aimé",
                                  "review": "synthetic legacy review"})
    foreign.document("anime_1").set({"userId": "synthetic-collection-stats-other", "contentType": "anime", "rating": 10})
    try:
        store = FirestoreService()
        rows = store.get_collection_stat_rows(UID, limit=3)
        assert len(rows) == 2
        assert all(set(row) <= {"contentType", "rating"} for row in rows)
        with client_for(monkeypatch, store) as http:
            response = http.get("/stats")
        assert response.status_code == 200
        assert response.json()["total_items"] == 2
        assert response.json()["by_type"] == {"movie": 1, "tv": 1}
        assert response.json()["average_rating"] == 8
    finally:
        for doc in own.stream():
            doc.reference.delete()
        for doc in foreign.stream():
            doc.reference.delete()
