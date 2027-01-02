"""HTTP and schema boundary tests for backend input validation (security lot 2)."""
import os

os.environ.setdefault("ENV", "testing")
os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_1234567890")
os.environ.setdefault("DATABASE_URL", "postgresql://user:pass@localhost:5432/db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "test-project")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\nMIIEvgIBADAN\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "test@collectstory.iam.gserviceaccount.com")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from pydantic import ValidationError
from zoneinfo import ZoneInfo

from app.api.v1.endpoints import users, viewing_history, collections, content, search
from app.core.security import get_current_user, get_current_firebase_user


def _base_collection(**overrides):
    payload = {"contentId": "42", "contentType": "movie", "title": "Example"}
    payload.update(overrides)
    return payload


def test_display_name_http_limits_and_normalization(monkeypatch):
    app = FastAPI()
    app.include_router(users.router, prefix="/users")
    app.dependency_overrides[get_current_user] = lambda: {"id": "alice"}
    writes = []
    monkeypatch.setattr(users, "get_db_service", lambda: type("DB", (), {
        "update_user_doc": lambda self, uid, data: writes.append((uid, data))
    })())
    async def run():
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            assert (await client.patch("/users/me", params={"display_name": "Ab"})).status_code == 200
            assert (await client.patch("/users/me", params={"display_name": "A"})).status_code == 422
            assert (await client.patch("/users/me", params={"display_name": "x" * 256})).status_code == 200
            assert (await client.patch("/users/me", params={"display_name": "x" * 257})).status_code == 422
    import asyncio
    asyncio.run(run())
    assert writes[0][1]["displayName"] == "Ab"
    assert writes[1][1]["displayName"] == "x" * 256
    app.dependency_overrides.clear()


def test_profile_patch_rejects_unknown_and_authoritative_preference_fields(monkeypatch):
    app = FastAPI()
    app.include_router(users.router, prefix="/users")
    app.dependency_overrides[get_current_user] = lambda: {"id": "alice"}
    writes = []
    monkeypatch.setattr(users, "get_db_service", lambda: type("DB", (), {
        "update_user_doc": lambda self, uid, data: writes.append(data)
    })())
    async def run():
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            valid = await client.patch("/users/me", json={"timezone": "America/Port-au-Prince"})
            assert valid.status_code == 200, valid.text
            for key in ("xp", "level", "badges", "streak", "isPremium", "premium"):
                response = await client.patch("/users/me", json={"timezone": "UTC", key: 999})
                assert response.status_code == 422, (key, response.text)
            invalid_tz = await client.patch("/users/me", json={"timezone": "Mars/Olympus"})
            assert invalid_tz.status_code == 422
            long_tz = await client.patch("/users/me", json={"timezone": "A" * 65})
            assert long_tz.status_code == 422
    import asyncio
    asyncio.run(run())
    assert writes == [{"preferences": {"timezone": "America/Port-au-Prince"}}]
    app.dependency_overrides.clear()


def test_timezone_database_is_available():
    assert ZoneInfo("America/Port-au-Prince").key == "America/Port-au-Prince"


def test_viewing_history_field_boundaries():
    base = {"contentId": "id", "contentType": "movie", "title": "T"}
    assert viewing_history.ViewingHistoryEntry(**{**base, "personalNote": "n" * 500})
    assert viewing_history.ViewingHistoryEntry(**{**base, "score": 10, "impactScore": 100})
    assert viewing_history.ViewingHistoryEntry(**{**base, "emotionalReactions": [f"r{i}" for i in range(12)]})
    for field, value in [
        ("contentId", "i" * 129), ("contentType", "x" * 21), ("title", "t" * 201),
        ("posterPath", "p" * 2049), ("viewingDate", "d" * 65), ("viewingContext", "c" * 101),
        ("personalNote", "n" * 501), ("score", 11), ("score", 0), ("impactScore", 101),
        ("impactScore", -1),
    ]:
        with pytest.raises(ValidationError):
            viewing_history.ViewingHistoryEntry(**{**base, field: value})
    with pytest.raises(ValidationError):
        viewing_history.ViewingHistoryEntry(**{**base, "emotionalReactions": [f"r{i}" for i in range(13)]})
    with pytest.raises(ValidationError):
        viewing_history.ViewingHistoryEntry(**{**base, "emotionalReactions": ["same", "same"]})
    with pytest.raises(ValidationError):
        viewing_history.ViewingHistoryEntry(**{**base, "emotionalReactions": ["r" * 51]})


def test_collection_model_field_boundaries():
    assert collections.CollectionItemCreate(**_base_collection(title="t" * 200, posterPath="p" * 2048,
        rating="r" * 40, review="n" * 5000, rewatchCount=10000,
        memoryTag=["m" * 40 for _ in range(20)], watchedDate="d" * 64))
    for field, value in [
        ("contentId", "i" * 129), ("title", "t" * 201), ("posterPath", "p" * 2049),
        ("rating", "r" * 41), ("review", "n" * 5001), ("rewatchCount", 10001),
        ("rewatchCount", -1), ("watchedDate", "d" * 65),
        ("memoryTag", ["m" * 40 for _ in range(21)]),
        ("memoryTag", ["m" * 41]),
    ]:
        with pytest.raises(ValidationError):
            collections.CollectionItemCreate(**_base_collection(**{field: value}))
    assert collections.CollectionItemUpdate(rewatchCount=10000, rating="aimé", review="x" * 5000)
    for payload in ({"rewatchCount": 10001}, {"rewatchCount": -1}, {"rating": "r" * 41},
                    {"review": "x" * 5001}, {"memoryTag": "m" * 41},
                    {"title": "t" * 201}, {"posterPath": "p" * 2049}):
        with pytest.raises(ValidationError):
            collections.CollectionItemUpdate(**payload)


@pytest.mark.asyncio
async def test_viewing_history_limit_http_boundaries(monkeypatch):
    app = FastAPI()
    app.include_router(viewing_history.router, prefix="/history")
    app.dependency_overrides[get_current_user] = lambda: {"id": "alice"}
    seen = []
    monkeypatch.setattr(viewing_history, "get_db_service", lambda: type("DB", (), {
        "get_viewing_history": lambda self, uid, **kwargs: seen.append(kwargs) or {"entries": [], "has_more": False, "next_cursor": None}
    })())
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        assert (await client.get("/history/", params={"limit": 1})).status_code == 200
        assert (await client.get("/history/", params={"limit": 100})).status_code == 200
        assert (await client.get("/history/", params={"limit": 0})).status_code == 422
        assert (await client.get("/history/", params={"limit": 101})).status_code == 422
    assert [item["limit"] for item in seen] == [1, 100]
    app.dependency_overrides.clear()


@pytest.mark.asyncio
async def test_content_and_search_pagination_and_query_http_boundaries(monkeypatch):
    app = FastAPI()
    app.include_router(content.router, prefix="/content")
    app.include_router(search.router, prefix="/search")
    app.dependency_overrides[get_current_firebase_user] = lambda: {"id": "alice"}
    seen = []
    async def ani_search(query, media_type=None, page=1, per_page=20):
        seen.append((query, page))
        return []
    async def tmdb_search(query, media_type=None, page=1):
        return {"results": []}
    monkeypatch.setattr(content.anilist_service, "search", ani_search)
    monkeypatch.setattr(search.anilist_service, "search", ani_search)
    monkeypatch.setattr(search.tmdb_service, "search", tmdb_search)
    monkeypatch.setattr(content.tmdb_service, "search", tmdb_search)
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        assert (await client.get("/content/search", params={"query": "anime", "media_type": "anime", "page": 500})).status_code == 200
        assert (await client.get("/content/search", params={"query": "anime", "media_type": "anime", "page": 501})).status_code == 422
        assert (await client.get("/search/", params={"q": "ab", "type": "anime", "page": 1})).status_code == 200
        assert (await client.get("/search/", params={"q": "ab", "type": "anime", "page": 500})).status_code == 200
        assert (await client.get("/search/", params={"q": "ab", "type": "anime", "page": 501})).status_code == 422
        assert (await client.get("/search/", params={"q": "a" * 100})).status_code == 200
        assert (await client.get("/search/", params={"q": "a" * 101})).status_code == 422
        assert (await client.get("/search/suggestions", params={"q": "a" * 50})).status_code == 200
        assert (await client.get("/search/suggestions", params={"q": "a" * 51})).status_code == 422
    assert ("anime", 500) in seen  # /content/search page=500 reaches AniList
    assert ("ab", 500) in seen  # /search page=500 reaches AniList
    app.dependency_overrides.clear()


@pytest.mark.asyncio
async def test_anilist_search_passes_page_500_to_graphql_variables(monkeypatch):
    from app.services.anilist_service import AniListService
    service = AniListService()
    captured = {}
    async def fake_request(query, variables=None):
        captured["query"] = query
        captured["variables"] = variables
        return {"data": {"Page": {"media": []}}}
    monkeypatch.setattr(service, "_make_request", fake_request)
    await service.search("anime", "anime", page=500)
    assert "Page(page: $page" in captured["query"]
    assert captured["variables"]["page"] == 500


def test_public_profile_route_is_private_until_server_opt_in_exists(monkeypatch):
    import asyncio
    app = FastAPI()
    app.include_router(users.router, prefix="/users")
    app.dependency_overrides[get_current_user] = lambda: {"id": "alice"}
    reads = []

    def read(self, uid):
        reads.append(uid)
        return {"id": uid, "displayName": "Synthetic", "photoUrl": "https://example.invalid/photo",
                "publicStats": {"somePrivateField": "synthetic"}, "email": "private@example.invalid"} if uid != "absent" else None

    monkeypatch.setattr(users, "get_db_service", lambda: type("DB", (), {"get_user_doc": read})())

    async def run():
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            other = await client.get("/users/bob")
            absent = await client.get("/users/absent")
            assert other.status_code == absent.status_code == 404
            assert other.json() == absent.json()
            assert reads == []
            own = await client.get("/users/alice")
            assert own.status_code == 200
            assert own.json()["id"] == "alice"
            assert "email" not in own.json()
    asyncio.run(run())
    assert reads == ["alice"]


def test_profile_patch_rejects_missing_or_misplaced_update_fields(monkeypatch):
    app = FastAPI()
    app.include_router(users.router, prefix="/users")
    app.dependency_overrides[get_current_user] = lambda: {"id": "alice"}
    writes = []
    monkeypatch.setattr(users, "get_db_service", lambda: type("DB", (), {
        "update_user_doc": lambda self, uid, data: writes.append(data)
    })())

    async def run():
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            for params in ({}, {"preferences[timezone]": "UTC"},
                           {"display_name": "New Name", "preferences": "UTC"},
                           [("display_name", "One"), ("display_name", "Two")]):
                response = await client.patch("/users/me", params=params)
                assert response.status_code == 422, response.text
            valid = await client.patch("/users/me", params={"display_name": "New Name"},
                                       json={"timezone": "America/Port-au-Prince"})
            assert valid.status_code == 200
    import asyncio
    asyncio.run(run())
    assert writes == [{"displayName": "New Name", "preferences": {"timezone": "America/Port-au-Prince"}}]
