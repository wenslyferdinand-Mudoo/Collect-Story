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


def test_quiz_reads_are_owner_scoped_and_questions_whitelisted(monkeypatch):
    monkeypatch.setattr(Snapshot, "id", property(_snapshot_id), raising=False)
    monkeypatch.setattr(CollectionRef, "stream", lambda self: [Snapshot(d) for d in self.docs.values()], raising=False)
    monkeypatch.setattr(RootCollection, "stream", lambda self: [Snapshot(d) for d in self.docs.values()], raising=False)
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
