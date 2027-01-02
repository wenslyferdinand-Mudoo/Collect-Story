"""Owner-visible collection identity/cursor invariants against loopback Firestore."""
import os
from datetime import datetime, timezone

import pytest
from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient

from app.api.v1.endpoints import collections
from app.core.config import settings
from app.core.firebase import FirestoreService

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
    reason="isolated loopback demo Firestore required",
)
UID = "synthetic-collection-page-owner"
OTHER = "synthetic-collection-page-other"
NOW = datetime(2027, 1, 2, tzinfo=timezone.utc)


@pytest.fixture
def qa(monkeypatch):
    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    service = FirestoreService()
    own = service._user_collection(UID)
    other = service._user_collection(OTHER)
    for ref in (own, other):
        for doc in ref.stream():
            doc.reference.delete()
    monkeypatch.setattr(collections, "get_db_service", lambda: service)
    app = FastAPI()
    app.include_router(collections.router)
    app.dependency_overrides[collections.get_current_firebase_user] = lambda: {"id": UID}
    try:
        with TestClient(app, raise_server_exceptions=True) as http:
            yield service, own, other, http
    finally:
        for ref in (own, other):
            for doc in ref.stream():
                doc.reference.delete()


def payload(cid, *, owner=UID, date=True, stored_id=None):
    return {
        "userId": owner, "contentId": str(cid), "contentType": "movie",
        "title": "Synthetic title", "watchlist": True,
        **({"addedAt": NOW} if date else {}),
        **({"id": stored_id} if stored_id else {}),
    }


def test_complete_page_includes_undated_rows_and_canonical_document_id(qa):
    _, own, other, http = qa
    own.document("movie_1").set(payload(1, date=False))
    own.document("movie_2").set(payload(2, stored_id="stale-id"))
    other.document("movie_9").set(payload(9, owner=OTHER))
    first = http.get("/?limit=1")
    assert first.status_code == 200
    page = first.json()
    assert page["has_more"] is True
    assert page["next_cursor"] == page["collections"][-1]["id"]
    second = http.get("/", params={"limit": 1, "start_after": page["next_cursor"]})
    assert second.status_code == 200
    assert second.json()["has_more"] is False
    ids = [page["collections"][0]["id"], second.json()["collections"][0]["id"]]
    assert set(ids) == {"movie_1", "movie_2"}


def test_cursor_survives_removal_between_pages_and_never_crosses_owner(qa):
    _, own, other, http = qa
    for cid in (1, 2, 3):
        own.document(f"movie_{cid}").set(payload(cid))
    other.document("movie_9").set(payload(9, owner=OTHER))
    page = http.get("/?limit=1").json()
    cursor = page["next_cursor"]
    own.document(cursor).delete()
    resumed = http.get("/", params={"limit": 100, "start_after": cursor})
    assert resumed.status_code == 200
    assert {row["id"] for row in resumed.json()["collections"]} == {"movie_1", "movie_2", "movie_3"} - {cursor}
    assert resumed.json()["has_more"] is False
    invalid = http.get("/", params={"start_after": "../users/synthetic-collection-page-other"})
    assert invalid.status_code == 400


def test_collection_page_conflicting_owner_fails_closed_without_private_payload(qa):
    service, own, _, http = qa
    own.document("movie_1").set(payload(1))
    own.document("movie_2").set({**payload(2, owner=OTHER), "review": "private synthetic mismatch"})
    response = http.get("/")
    assert response.status_code == 409
    assert "private synthetic mismatch" not in response.text
    assert own.document("movie_2").get().exists
    assert service.get_collection_by_id(UID, "movie_2") is None
    stats = http.get("/stats")
    assert stats.status_code == 409 and "total_items" not in stats.json()


def test_delete_rechecks_owner_inside_storage_transaction_and_preserves_conflicting_row(qa):
    service, own, _, _ = qa
    doc = own.document("movie_4")
    doc.set(payload(4))
    assert service.get_collection_by_id(UID, "movie_4") is not None
    # Represents a concurrent replacement after the endpoint's initial lookup.
    doc.set(payload(4, owner=OTHER))
    with pytest.raises(HTTPException) as exc:
        service.delete_collection(UID, "movie_4")
    assert exc.value.status_code == 404
    assert doc.get().to_dict()["userId"] == OTHER


def test_create_retry_with_conflicting_owner_neither_returns_nor_overwrites_row(qa):
    service, own, _, _ = qa
    doc = own.document("movie_5")
    doc.set(payload(5, owner=OTHER, stored_id="legacy-foreign"))
    with pytest.raises(HTTPException) as exc:
        service.create_collection(UID, payload(5))
    assert exc.value.status_code == 409
    assert doc.get().to_dict()["userId"] == OTHER


def test_storage_update_rejects_server_owned_fields_before_writing(qa):
    service, own, _, _ = qa
    doc = own.document("movie_6")
    doc.set(payload(6))
    before = doc.get().to_dict()
    with pytest.raises(ValueError):
        service.update_collection(UID, "movie_6", {"userId": OTHER, "xpEarned": 999})
    assert doc.get().to_dict() == before


def test_creation_rejects_progression_fields_before_writing(qa):
    service, own, _, _ = qa
    with pytest.raises(ValueError):
        service.create_collection(UID, {**payload(7), "xpEarned": 999, "quizCompleted": True})
    assert not own.document("movie_7").get().exists


def test_update_aliases_conflict_without_duplicate_fields(qa):
    _, own, _, http = qa
    doc = own.document("movie_8")
    doc.set(payload(8))
    before = doc.get().to_dict()
    for patch in (
        {"memory_tags": ["legacy"], "memoryTag": "canonical"},
        {"notes": "legacy", "review": "canonical"},
        {"poster_url": "/legacy.png", "posterPath": "/canonical.png"},
    ):
        response = http.put("/items/movie_8", json=patch)
        assert response.status_code == 422
        assert doc.get().to_dict() == before
    response = http.put("/items/movie_8", json={
        "memory_tags": ["same"], "memoryTag": "same",
        "notes": "same review", "review": "same review",
        "poster_url": "/same.png", "posterPath": "/same.png",
    })
    assert response.status_code == 200
    saved = doc.get().to_dict()
    assert saved["memoryTag"] == "same" and saved["review"] == "same review"
    assert saved["posterPath"] == "/same.png"
    assert not {"memory_tags", "notes", "poster_url"}.intersection(saved)


def test_conflicting_catalog_identity_cannot_participate_in_create_retry(qa, monkeypatch):
    _, own, _, http = qa
    doc = own.document("movie_42")
    doc.set(payload(41))
    before = doc.get().to_dict()

    async def verified(kind, cid, db):
        return {"id": cid}

    monkeypatch.setattr(collections, "_verify_content_exists", verified)
    response = http.post("/items", json={
        "contentId": "42", "contentType": "movie",
        "title": "Synthetic title", "watchlist": True,
    })
    assert response.status_code == 409
    assert doc.get().to_dict() == before
