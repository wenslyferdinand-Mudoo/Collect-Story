"""Provider errors, cache isolation and fail-closed metadata identity."""
import os
import hashlib
from unittest.mock import AsyncMock

os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

import httpx
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from app.api.v1.endpoints import content, youtube
from app.core.config import settings


class Cache:
    def __init__(self):
        self.cached = None
        self.fail_read = False
        self.fail_write = False
        self.writes = []

    def get_cached_content(self, content_id, content_type):
        if self.fail_read:
            raise RuntimeError("SYNTHETIC_PRIVATE_CACHE")
        return self.cached

    def cache_content(self, content_id, content_type, value):
        if self.fail_write:
            raise RuntimeError("SYNTHETIC_PRIVATE_CACHE")
        self.writes.append((content_id, content_type, value))


@pytest.fixture
def qa(monkeypatch):
    cache = Cache()
    query = "query ($id: Int) { Media(id: $id, type: ANIME) { id } }"
    monkeypatch.setattr(settings, "ANILIST_PROXY_QUERY_HASHES", hashlib.sha256(query.encode()).hexdigest())
    tmdb, ani, yt = AsyncMock(), AsyncMock(), AsyncMock()
    monkeypatch.setattr(content, "tmdb_service", tmdb)
    monkeypatch.setattr(content, "anilist_service", ani)
    monkeypatch.setattr(content, "get_db_service", lambda: cache)
    monkeypatch.setattr(youtube, "youtube_service", yt)
    app = FastAPI()
    app.include_router(content.router)
    app.include_router(youtube.router, prefix="/youtube")
    app.dependency_overrides[content.get_current_firebase_user] = lambda: {"id": "synthetic"}
    with TestClient(app) as http:
        yield http, cache, tmdb, ani, yt


def test_confirmed_title_is_available_despite_cache_failures(qa):
    http, cache, tmdb, _, _ = qa
    cache.fail_read = cache.fail_write = True
    tmdb.get_movie_details.return_value = {"id": 42, "title": "Synthetic Movie"}
    result = http.get("/movie/42")
    assert result.status_code == 200
    assert result.json()["id"] == 42
    assert tmdb.get_movie_details.await_count == 1


def test_wrong_cache_identity_cannot_replace_requested_title(qa):
    http, cache, tmdb, _, _ = qa
    cache.cached = {"id": 99, "title": "Wrong title"}
    tmdb.get_movie_details.return_value = {"id": 42, "title": "Synthetic Movie"}
    assert http.get("/movie/42").json()["id"] == 42
    assert cache.writes[0][0:2] == ("42", "movie")


def test_provider_failure_never_claims_not_found_or_reveals_raw_exception(qa):
    http, _, tmdb, ani, yt = qa
    marker = "SYNTHETIC_PRIVATE_UPSTREAM"
    for method in ("get_movie_details", "get_genres", "_make_request", "get_similar", "proxy_request"):
        getattr(tmdb, method).side_effect = RuntimeError(marker)
    ani._make_request.side_effect = RuntimeError(marker)
    ani.get_anime_details.side_effect = RuntimeError(marker)
    yt.search_trailers.side_effect = RuntimeError(marker)
    for method, url, kwargs in [
        ("GET", "/movie/42", {}),
        ("GET", "/movie/genres", {}),
        ("GET", "/movie/42/credits", {}),
        ("GET", "/movie/42/similar", {}),
        ("GET", "/anime/42", {}),
        ("GET", "/internal/tmdb-proxy", {"params": {"endpoint": "movie/42"}}),
        ("POST", "/internal/anilist-proxy", {"params": {"query": "query ($id: Int) { Media(id: $id, type: ANIME) { id } }"}}),
        ("GET", "/youtube/trailer", {"params": {"title": "Synthetic"}}),
    ]:
        response = http.request(method, url, **kwargs)
        assert response.status_code == 503, (url, response.status_code)
        assert marker not in response.text

    request = httpx.Request("GET", "https://synthetic.example.invalid/?key=" + marker)
    tmdb.get_movie_details.side_effect = httpx.HTTPStatusError(
        marker, request=request, response=httpx.Response(404, request=request),
    )
    response = http.get("/movie/42")
    assert response.status_code == 404
    assert marker not in response.text


def test_invalid_provider_identity_is_not_cached(qa):
    http, cache, tmdb, ani, _ = qa
    tmdb.get_movie_details.return_value = {"id": 43, "title": "Wrong ID"}
    assert http.get("/movie/42").status_code == 503
    ani.get_anime_details.return_value = {"id": 42, "title": "Wrong type", "type": "manga"}
    assert http.get("/anime/42").status_code == 503
    assert cache.writes == []


@pytest.mark.asyncio
async def test_anilist_only_explicit_null_media_means_not_found(monkeypatch):
    from app.services.anilist_service import AniListService, AniListContentNotFound
    service = AniListService()
    fake = AsyncMock(return_value={"data": {"Media": None}})
    monkeypatch.setattr(service, "_make_request", fake)
    with pytest.raises(AniListContentNotFound):
        await service.get_anime_details(42)
    fake.return_value = {"data": {}}
    with pytest.raises(RuntimeError):
        await service.get_anime_details(42)
