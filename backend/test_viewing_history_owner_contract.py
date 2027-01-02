"""Synthetic owner-transition regression; no Firebase network."""
import os

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import viewing_history
from app.core import firebase


class Snapshot:
    def __init__(self, data):
        self.data = dict(data)
        self.exists = bool(data)

    def to_dict(self):
        return dict(self.data)


class RacingDocument:
    def __init__(self):
        self.data = {"userId": "a", "contentId": "42", "contentType": "movie", "personalNote": "original"}
        self.race = True
        self.atomic_reads = 0
        self.deleting = False

    def get(self, transaction=None):
        saved = Snapshot(self.data)
        if transaction is not None:
            self.atomic_reads += 1
        elif self.race and self.data.get("userId") == "a":
            # Simulate a replacement between an unprotected check and its write.
            self.data = {**self.data, "userId": "b", "personalNote": "private-b"}
            self.race = False
        return saved

    def update(self, patch):
        self.data.update(patch)

    def delete(self):
        self.data = {}


class Transaction:
    def update(self, doc, patch):
        # In a real Firestore transaction the owner snapshot and write are atomic.
        doc.race = False
        doc.update(patch)

    def delete(self, doc):
        doc.race = False
        doc.delete()


class Client:
    def __init__(self, doc):
        self.doc = doc

    def collection(self, name):
        if name == "accountDeletionLocks":
            doc = self.doc
            class Locks:
                def document(self, uid):
                    class Lock:
                        def get(self, transaction=None):
                            return Snapshot({"status": "pending"} if doc.deleting else {})
                    return Lock()
            return Locks()
        assert name == "viewingHistory"
        return self

    def document(self, key):
        assert key == "entry"
        return self.doc

    def transaction(self):
        return Transaction()


@pytest.fixture
def qa(monkeypatch):
    doc = RacingDocument()
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: Client(doc))
    monkeypatch.setattr(firebase.firestore, "transactional", lambda fn: fn)
    monkeypatch.setattr(firebase.firestore, "SERVER_TIMESTAMP", "synthetic")
    service = firebase.FirestoreService()
    monkeypatch.setattr(viewing_history, "get_db_service", lambda: service)
    app = FastAPI()
    app.include_router(viewing_history.router)
    app.dependency_overrides[viewing_history.get_current_user] = lambda: {"id": "a"}
    with TestClient(app) as http:
        yield http, doc


def test_update_owner_check_and_write_are_atomic(qa):
    http, doc = qa
    result = http.put("/entry", json={"personalNote": "new"})
    assert result.status_code == 200
    assert result.json()["userId"] == "a"
    assert doc.data["userId"] == "a"
    assert doc.data["personalNote"] == "new"
    assert doc.atomic_reads == 1


def test_delete_owner_check_and_write_are_atomic(qa):
    http, doc = qa
    result = http.delete("/entry")
    assert result.status_code == 200
    assert doc.atomic_reads == 1
    assert doc.data == {}


def test_other_owner_never_mutated_or_disclosed(qa):
    http, doc = qa
    doc.data = {**doc.data, "userId": "b", "personalNote": "private-b"}
    assert http.put("/entry", json={"personalNote": "new"}).status_code == 404
    assert http.delete("/entry").status_code == 404
    assert doc.data["personalNote"] == "private-b"


def test_post_commit_replacement_is_not_disclosed(qa, monkeypatch):
    http, doc = qa
    original_update = Transaction.update

    def replace_after_write(self, reference, patch):
        original_update(self, reference, patch)
        reference.data = {**reference.data, "userId": "b", "personalNote": "private-b"}

    monkeypatch.setattr(Transaction, "update", replace_after_write)
    result = http.put("/entry", json={"personalNote": "new"})
    assert result.status_code == 404
    assert "private-b" not in result.text


def test_internal_updates_cannot_change_owner_or_identity(qa):
    _, doc = qa
    service = firebase.FirestoreService()
    saved = service.update_viewing_history("a", "entry", {
        "userId": "b", "contentId": "99", "personalNote": "new",
    })
    assert saved["userId"] == "a"
    assert saved["contentId"] == "42"
    assert doc.data["personalNote"] == "new"



def test_viewing_history_writes_are_closed_during_account_deletion(qa):
    http, doc = qa
    doc.deleting = True
    assert http.put("/entry", json={"personalNote": "late"}).status_code == 409
    assert http.delete("/entry").status_code == 409
    assert doc.data["personalNote"] == "original"
