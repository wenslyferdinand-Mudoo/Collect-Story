"""Lot B regression tests for trusted gamification and account deletion."""
import os
from datetime import datetime, timezone

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

import pytest
from fastapi import HTTPException

from app.services import authoritative_gamification as gamification


def test_linear_xp_curve_and_level_up():
    assert gamification.xp_for_level(1) == 150
    assert gamification.xp_for_level(2) == 300
    assert gamification.level_for_xp(149) == 1
    assert gamification.level_for_xp(150) == 1
    assert gamification.level_for_xp(300) == 2
    assert gamification.level_for_xp(450) == 3


class Snapshot:
    def __init__(self, ref):
        self.ref = ref
        self.exists = bool(ref.data)
    def to_dict(self):
        return dict(self.ref.data)


class DocRef:
    def __init__(self, doc_id, path):
        self.id = doc_id
        self.path = path
        self.data = {}
        self.children = {}
    def collection(self, name):
        if name not in self.children:
            self.children[name] = {}
        return CollectionRef(self, name, self.children[name])
    def get(self, transaction=None):
        return Snapshot(self)
    def set(self, data, merge=False):
        self.data = {**self.data, **data} if merge else dict(data)


class CollectionRef:
    def __init__(self, parent, name, docs=None):
        self.parent = parent
        self.name = name
        self.docs = docs if docs is not None else {}
    def document(self, doc_id):
        if doc_id not in self.docs:
            self.docs[doc_id] = DocRef(doc_id, f"{self.parent.path}/{self.name}/{doc_id}")
        return self.docs[doc_id]


class RootCollection:
    def __init__(self, name, docs):
        self.name = name
        self.docs = docs
    def document(self, doc_id):
        if doc_id not in self.docs:
            self.docs[doc_id] = DocRef(doc_id, f"{self.name}/{doc_id}")
        return self.docs[doc_id]


class Transaction:
    def set(self, ref, data, merge=False):
        ref.set(data, merge=merge)


class FakeClient:
    def __init__(self):
        self.collections = {}
    def collection(self, name):
        return RootCollection(name, self.collections.setdefault(name, {}))
    def transaction(self):
        return Transaction()


def install_fake_transactions(monkeypatch, client):
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: client)
    monkeypatch.setattr(
        gamification.firestore,
        "transactional",
        lambda function: (lambda transaction: function(transaction)),
    )


def test_xp_event_is_idempotent_and_counter_is_not_duplicated(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    first = gamification.award_verified_event(
        "alice", "collection_item", "item-1", 40, "movie"
    )
    second = gamification.award_verified_event(
        "alice", "collection_item", "item-1", 40, "movie"
    )
    user = client.collection("users").document("alice").data
    assert first["awardedXp"] == 40
    assert second["awardedXp"] == 40
    assert user["totalXp"] == 40
    assert user["totalMovies"] == 1
    assert user["dailyXpAwarded"] == 40


def test_daily_xp_cap_is_enforced_in_transaction(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    first = gamification.award_verified_event("alice", "verified", "one", 450)
    second = gamification.award_verified_event("alice", "verified", "two", 100)
    user = client.collection("users").document("alice").data
    assert first["awardedXp"] == 450
    assert second["awardedXp"] == 50
    assert user["totalXp"] == 500
    assert user["dailyXpAwarded"] == 500


def test_event_keys_are_scoped_by_source_and_source_id():
    assert gamification.event_document_id("quiz", "42") == gamification.event_document_id("quiz", "42")
    assert gamification.event_document_id("quiz", "42") != gamification.event_document_id("collection", "42")


def test_quiz_score_is_recomputed_and_completion_is_idempotent(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("quiz-1").set({
        "questions": [
            {"options": ["a", "b"], "correct_answer": 1},
            {"options": ["c", "d"], "correct_answer": 0},
        ]
    })
    awarded = []
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: client)
    def award(uid, source, source_id, amount, **kwargs):
        awarded.append((uid, source, source_id, amount))
        return {"awardedXp": amount, "totalXp": 10, "leveledUp": False}
    monkeypatch.setattr(gamification, "award_verified_event", award)
    monkeypatch.setattr(gamification, "check_and_unlock_badges", lambda uid: [])

    result = gamification.complete_verified_quiz("alice", "quiz-1", [1, 0])
    repeated = gamification.complete_verified_quiz("alice", "quiz-1", [1, 0])
    assert result["score"] == 100
    assert result["correct_answers"] == 2
    assert repeated["score"] == 100
    assert len(awarded) == 1
    assert awarded[0] == ("alice", "quiz_completion", "quiz-1", gamification.QUIZ_XP_MAX)


def test_quiz_rejects_out_of_range_answers(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("quiz-1").set({
        "questions": [{"options": ["a"], "correct_answer": 0}]
    })
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: client)
    with pytest.raises(ValueError):
        gamification.complete_verified_quiz("alice", "quiz-1", [999])


class FakeQuery:
    def __init__(self, docs):
        self.docs = docs
        self.filters = []
    def where(self, field, operator, value):
        self.filters.append((field, operator, value))
        return self
    def stream(self):
        return self.docs


class FakeDeleteDoc:
    def __init__(self, path):
        self.reference = type("Reference", (), {"path": path})()


class FakeDeleteCollection:
    def __init__(self, name, docs):
        self.name = name
        self.docs = docs
    def document(self, uid):
        return type("Reference", (), {"path": f"{self.name}/{uid}"})()
    def where(self, field, operator, value):
        return FakeQuery([FakeDeleteDoc(f"{self.name}/owned-by-{value}")])


class FakeDeleteDb:
    def __init__(self, fail=False):
        self.deleted = []
        self.queries = []
        self.fail = fail
    def collection(self, name):
        return FakeDeleteCollection(name, [])
    def recursive_delete(self, ref):
        self.deleted.append(ref.path)
        if self.fail and ref.path == "users/alice":
            raise RuntimeError("simulated Firestore failure")


@pytest.mark.asyncio
async def test_delete_account_cascades_owned_data_before_auth(monkeypatch):
    from app.api.v1.endpoints import users
    db = FakeDeleteDb()
    auth_deleted = []
    monkeypatch.setattr(users, "get_firestore_client", lambda: db)
    monkeypatch.setattr(users, "initialize_firebase", lambda: None)
    monkeypatch.setattr(users.firebase_auth, "delete_user", lambda uid: auth_deleted.append(uid))
    auth_time = datetime.now(timezone.utc).timestamp()
    result = await users.delete_my_account({
        "id": "alice", "firebase_user": {"auth_time": auth_time},
    })
    assert result == {"deleted": True}
    assert "users/alice" in db.deleted
    assert "userStats/alice" in db.deleted
    assert "streaks/alice" in db.deleted
    assert "userQuizResults/alice" in db.deleted
    assert "collections/owned-by-alice" in db.deleted
    assert "viewingHistory/owned-by-alice" in db.deleted
    assert auth_deleted == ["alice"]


@pytest.mark.asyncio
async def test_delete_account_does_not_delete_auth_if_firestore_cleanup_fails(monkeypatch):
    from app.api.v1.endpoints import users
    db = FakeDeleteDb(fail=True)
    auth_deleted = []
    monkeypatch.setattr(users, "get_firestore_client", lambda: db)
    monkeypatch.setattr(users, "initialize_firebase", lambda: None)
    monkeypatch.setattr(users.firebase_auth, "delete_user", lambda uid: auth_deleted.append(uid))
    auth_time = datetime.now(timezone.utc).timestamp()
    with pytest.raises(HTTPException) as exc:
        await users.delete_my_account({
            "id": "alice", "firebase_user": {"auth_time": auth_time},
        })
    assert exc.value.status_code == 503
    assert auth_deleted == []


@pytest.mark.asyncio
async def test_delete_account_requires_recent_firebase_authentication(monkeypatch):
    from app.api.v1.endpoints import users
    monkeypatch.setattr(
        users, "get_firestore_client",
        lambda: (_ for _ in ()).throw(AssertionError("Firestore must not be touched")),
    )
    with pytest.raises(HTTPException) as exc:
        await users.delete_my_account({
            "id": "alice", "firebase_user": {"auth_time": 1},
        })
    assert exc.value.status_code == 401
    assert exc.value.detail == "requires-recent-login"
