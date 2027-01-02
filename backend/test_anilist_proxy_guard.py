"""No arbitrary provider GraphQL documents may spend server quota."""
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

from fastapi import FastAPI
from fastapi.testclient import TestClient
from app.core.config import settings
from app.api.v1.endpoints import content


def test_graphql_proxy_requires_exact_approved_document_and_bounded_variables(monkeypatch):
    service = AsyncMock()
    service._make_request.return_value = {"data": {"Media": {"id": 42}}}
    monkeypatch.setattr(content, "anilist_service", service)
    if hasattr(settings, "ANILIST_PROXY_QUERY_HASHES"):
        monkeypatch.setattr(settings, "ANILIST_PROXY_QUERY_HASHES", "")
    app = FastAPI()
    app.include_router(content.router)
    app.dependency_overrides[content.get_current_firebase_user] = lambda: {"id": "synthetic"}
    query = "query ($id: Int) { Media(id: $id, type: ANIME) { id } }"
    with TestClient(app) as http:
        assert http.post("/internal/anilist-proxy", params={"query": query}, json={"id": 42}).status_code == 403
        service._make_request.assert_not_awaited()
        monkeypatch.setattr(settings, "ANILIST_PROXY_QUERY_HASHES", hashlib.sha256(query.encode()).hexdigest())
        assert http.post("/internal/anilist-proxy", params={"query": query + " "}, json={"id": 42}).status_code == 403
        assert http.post("/internal/anilist-proxy", params={"query": query}, json={"id": 42, "page": 1000000}).status_code == 400
        assert http.post("/internal/anilist-proxy", params={"query": query}, json={"id": 42, "access_token": "synthetic"}).status_code == 400
        service._make_request.assert_not_awaited()
        result = http.post("/internal/anilist-proxy", params={"query": query}, json={"id": 42})
        assert result.status_code == 200
        service._make_request.assert_awaited_once_with(query, {"id": 42})


def test_even_approved_mutation_document_is_not_forwarded(monkeypatch):
    query = "mutation { SaveMediaListEntry(mediaId: 42, status: COMPLETED) { id } }"
    service = AsyncMock()
    monkeypatch.setattr(content, "anilist_service", service)
    monkeypatch.setattr(settings, "ANILIST_PROXY_QUERY_HASHES", hashlib.sha256(query.encode()).hexdigest())
    app = FastAPI()
    app.include_router(content.router)
    app.dependency_overrides[content.get_current_firebase_user] = lambda: {"id": "synthetic"}
    with TestClient(app) as http:
        assert http.post("/internal/anilist-proxy", params={"query": query}).status_code == 403
    service._make_request.assert_not_awaited()
