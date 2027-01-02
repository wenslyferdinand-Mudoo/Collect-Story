"""Quiz responses must be scoped to the owner and omit answer material."""
import os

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
from app.api.v1.endpoints import quiz
from test_lot_b_authoritative import FakeClient, Snapshot, CollectionRef, RootCollection


def _snapshot_id(self):
    return self.ref.id


class _FakePage:
    def __init__(self, collection):
        self.docs = sorted(collection.docs.values(), key=lambda doc: doc.id)
        self.maximum = None

    def start_after(self, anchor):
        self.docs = [doc for doc in self.docs if doc.id > anchor.id]
        return self

    def limit(self, maximum):
        self.maximum = maximum
        return self

    def stream(self, *, timeout, retry):
        assert self.maximum is not None
        return [Snapshot(doc) for doc in self.docs[:self.maximum]]


def _install_pagination(monkeypatch):
    from test_lot_b_authoritative import DocRef
    monkeypatch.setattr(Snapshot, "id", property(_snapshot_id), raising=False)
    monkeypatch.setattr(DocRef, "get", lambda self, **kwargs: Snapshot(self))
    for cls in (RootCollection, CollectionRef):
        monkeypatch.setattr(cls, "order_by", lambda self, field: _FakePage(self), raising=False)


def test_quiz_reads_are_owner_scoped_and_questions_whitelisted(monkeypatch):
    _install_pagination(monkeypatch)
    db = FakeClient()
    question = {"id": "q1", "question": "Synthetic question", "options": ["A", "B"],
                "correct_answer": 1, "answer": "B", "correctAnswer": 1, "explanation": "B"}
    db.collection("quizzes").document("quiz-1").set({
        "content_id": "42", "content_type": "movie", "questions": [question],
    })
    for uid, score in [("a", 100), ("b", 25)]:
        db.collection("userQuizResults").document(uid).collection("results").document("quiz-1").set({"score": score})
    monkeypatch.setattr(quiz, "get_firestore_client", lambda: db)
    monkeypatch.setattr(quiz, "complete_verified_quiz", lambda uid, quiz_id, answers: {"quiz_id": quiz_id, "score": 100})
    app = FastAPI()
    app.include_router(quiz.router)
    owner = {"id": "a"}
    app.dependency_overrides[quiz.get_current_firebase_user] = lambda: owner
    with TestClient(app) as http:
        available = http.get("/available").json()
        assert available["userId"] == "a"
        assert available["quizzes"][0]["max_xp"] == quiz.QUIZ_XP_MAX
        assert http.get("/history").json()["attempts"][0]["score"] == 100
        details = http.get("/quiz-1").json()
        assert details["userId"] == "a"
        assert details["questions"] == [{"id": "q1", "question": "Synthetic question", "options": ["A", "B"]}]
        owner["id"] = "b"
        assert http.get("/history").json()["userId"] == "b"
        assert http.get("/history").json()["attempts"][0]["score"] == 25
        assert http.post("/quiz-1/submit", json={"answers": [1]}).json()["userId"] == "b"
        db.collection("quizzes").document("quiz-1").set({"questions": [question, None]})
        assert http.get("/quiz-1").status_code == 422


def test_catalog_and_history_are_paginated_without_fabricating_scores(monkeypatch):
    _install_pagination(monkeypatch)
    db = FakeClient()
    for index in range(4):
        db.collection("quizzes").document(f"q{index}").set({"content_id": str(index), "content_type": "movie", "questions": []})
        db.collection("userQuizResults").document("a").collection("results").document(f"q{index}").set({"quizId": f"q{index}", "xpEarned": 1})
    monkeypatch.setattr(quiz, "get_firestore_client", lambda: db)
    app = FastAPI()
    app.include_router(quiz.router)
    app.dependency_overrides[quiz.get_current_firebase_user] = lambda: {"id": "a"}
    with TestClient(app) as http:
        result = http.get("/available", params={"limit": 2}).json()
        assert len(result["quizzes"]) == 2
        assert result["has_more"] is True and result["next_cursor"] == "q1"
        result = http.get("/history", params={"limit": 2}).json()
        assert len(result["attempts"]) == 2
        assert result["attempts"][0]["score"] is None
        assert result["has_more"] is True
        second = http.get("/history", params={"limit": 2, "cursor": result["next_cursor"]}).json()
        assert [item["quiz_id"] for item in second["attempts"]] == ["q2", "q3"]
        assert second["has_more"] is False and second["next_cursor"] is None
        assert http.get("/history", params={"cursor": "missing"}).status_code == 400


def test_firestore_demo_pagination_respects_owner_and_cursor(monkeypatch):
    import pytest
    if os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1":
        pytest.skip("loopback demo emulator required")
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client
    from uuid import uuid4
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    db = Client(project="demo-collect-story-quiz-pagination", credentials=AnonymousCredentials(), database="default")
    uid = "synthetic-" + uuid4().hex
    other = uid + "-other"
    collection = db.collection("quizzes")
    try:
        for index in range(3):
            quiz_id = f"{uid}-q{index}"
            collection.document(quiz_id).set({"content_id": str(index), "content_type": "movie", "questions": []})
            for owner in (uid, other):
                db.collection("userQuizResults").document(owner).collection("results").document(quiz_id).set({"quizId": quiz_id, "score": 100 if owner == uid else 25})
        monkeypatch.setattr(quiz, "get_firestore_client", lambda: db)
        first = quiz._history_page(uid, 2, None)
        assert first["has_more"] and len(first["attempts"]) == 2
        second = quiz._history_page(uid, 2, first["next_cursor"])
        assert not second["has_more"] and len(second["attempts"]) == 1
        assert all(x["score"] == 100 for x in first["attempts"] + second["attempts"])
        first_catalog = quiz._catalog_page(uid, 2, None)
        second_catalog = quiz._catalog_page(uid, 2, first_catalog["next_cursor"])
        assert len(first_catalog["quizzes"]) == 2 and len(second_catalog["quizzes"]) == 1
    finally:
        for index in range(3):
            collection.document(f"{uid}-q{index}").delete()
        db.recursive_delete(db.collection("userQuizResults").document(uid))
        db.recursive_delete(db.collection("userQuizResults").document(other))
        db.close()
