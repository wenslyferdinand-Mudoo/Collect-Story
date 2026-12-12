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
        return CollectionRef(self, name)
    def get(self, transaction=None):
        return Snapshot(self)
    def set(self, data, merge=False):
        self.data = {**self.data, **data} if merge else dict(data)


class CollectionRef:
    def __init__(self, parent, name):
        self.parent = parent
        self.name = name
        self.docs = {}
    def document(self, doc_id):
        if doc_id not in self.docs:
            self.docs[doc_id] = DocRef(doc_id, f"{self.parent.path}/{self.name}/{doc_id}")
        return self.docs[doc_id]


class Transaction:
    def set(self, ref, data, merge=False):
        ref.set(data, merge=merge)


class FakeClient:
    def __init__(self):
        self.collections = {}
    def collection(self, name):
        if name not in self.collections:
            self.collections[name] = CollectionRef(DocRef(name, name), "__root__")
            self.collections[name].docs = {}
        return RootCollection(self, name)
    def transaction(self):
        return Transaction()


class RootCollection:
    def __init__(self, client, name):
        self.client = client
        self.name = name
    def document(self, doc_id):
        docs = self.client.collections[self.name].docs
        if doc_id not in docs:
            docs[doc_id] = DocRef(doc_id, f"{self.name}/{doc_id}")
        return docs[doc_id]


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


def test_quiz_score_is_recomputed_from_server_questions(monkeypatch):
    class QuizDoc:
        exists = True
        def to_dict(self):
            return {"questions": [
                {"options": ["a", "b"], "correct_answer": 1},
                {"options": ["c", "d"], "correct_answer": 0},
            ]}
    class ResultDoc:
        exists = False
    class ResultRef:
        def get(self):
            return ResultDoc()
        def set(self, data, merge=False):
            self.data = data
    class UserResults:
        def document(self, uid):
            return self
        def collection(self, name):
            return self
        def document_result(self, quiz_id):
            return result_ref
    class QuizRef:
        def document(self, quiz_id):
            return self
        def get(self):
            return QuizDoc()
    class Client:
        def collection(self, name):
            return QuizRef() if name == "quizzes" else UserResults()
    result_ref = ResultRef()
    awarded = []
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: Client())
    monkeypatch.setattr(
        gamification, "award_verified_event",
        lambda uid, source, source_id, amount, **kwargs: (
            awarded.append((uid, source, source_id, amount)) or
            {"awardedXp": amount, "totalXp": 10, "leveledUp": False}
        ),
    )
    monkeypatch.setattr(gamification, "check_and_unlock_badges", lambda uid: [])
    # Patch the result path chain to return the in-memory result reference.
    original_collection = UserResults.collection
    def collection(self, name):
        return self
    def document(self, uid):
        return self
    def result_document(self, quiz_id):
        return result_ref
    UserResults.collection = collection
    UserResults.document = result_document
    result = gamification.complete_verified_quiz("alice", "quiz-1", [1, 0])
    assert result["score"] == 100
    assert result["correct_answers"] == 2
    assert awarded == [("alice", "quiz_completion", "quiz-1", gamification.QUIZ_XP_MAX)]


def test_quiz_rejects_out_of_range_answers(monkeypatch):
    class QuizDoc:
        exists = True
        def to_dict(self):
            return {"questions": [{"options": ["a"], "correct_answer": 0}]}
    class QuizRef:
        def document(self, quiz_id):
            return self
        def get(self):
            return QuizDoc()
    class Client:
        def collection(self, name):
            return QuizRef()
    monkeypatch.setattr(gamification, "get_firestore_client", lambda: Client())
    with pytest.raises(ValueError):
        gamification.complete_verified_quiz("alice", "quiz-1", [999])


@pytest.mark.asyncio
async def test_delete_account_requires_recent_firebase_authentication(monkeypatch):
    from app.api.v1.endpoints import users
    with pytest.raises(HTTPException) as exc:
        await users.delete_my_account({
            "id": "alice",
            "firebase_user": {"auth_time": 1},
        })
    assert exc.value.status_code == 401
    assert exc.value.detail == "requires-recent-login"
