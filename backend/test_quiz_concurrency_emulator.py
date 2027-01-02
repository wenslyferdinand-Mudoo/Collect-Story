"""Opt-in demo Firestore quiz idempotency and concurrency checks."""
import os
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from threading import Barrier
from uuid import uuid4

import pytest
from fastapi import HTTPException

from app.services import authoritative_gamification as rewards

pytestmark = pytest.mark.skipif(os.getenv("RUN_QUIZ_EMULATOR") != "1", reason="loopback demo emulator required")


@pytest.fixture
def demo(monkeypatch):
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client

    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    db = Client(project="demo-collect-story-quiz", credentials=AnonymousCredentials(), database="default")
    uid = f"synthetic-quiz-{uuid4().hex}"
    quiz_id = f"quiz-{uuid4().hex}"
    user = db.collection("users").document(uid)
    result = db.collection("userQuizResults").document(uid)
    quiz = db.collection("quizzes").document(quiz_id)
    user.set({"id": uid, "totalXp": 0, "currentLevel": 1})
    quiz.set({"questions": [
        {"options": ["synthetic A", "synthetic B"], "correct_answer": 1},
        {"options": ["synthetic C", "synthetic D"], "correct_answer": 0},
    ]})
    monkeypatch.setattr(rewards, "get_firestore_client", lambda: db)
    try:
        yield uid, quiz_id, user, result
    finally:
        db.recursive_delete(user)
        db.recursive_delete(result)
        quiz.delete()
        db.close()


def test_conflicting_simultaneous_answers_have_one_immutable_result(demo, monkeypatch):
    uid, quiz_id, user, results = demo
    original = rewards.award_verified_event
    start = Barrier(2)

    def synchronized(*args, **kwargs):
        if args[1] == "quiz_completion":
            start.wait(timeout=10)
        return original(*args, **kwargs)

    monkeypatch.setattr(rewards, "award_verified_event", synchronized)
    with ThreadPoolExecutor(max_workers=2) as pool:
        returned = list(pool.map(lambda answers: rewards.complete_verified_quiz(uid, quiz_id, answers),
                                 [[1, 0], [0, 1]]))

    saved = results.collection("results").document(quiz_id).get().to_dict()
    assert returned[0]["score"] == returned[1]["score"] == saved["score"]
    assert returned[0]["xp_earned"] == returned[1]["xp_earned"] == saved["xpEarned"]
    assert saved["xpEarned"] == round(rewards.QUIZ_XP_MAX * saved["correctAnswers"] / saved["totalQuestions"])
    event = user.collection("xpHistory").document(rewards.event_document_id("quiz_completion", quiz_id)).get()
    assert event.exists and event.to_dict()["awardedXp"] == saved["xpEarned"]
    assert user.get().to_dict().get("perfectQuizCount", 0) == int(saved["score"] == 100)
    assert user.get().to_dict()["currentStreak"] == 1


def test_historical_quiz_result_is_preserved(demo):
    uid, quiz_id, user, results = demo
    results.collection("results").document(quiz_id).set({
        "quizId": quiz_id, "score": 50, "correctAnswers": 1, "totalQuestions": 2, "xpEarned": 13,
    })
    result = rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    assert result["score"] == 50 and result["xp_earned"] == 13
    assert not user.collection("xpHistory").document(rewards.event_document_id("quiz_completion", quiz_id)).get().exists


def test_orphan_legacy_award_does_not_invent_quiz_result(demo):
    uid, quiz_id, user, results = demo
    user.collection("xpHistory").document(rewards.event_document_id("quiz_completion", quiz_id)).set({
        "source": "quiz_completion", "sourceId": quiz_id, "awardedXp": 7,
    })
    with pytest.raises(HTTPException) as error:
        rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    assert error.value.status_code == 409
    assert not results.collection("results").document(quiz_id).get().exists


def test_first_quiz_and_streak_are_committed_together_or_not_at_all(demo):
    uid, quiz_id, user, results = demo
    user.set({"preferences": "legacy-unknown"}, merge=True)
    before = user.get().to_dict()
    event = user.collection("xpHistory").document(rewards.event_document_id("quiz_completion", quiz_id))
    result_ref = results.collection("results").document(quiz_id)
    with pytest.raises(HTTPException) as error:
        rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    assert error.value.status_code == 409
    assert user.get().to_dict() == before
    assert not event.get().exists
    assert not result_ref.get().exists
    # Explicit synthetic repair, not automatic migration.
    user.set({"preferences": {"timezone": "UTC"}}, merge=True)
    first = rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    saved = user.get().to_dict()
    assert first["already_completed"] is False
    assert saved["currentStreak"] == 1
    assert event.get().exists and result_ref.get().exists
    retry = rewards.complete_verified_quiz(uid, quiz_id, [0, 1])
    assert retry["already_completed"] is True
    assert retry["score"] == first["score"]
    assert user.get().to_dict() == saved


def test_repeating_old_quiz_does_not_count_new_activity(demo):
    uid, quiz_id, user, _ = demo
    rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    user.set({"lastActivityDate": datetime.now(timezone.utc) - timedelta(days=2)}, merge=True)
    before = user.get().to_dict()
    repeat = rewards.complete_verified_quiz(uid, quiz_id, [0, 1])
    assert repeat["already_completed"] is True
    assert user.get().to_dict() == before


def test_saved_quiz_reports_badges_pending_without_false_failure(demo):
    uid, quiz_id, user, results = demo
    user.set({"badges": {"unresolved": True}, "totalMovies": 1}, merge=True)
    first = rewards.complete_verified_quiz(uid, quiz_id, [1, 0])
    assert first["badge_status"] == "reconciliation_required"
    assert first["score"] == 100
    assert first["new_badges"] == []
    result_ref = results.collection("results").document(quiz_id)
    assert result_ref.get().exists
    original = result_ref.get().to_dict()
    assert user.get().to_dict()["badges"] == {"unresolved": True}
    user.set({"badges": []}, merge=True)
    retry = rewards.complete_verified_quiz(uid, quiz_id, [0, 1])
    assert retry["badge_status"] == "confirmed"
    assert retry["already_completed"] is True
    assert retry["score"] == first["score"]
    assert result_ref.get().to_dict() == original
    assert "first_watch" in {badge["id"] for badge in retry["new_badges"]}
