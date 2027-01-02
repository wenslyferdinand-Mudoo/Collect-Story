"""Catalogue fallback must be bounded, truthful and based on actual metadata."""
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
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import content


class Doc:
    def __init__(self, item):
        self.item = item
    def to_dict(self):
        return self.item


class Cache:
    def __init__(self):
        self.bound = None
        self.filter = None
        self.streamed = 0
        self.docs = [
            {"contentType": "movie", "content": {"id": 1, "title": "Cached", "popularity": 3}},
            {"contentType": "tv", "content": {"id": 2, "name": "Series", "popularity": 4}},
        ]

    def collection(self, name):
        assert name == "contentCache"
        return self

    def where(self, field, operation, value):
        assert field == "contentType" and operation == "=="
        self.filter = value
        return self

    def limit(self, n):
        self.bound = n
        return self

    def stream(self):
        self.streamed += 1
        return (Doc(item) for item in self.docs if self.filter is None or item["contentType"] == self.filter)


@pytest.fixture
def qa(monkeypatch):
    cache = Cache()
    tmdb, ani = AsyncMock(), AsyncMock()
    for method in ("get_trending", "get_popular", "get_top_rated", "discover"):
        getattr(tmdb, method).side_effect = RuntimeError("synthetic outage")
    ani.get_popular_anime.return_value = []
    monkeypatch.setattr(content, "tmdb_service", tmdb)
    monkeypatch.setattr(content, "anilist_service", ani)
    monkeypatch.setattr(content, "get_db_service", lambda: type("Store", (), {"db": cache})())
    app = FastAPI()
    app.include_router(content.router)
    app.dependency_overrides[content.get_current_firebase_user] = lambda: {"id": "synthetic"}
    with TestClient(app) as http:
        yield http, cache


def test_cache_fallback_is_bounded_and_filtered_before_read(qa):
    http, cache = qa
    response = http.get("/popular", params={"media_type": "movie"})
    assert response.status_code == 200
    assert response.json()["fallback"] is True
    assert cache.filter == "movie"
    assert cache.bound is not None and cache.bound <= 100
    assert [item["id"] for item in response.json()["results"]] == [1]


def test_empty_cache_outage_and_unsupported_fallback_page_are_not_success(qa):
    http, cache = qa
    cache.docs = []
    assert http.get("/popular").status_code == 503
    cache.docs = [{"contentType": "movie", "content": {"id": 1, "title": "Cached"}}]
    assert http.get("/popular", params={"page": 2}).status_code == 503


def test_discovery_filters_not_replaced_by_unrelated_cached_results(qa):
    http, cache = qa
    result = http.get("/discover", params={"media_type": "movie", "year": 2027})
    assert result.status_code == 503
    assert cache.streamed == 0


def test_anilist_partial_date_never_fabricates_january_first():
    item = content._normalize_anilist_for_catalog({
        "id": 42, "type": "anime", "title": "Synthetic", "start_date": {"year": 2027},
    })
    assert item["release_date"] is None
    assert item["start_date"]["year"] == 2027


def test_trending_does_not_publish_people_or_relabel_wrong_type(qa, monkeypatch):
    http, _ = qa
    tmdb = AsyncMock()
    tmdb.get_trending.return_value = {"results": [
        {"id": 1, "title": "Film", "media_type": "movie"},
        {"id": 2, "name": "Person", "media_type": "person"},
        {"id": 3, "name": "Series", "media_type": "tv"},
    ]}
    monkeypatch.setattr(content, "tmdb_service", tmdb)
    response = http.get("/trending")
    assert response.status_code == 200
    assert [row["id"] for row in response.json()["results"]] == [1, 3]
    assert response.json().get("partial", False) is False
    response = http.get("/trending", params={"media_type": "movie"})
    assert response.status_code == 200
    assert [row["id"] for row in response.json()["results"]] == [1]
    assert response.json()["partial"] is True


def test_invalid_nonempty_page_uses_explicit_fallback_or_503(qa, monkeypatch):
    http, cache = qa
    tmdb = AsyncMock()
    tmdb.get_popular.return_value = {"results": [{"id": 9, "title": None}, None]}
    monkeypatch.setattr(content, "tmdb_service", tmdb)
    response = http.get("/popular")
    assert response.status_code == 200
    assert response.json()["fallback"] is True
    assert [row["id"] for row in response.json()["results"]] == [1]
    cache.docs = []
    assert http.get("/popular").status_code == 503


@pytest.mark.asyncio
@pytest.mark.parametrize("method", ["get_trending_anime", "get_popular_anime"])
async def test_anilist_browse_distinguishes_malformed_page_from_legitimate_empty(monkeypatch, method):
    from app.services.anilist_service import AniListService
    service = AniListService()
    fake = AsyncMock(return_value={"data": {"Page": {}}})
    monkeypatch.setattr(service, "_make_request", fake)
    with pytest.raises(RuntimeError):
        await getattr(service, method)()
    fake.return_value = {"data": {"Page": {"media": []}}}
    assert await getattr(service, method)() == []
