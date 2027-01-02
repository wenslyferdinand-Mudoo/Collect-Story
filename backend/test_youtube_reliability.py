"""Synthetic YouTube response integrity and bounded cache checks."""
import os
import asyncio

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
from app.api.v1.endpoints import youtube
from app.services import youtube_service as module

VIDEO_ID = "QaVideo1234"


@pytest.fixture
def qa(monkeypatch):
    module._cache.clear()
    service = module.YouTubeService()
    original = httpx.AsyncClient
    state = {"search_status": 200, "details_status": 200, "search_items": True, "calls": []}

    def handler(request):
        path = request.url.path
        state["calls"].append(path)
        if path.endswith("/search"):
            if state["search_status"] != 200:
                return httpx.Response(state["search_status"], json={})
            return httpx.Response(200, json={"items": [
                {"id": {"videoId": VIDEO_ID}, "snippet": {"title": "Synthetic trailer"}}
            ] if state["search_items"] else []})
        if state["details_status"] != 200:
            return httpx.Response(state["details_status"], json={})
        return httpx.Response(200, json={"items": [
            {"id": VIDEO_ID, "snippet": {"title": "Synthetic trailer"},
             "contentDetails": {"duration": "PT2M30S"}, "statistics": {"viewCount": "9"}}
        ]})

    monkeypatch.setattr(httpx, "AsyncClient", lambda *a, **kw: original(transport=httpx.MockTransport(handler), **kw))
    monkeypatch.setattr(youtube, "youtube_service", service)
    app = FastAPI()
    app.include_router(youtube.router)
    app.dependency_overrides[youtube.get_current_firebase_user] = lambda: {"id": "synthetic"}
    with TestClient(app) as http:
        yield http, service, state
    module._cache.clear()


def test_upstream_search_outage_is_not_successful_empty_results(qa):
    http, _, state = qa
    state["search_status"] = 403
    assert http.get("/trailer", params={"title": "Synthetic"}).status_code == 503
    state["search_status"] = 200
    state["search_items"] = False
    assert http.get("/trailer", params={"title": "Synthetic"}).json()["results"] == []
    calls = len(state["calls"])
    assert http.get("/trailer", params={"title": "Synthetic"}).json()["results"] == []
    assert len(state["calls"]) == calls


def test_single_video_details_are_a_valid_owner_visible_object(qa):
    http, _, _ = qa
    response = http.get("/video/" + VIDEO_ID)
    assert response.status_code == 200
    assert response.json()["videoId"] == VIDEO_ID
    assert response.json()["duration"] == "2:30"
    assert response.json()["viewCount"] == "9"


def test_partial_enrichment_preserves_search_without_fake_counts_or_caching(qa):
    http, _, state = qa
    state["details_status"] = 503
    response = http.get("/trailer", params={"title": "Synthetic"})
    assert response.status_code == 200
    item = response.json()["results"][0]
    assert item["viewCount"] is None and item["likeCount"] is None
    assert item["detailsConfirmed"] is False
    state["details_status"] = 200
    response = http.get("/trailer", params={"title": "Synthetic"})
    assert response.json()["results"][0]["detailsConfirmed"] is True
    assert response.json()["results"][0]["viewCount"] == "9"


def test_cache_is_bounded_even_with_distinct_search_keys(qa):
    _, service, _ = qa
    for index in range(600):
        service._set_cache(str(index), {"synthetic": index})
    assert len(module._cache) <= 256


def test_invalid_video_id_never_consumes_provider_quota(qa):
    http, _, state = qa
    assert http.get("/video/invalid").status_code == 422
    assert state["calls"] == []


def test_single_video_failure_is_not_not_found(qa):
    http, _, state = qa
    state["details_status"] = 403
    assert http.get("/video/" + VIDEO_ID).status_code == 503
