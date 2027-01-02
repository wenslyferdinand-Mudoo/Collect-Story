"""Malformed cache, canonical identity and provider failure regressions."""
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
from fastapi import HTTPException
from app.api.v1.endpoints import collections


class Cache:
    def __init__(self, value=None, fail=False):
        self.value = value
        self.fail = fail
        self.reads = []
        self.writes = []

    def get_cached_content(self, cid, kind):
        self.reads.append((cid, kind))
        if self.fail:
            raise OSError("synthetic storage failure")
        return self.value

    def cache_content(self, cid, kind, content):
        self.writes.append((cid, kind, content))


@pytest.mark.asyncio
@pytest.mark.parametrize("bad_id", ["²", "٤٢", "0042", "0"])
async def test_invalid_catalog_identity_rejected_before_cache_or_provider(monkeypatch, bad_id):
    cache = Cache()

    async def blocked(*args, **kwargs):
        raise AssertionError("provider must not run")

    monkeypatch.setattr(collections.tmdb_service, "get_movie_details", blocked)
    with pytest.raises(HTTPException) as exc:
        await collections._verify_content_exists("movie", bad_id, cache)
    assert exc.value.status_code == 422
    assert cache.reads == [] and cache.writes == []


@pytest.mark.asyncio
async def test_storage_failure_returns_503_before_provider(monkeypatch):
    cache = Cache(fail=True)

    async def blocked(*args, **kwargs):
        raise AssertionError("provider must not run after storage outage")

    monkeypatch.setattr(collections.tmdb_service, "get_movie_details", blocked)
    with pytest.raises(HTTPException) as exc:
        await collections._verify_content_exists("movie", "42", cache)
    assert exc.value.status_code == 503
    assert cache.writes == []


@pytest.mark.asyncio
@pytest.mark.parametrize("value", [{"id": 11}, ["malformed"], {"id": 42, "isCatalogFallback": True}])
async def test_corrupt_cache_is_miss_and_provider_must_revalidate(monkeypatch, value):
    cache = Cache(value)

    async def verified(cid):
        assert cid == 42
        return {"id": 42, "title": "Synthetic verified film"}

    monkeypatch.setattr(collections.tmdb_service, "get_movie_details", verified)
    assert (await collections._verify_content_exists("movie", "42", cache))["id"] == 42
    assert len(cache.writes) == 1 and cache.writes[0][0:2] == ("42", "movie")


@pytest.mark.asyncio
async def test_unverified_provider_fallback_never_cached(monkeypatch):
    cache = Cache()

    async def fallback(cid):
        return {"id": cid, "isCatalogFallback": True}

    monkeypatch.setattr(collections.tmdb_service, "get_movie_details", fallback)
    with pytest.raises(HTTPException) as exc:
        await collections._verify_content_exists("movie", "42", cache)
    assert exc.value.status_code == 422
    assert cache.writes == []


@pytest.mark.skipif(os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
                    reason="isolated loopback demo Firestore required")
def test_real_cache_handles_malformed_ttl_date_and_payload_without_rewrite():
    from app.core.config import settings
    from app.core.firebase import FirestoreService, get_firestore_client

    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    uid = "975310"
    db = get_firestore_client()
    doc = db.collection("contentCache").document(f"movie_{uid}")
    store = FirestoreService()
    now = datetime.now(timezone.utc)
    valid = {"content": {"id": int(uid)}, "contentType": "movie",
             "contentId": uid, "cachedAt": now, "ttl": 3600}
    try:
        for patch in (
            {"ttl": "malformed"},
            {"ttl": True},
            {"ttl": -1},
            {"cachedAt": "not-a-date"},
            {"content": ["malformed"]},
            {"content": {"id": 1}},
            {"contentType": "tv"},
        ):
            doc.set({**valid, **patch})
            before = doc.get().to_dict()
            assert store.get_cached_content(uid, "movie") is None, patch
            assert doc.get().to_dict() == before
        doc.set(valid)
        assert store.get_cached_content(uid, "movie") == {"id": int(uid)}
    finally:
        doc.delete()
