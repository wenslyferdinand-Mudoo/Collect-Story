"""Synthetic upstream search tests: no network or real user data."""
import os
from unittest.mock import AsyncMock

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import content, search


@pytest.fixture
def qa(monkeypatch):
    tmdb = AsyncMock()
    ani = AsyncMock()
    tmdb.search.return_value = {"results": []}
    ani.search.return_value = []
    for routes in (content, search):
        monkeypatch.setattr(routes, "tmdb_service", tmdb)
        monkeypatch.setattr(routes, "anilist_service", ani)
    app = FastAPI()
    app.include_router(content.router, prefix="/content")
    app.include_router(search.router, prefix="/search")
    app.dependency_overrides[content.get_current_firebase_user] = lambda: {"id": "synthetic"}
    with TestClient(app) as http:
        yield http, tmdb, ani


def test_one_source_failure_not_reported_as_no_results(qa):
    http, tmdb, _ = qa
    tmdb.search.side_effect = RuntimeError("synthetic outage")
    response = http.get("/content/search", params={"query": "test", "media_type": "movie"})
    assert response.status_code == 503
    assert "synthetic outage" not in response.text
    advanced = http.get("/search/", params={"q": "test", "type": "movie"})
    assert advanced.status_code == 503


def test_legitimate_empty_result_and_partial_search_are_distinct(qa):
    http, tmdb, ani = qa
    empty = http.get("/content/search", params={"query": "test", "media_type": "movie"})
    assert empty.status_code == 200
    assert empty.json()["results"] == []
    tmdb.search.side_effect = RuntimeError("offline")
    ani.search.return_value = [{"id": 42, "title": "Synthetic anime", "type": "anime"}]
    result = http.get("/content/search", params={"query": "test"})
    assert result.status_code == 200
    assert result.json()["partial"] is True
    assert result.json()["results"][0]["title"] == "Synthetic anime"


def test_anilist_normalized_title_suggestions_and_advanced_filters(qa):
    http, tmdb, ani = qa
    ani.search.return_value = [{"id": 42, "title": "Synthetic anime", "type": "anime"}]
    response = http.get("/search/suggestions", params={"q": "syn"})
    assert "Synthetic anime" in response.json()["suggestions"]
    tmdb.search.return_value = {"results": [
        {"id": 1, "title": "A", "release_date": "2025-01-01", "vote_average": 9, "genre_ids": [18]},
        {"id": 2, "title": "B", "release_date": "2027-01-01", "vote_average": 8, "genre_ids": [18]},
        {"id": 3, "title": "C", "release_date": "2027-01-01", "vote_average": 3, "genre_ids": [18]},
        {"id": 4, "title": "D", "release_date": "2027-01-01", "vote_average": 9, "genre_ids": [99]},
    ]}
    result = http.get("/search/", params={"q": "test", "type": "movie", "year": 2027, "min_rating": 7, "genre": "18"})
    assert [r["id"] for r in result.json()["results"]] == [2]


def test_category_suggestions_use_only_requested_provider(qa):
    http, tmdb, ani = qa
    ani.search.return_value = [{"id": 5, "title": "Synthetic manga", "type": "manga"}]
    result = http.get("/search/suggestions", params={"q": "m", "type": "manga"})
    assert result.status_code == 200
    assert result.json()["suggestions"] == ["Synthetic manga"]
    assert not tmdb.search.called
    ani.search.assert_awaited_once_with("m", "manga", 1)


def test_malformed_provider_and_whitespace_query_do_not_fake_success(qa):
    http, tmdb, _ = qa
    tmdb.search.return_value = {"unexpected": []}
    assert http.get("/content/search", params={"query": "test", "media_type": "movie"}).status_code == 503
    assert http.get("/search/", params={"q": "  ", "type": "movie"}).status_code == 422
    assert http.get("/search/suggestions", params={"q": "t", "type": "movie"}).status_code == 503


def test_nonempty_malformed_response_is_not_a_verified_empty_page(qa):
    http, tmdb, ani = qa
    tmdb.search.return_value = {"results": [None, {"id": "wrong", "title": "Malformed"}]}
    response = http.get("/content/search", params={"query": "test", "media_type": "movie"})
    assert response.status_code == 503
    async def by_type(_query, kind, _page):
        return [{"id": 42, "title": "Valid", "type": "anime"}] if kind == "anime" else []
    ani.search.side_effect = by_type
    response = http.get("/content/search", params={"query": "test"})
    assert response.status_code == 200
    assert response.json()["partial"] is True
    assert response.json()["unavailable_sources"] == ["tmdb"]


def test_mixed_malformed_rows_are_explicitly_partial(qa):
    http, tmdb, _ = qa
    tmdb.search.return_value = {"results": [
        {"id": 5, "title": "Valid"}, {"id": 6, "title": None}, None,
    ]}
    response = http.get("/content/search", params={"query": "test", "media_type": "movie"})
    assert response.status_code == 200
    assert [row["id"] for row in response.json()["results"]] == [5]
    assert response.json()["partial"] is True
    assert response.json()["incomplete_sources"] == ["tmdb:movie"]


def test_legitimate_people_and_explicitly_excluded_adult_results_are_not_outages(qa):
    http, tmdb, _ = qa
    tmdb.search.return_value = {"results": [
        {"id": 4, "name": "Synthetic person", "media_type": "person"},
        {"id": 5, "title": "Excluded", "media_type": "movie", "adult": True},
    ]}
    response = http.get("/content/search", params={"query": "test"})
    assert response.status_code == 200
    assert response.json()["results"] == []
    assert response.json()["partial"] is False
