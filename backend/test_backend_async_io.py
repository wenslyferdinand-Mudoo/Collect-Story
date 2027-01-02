"""Synthetic event-loop isolation tests; no real Firebase or provider I/O."""
import os
import asyncio
from threading import Event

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
from httpx import ASGITransport, AsyncClient
from app.api.v1.endpoints import users, gamification, collections


@pytest.mark.asyncio
@pytest.mark.parametrize("route", ["profile", "gamification", "collection", "add_collection"])
async def test_sync_firestore_does_not_block_unrelated_http_traffic(monkeypatch, route):
    started, release = Event(), Event()
    released_during_io = []

    def io(result):
        started.set()
        # The simulated storage operation waits for an unrelated HTTP request
        # to run on the event loop. If executed directly on that loop it cannot.
        released_during_io.append(release.wait(timeout=1.0))
        return result

    app = FastAPI()
    auth = {"id": "synthetic-owner"}
    app.dependency_overrides[users.get_current_user] = lambda: auth
    app.dependency_overrides[gamification.get_current_firebase_user] = lambda: auth

    class DB:
        def get_user_doc(self, uid):
            return io({"id": uid})
        def get_user_collections(self, uid, **kwargs):
            return io({"collections": [], "has_more": False, "next_cursor": None})
        def get_cached_content(self, content_id, content_type):
            return io({"id": int(content_id)})
        def get_collection_by_id(self, uid, item_id):
            return {"id": item_id, "userId": uid, "contentId": "42", "contentType": "movie",
                    "watchlist": True}

    class Firestore:
        def collection(self, name):
            return self
        def document(self, uid):
            return self
        def get(self):
            return io(type("Snapshot", (), {"exists": True, "to_dict": lambda self: {"totalXp": 0}})())

    if route == "profile":
        app.include_router(users.router, prefix="/users")
        monkeypatch.setattr(users, "get_db_service", DB)
        path = "/users/me"
    elif route == "gamification":
        app.include_router(gamification.router, prefix="/gamification")
        monkeypatch.setattr(gamification, "get_firestore_client", Firestore)
        path = "/gamification/stats"
    else:
        app.include_router(collections.router, prefix="/collections")
        monkeypatch.setattr(collections, "get_db_service", DB)
        path = "/collections/items" if route == "add_collection" else "/collections/"

    @app.get("/ping")
    async def ping():
        release.set()
        return {"ok": True}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        request = client.post(path, json={"contentId": "42", "contentType": "movie",
                                         "title": "Synthetic", "watchlist": True}) if route == "add_collection" else client.get(path)
        pending = asyncio.create_task(request)
        assert await asyncio.to_thread(started.wait, 2)
        assert (await client.get("/ping")).status_code == 200
        assert (await pending).status_code == 200
    assert released_during_io == [True]



def test_parallel_storage_initialization_reuses_one_service(monkeypatch):
    from concurrent.futures import ThreadPoolExecutor
    from app.core import firebase
    constructed = []
    monkeypatch.setattr(firebase, "_db_service", None)
    def create():
        instance=object()
        constructed.append(instance)
        return instance
    monkeypatch.setattr(firebase, "FirestoreService", create)
    with ThreadPoolExecutor(max_workers=8) as executor:
        services = list(executor.map(lambda _: firebase.get_db_service(), range(32)))
    assert len(constructed) == 1
    assert all(service is constructed[0] for service in services)
