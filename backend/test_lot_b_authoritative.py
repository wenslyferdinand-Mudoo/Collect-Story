"""Lot B regression tests for trusted gamification and account deletion."""
import os
from datetime import datetime, timezone

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault(
    "FIREBASE_PRIVATE_KEY",
    "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----",
)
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
    same_event = gamification.event_document_id("quiz", "42")
    assert same_event == gamification.event_document_id("quiz", "42")
    assert same_event != gamification.event_document_id("collection", "42")


def test_quiz_score_is_recomputed_and_completion_is_idempotent(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("quiz-1").set({
        "questions": [
            {"options": ["a", "b"], "correct_answer": 1, "explanation": "Synthetic explanation"},
            {"options": ["c", "d"], "correct_answer": 0},
        ]
    })
    install_fake_transactions(monkeypatch, client)
    monkeypatch.setattr(gamification, "check_and_unlock_badges", lambda uid: [])
    monkeypatch.setattr(gamification, "record_activity", lambda uid: {})

    result = gamification.complete_verified_quiz("alice", "quiz-1", [1, 0])
    repeated = gamification.complete_verified_quiz("alice", "quiz-1", [1, 0])
    assert result["score"] == 100
    assert result["correct_answers"] == 2
    assert repeated["score"] == 100
    assert result["already_completed"] is False
    assert result["question_results"][0]["explanation"] == "Synthetic explanation"
    assert repeated["already_completed"] is True
    event = client.collection("users").document("alice").collection("xpHistory").document(
        gamification.event_document_id("quiz_completion", "quiz-1"),
    ).get().to_dict()
    assert event["awardedXp"] == gamification.QUIZ_XP_MAX
    assert client.collection("users").document("alice").get().to_dict()["perfectQuizCount"] == 1


def test_quiz_rejects_out_of_range_answers(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("quiz-1").set({
        "questions": [{"options": ["a"], "correct_answer": 0}]
    })
    install_fake_transactions(monkeypatch, client)
    with pytest.raises(ValueError):
        gamification.complete_verified_quiz("alice", "quiz-1", [999])



def test_account_deletion_pending_blocks_new_progression(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    client.collection("accountDeletionLocks").document("alice").set({"status": "pending"})
    for operation in (
        lambda: gamification.award_verified_event("alice", "verified", "late", 10),
        lambda: gamification.record_activity("alice"),
        lambda: gamification.check_and_unlock_badges("alice"),
    ):
        with pytest.raises(HTTPException) as error:
            operation()
        assert error.value.status_code == 409
    assert not client.collection("users").document("alice").get().exists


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
        self.locks = {}
    def collection(self, name):
        if name == "accountDeletionLocks":
            return RootCollection(name, self.locks)
        return FakeDeleteCollection(name, [])
    def transaction(self):
        return Transaction()
    def recursive_delete(self, ref):
        self.deleted.append(ref.path)
        if self.fail and ref.path == "users/alice":
            raise RuntimeError("simulated Firestore failure")


@pytest.mark.asyncio
async def test_delete_account_cascades_owned_data_before_auth(monkeypatch):
    from app.api.v1.endpoints import users
    from app.core import account_deletion
    monkeypatch.setattr(account_deletion.firestore, "transactional", lambda fn: fn)
    db = FakeDeleteDb()
    auth_deleted = []
    monkeypatch.setattr(users, "get_firestore_client", lambda: db)
    monkeypatch.setattr(users, "initialize_firebase", lambda: None)
    monkeypatch.setattr(users.firebase_auth, "delete_user", lambda uid: auth_deleted.append(uid))
    auth_time = datetime.now(timezone.utc).timestamp()
    result = users.delete_my_account({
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
    assert db.locks["alice"].data["status"] == "completed"


@pytest.mark.asyncio
async def test_delete_account_does_not_delete_auth_if_firestore_cleanup_fails(monkeypatch):
    from app.api.v1.endpoints import users
    from app.core import account_deletion
    monkeypatch.setattr(account_deletion.firestore, "transactional", lambda fn: fn)
    db = FakeDeleteDb(fail=True)
    auth_deleted = []
    monkeypatch.setattr(users, "get_firestore_client", lambda: db)
    monkeypatch.setattr(users, "initialize_firebase", lambda: None)
    monkeypatch.setattr(users.firebase_auth, "delete_user", lambda uid: auth_deleted.append(uid))
    auth_time = datetime.now(timezone.utc).timestamp()
    with pytest.raises(HTTPException) as exc:
        users.delete_my_account({
            "id": "alice", "firebase_user": {"auth_time": auth_time},
        })
    assert exc.value.status_code == 503
    assert auth_deleted == []
    assert db.locks["alice"].data["status"] == "pending"


@pytest.mark.asyncio
async def test_delete_account_requires_recent_firebase_authentication(monkeypatch):
    from app.api.v1.endpoints import users
    monkeypatch.setattr(
        users, "get_firestore_client",
        lambda: (_ for _ in ()).throw(AssertionError("Firestore must not be touched")),
    )
    with pytest.raises(HTTPException) as exc:
        users.delete_my_account({
            "id": "alice", "firebase_user": {"auth_time": 1},
        })
    assert exc.value.status_code == 401
    assert exc.value.detail == "requires-recent-login"


def test_delete_account_rejects_future_or_non_finite_auth_time(monkeypatch):
    from app.api.v1.endpoints import users
    monkeypatch.setattr(users, "get_firestore_client",
                        lambda: (_ for _ in ()).throw(AssertionError("Firestore must not be touched")))
    for value in (datetime.now(timezone.utc).timestamp() + 3600, float("nan"), float("inf"), True):
        with pytest.raises(HTTPException) as error:
            users.delete_my_account({"id": "alice", "firebase_user": {"auth_time": value}})
        assert error.value.status_code == 401


def test_badges_are_evaluated_from_server_counters_and_are_idempotent(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    client.collection("users").document("alice").set({
        "totalMovies": 5, "totalAnime": 1, "currentLevel": 20, "totalXp": 3000,
        "currentStreak": 7, "totalReviews": 10,
        "totalMemoryTags": 10, "badges": [],
    })
    first = gamification.check_and_unlock_badges("alice")
    second = gamification.check_and_unlock_badges("alice")
    ids = {badge["id"] for badge in first}
    assert {
        "first_watch", "cinema_explorer", "anime_starter", "level_20",
        "streak_7", "critic", "memory_builder",
    } <= ids
    assert second == []
    user_data = client.collection("users").document("alice").data
    assert user_data["totalXp"] == 3500
    assert user_data["dailyXpAwarded"] == 500
    assert len(client.collection("users").document("alice").children["xpHistory"]) == 7


def test_perfect_quiz_badge_uses_ten_perfect_attempts_and_cap(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    user = client.collection("users").document("quiz-user")
    today = datetime.now(timezone.utc).date().isoformat()
    user.set({"perfectQuizCount": 1, "totalXp": 500, "dailyXpAwarded": 500,
              "dailyXpDate": today, "badges": []})
    assert gamification.badge_progress(user.data)["quiz_wizard"]["current"] == 1
    assert gamification.check_and_unlock_badges("quiz-user") == []
    user.set({"perfectQuizCount": 10}, merge=True)
    unlocked = gamification.check_and_unlock_badges("quiz-user")
    assert unlocked[0]["id"] == "quiz_wizard"
    assert unlocked[0]["xpAwarded"] == 0
    assert gamification.check_and_unlock_badges("quiz-user") == []


def test_malformed_legacy_badge_counters_do_not_qualify():
    progress = gamification.badge_progress({"totalMovies": "5", "perfectQuizCount": True})
    assert "cinema_explorer" not in progress
    assert "first_watch" not in progress
    assert "quiz_wizard" not in progress


def test_streak_uses_iana_timezone_and_counts_once_per_local_day(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    clock = {"now": datetime(2026, 12, 12, 2, 0, tzinfo=timezone.utc)}

    class FrozenDateTime(datetime):
        @classmethod
        def now(cls, tz=None):
            value = clock["now"]
            return value.astimezone(tz) if tz else value.replace(tzinfo=None)

    monkeypatch.setattr(gamification, "datetime", FrozenDateTime)
    monkeypatch.setattr(gamification.firestore, "SERVER_TIMESTAMP", clock["now"])
    user_ref = client.collection("users").document("alice")
    user_ref.set({
        "preferences": {"timezone": "America/Port-au-Prince"},
        "currentStreak": 4,
        "longestStreak": 6,
        # UTC date is Dec 12, but this is still Dec 11 in Port-au-Prince.
        "lastActivityDate": FrozenDateTime(2026, 12, 12, 1, 0, tzinfo=timezone.utc),
    })
    same_local_day = gamification.record_activity("alice")
    assert same_local_day["countedToday"] is True
    assert same_local_day["currentStreak"] == 4
    assert same_local_day["nextActivityCheckAt"] == "2026-12-12T05:00:00+00:00"

    clock["now"] = datetime(2026, 12, 12, 5, 30, tzinfo=timezone.utc)
    monkeypatch.setattr(gamification.firestore, "SERVER_TIMESTAMP", clock["now"])
    next_local_day = gamification.record_activity("alice")
    assert next_local_day["countedToday"] is False
    assert next_local_day["currentStreak"] == 5
    assert next_local_day["longestStreak"] == 6
    assert next_local_day["nextActivityCheckAt"] == "2026-12-13T05:00:00+00:00"


@pytest.mark.asyncio
async def test_delete_account_is_retryable_when_auth_user_is_already_gone(monkeypatch):
    from app.api.v1.endpoints import users
    from app.core import account_deletion
    monkeypatch.setattr(account_deletion.firestore, "transactional", lambda fn: fn)

    class AlreadyDeleted(Exception):
        pass

    monkeypatch.setattr(users.firebase_auth, "UserNotFoundError", AlreadyDeleted)
    db = FakeDeleteDb()
    calls = {"count": 0}

    def delete_user(uid):
        calls["count"] += 1
        if calls["count"] > 1:
            raise AlreadyDeleted("already deleted")

    monkeypatch.setattr(users, "get_firestore_client", lambda: db)
    monkeypatch.setattr(users, "initialize_firebase", lambda: None)
    monkeypatch.setattr(users.firebase_auth, "delete_user", delete_user)
    auth_time = datetime.now(timezone.utc).timestamp()
    current_user = {"id": "alice", "firebase_user": {"auth_time": auth_time}}

    assert users.delete_my_account(current_user) == {"deleted": True}
    assert users.delete_my_account(current_user) == {"deleted": True}
    assert calls["count"] == 2
    assert all("bob" not in path for path in db.deleted)


@pytest.mark.asyncio
async def test_gamification_routes_require_firebase_and_reject_client_reward_fields(monkeypatch):
    from httpx import ASGITransport, AsyncClient
    from main import app
    from app.core import firebase as firebase_module
    from app.core import security as security_module
    from app.api.v1.endpoints import gamification as endpoints

    async def verified(_token):
        return {"uid": "alice", "email": "alice@example.test"}

    monkeypatch.setattr(security_module, "verify_firebase_id_token", verified)
    monkeypatch.setattr(firebase_module, "verify_firebase_token", verified)
    monkeypatch.setattr(
        endpoints, "complete_verified_quiz",
        lambda uid, quiz_id, answers: {
            "quiz_id": quiz_id, "score": 0, "correct_answers": 0,
            "total_questions": len(answers), "xp_earned": 0,
        },
    )
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        unauthorized = await client.post("/api/v1/gamification/record-activity")
        assert unauthorized.status_code == 401

        removed = await client.post(
            "/api/v1/gamification/award-xp",
            headers={"Authorization": "Bearer firebase-test"},
            json={"amount": 10000, "source": "forged"},
        )
        assert removed.status_code == 404

        quiz = await client.post(
            "/api/v1/gamification/quiz/complete",
            params={
                "quiz_id": "quiz-1", "score": 100,
                "correct_answers": 100, "total_questions": 100,
            },
            headers={"Authorization": "Bearer firebase-test"},
            json={"answers": [0]},
        )
        assert quiz.status_code == 200, quiz.text
        assert quiz.json()["score"] == 0
        assert quiz.json()["correct_answers"] == 0


def test_streak_resets_after_a_missed_local_day(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    now = datetime(2026, 12, 12, 12, 0, tzinfo=timezone.utc)

    class FrozenDateTime(datetime):
        @classmethod
        def now(cls, tz=None):
            return now.astimezone(tz) if tz else now.replace(tzinfo=None)

    monkeypatch.setattr(gamification, "datetime", FrozenDateTime)
    monkeypatch.setattr(gamification.firestore, "SERVER_TIMESTAMP", now)
    client.collection("users").document("alice").set({
        "preferences": {},
        "currentStreak": 5,
        "longestStreak": 8,
        "lastActivityDate": FrozenDateTime(2026, 12, 10, 12, 0, tzinfo=timezone.utc),
    })
    result = gamification.record_activity("alice")
    assert result["currentStreak"] == 1
    assert result["longestStreak"] == 8
    assert client.collection("users").document("alice").data["preferences"]["timezone"] == "UTC"


def test_review_and_memory_bonus_counters_are_idempotent(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    gamification.award_verified_event(
        "alice", "collection_review", "item-9", gamification.REVIEW_XP,
        increment_field="totalReviews",
    )
    gamification.award_verified_event(
        "alice", "collection_review", "item-9", gamification.REVIEW_XP,
        increment_field="totalReviews",
    )
    gamification.award_verified_event(
        "alice", "collection_memory_tag", "item-9", gamification.MEMORY_TAG_XP,
        increment_field="totalMemoryTags",
    )
    user = client.collection("users").document("alice").data
    assert user["totalReviews"] == 1
    assert user["totalMemoryTags"] == 1
    assert user["totalXp"] == gamification.REVIEW_XP + gamification.MEMORY_TAG_XP


def test_daily_collection_cap_stops_counter_and_badge_progress(monkeypatch):
    client = FakeClient()
    install_fake_transactions(monkeypatch, client)
    for index in range(gamification.DAILY_COLLECTION_ITEM_CAP + 5):
        gamification.award_verified_event(
            "alice", "collection_item", f"movie_{index}", 10, "movie"
        )
    profile = client.collection("users").document("alice").data
    assert profile["totalMovies"] == gamification.DAILY_COLLECTION_ITEM_CAP
    assert profile["dailyCollectionItemCount"] == gamification.DAILY_COLLECTION_ITEM_CAP
    assert profile["totalXp"] == (gamification.DAILY_COLLECTION_ITEM_CAP + 5) * 10
    assert client.collection("users").document("alice").children["xpHistory"][
        gamification.event_document_id("collection_item", "movie_24")
    ].data["countedForCollection"] is False
    badges = gamification.check_and_unlock_badges("alice")
    assert "cinema_explorer" in {badge["id"] for badge in badges}


def test_arbitrary_content_type_is_rejected_by_collection_schema():
    from pydantic import ValidationError
    from app.api.v1.endpoints.collections import CollectionItemCreate

    with pytest.raises(ValidationError):
        CollectionItemCreate(
            contentId="42",
            contentType="totally_fake",
            title="Fake content",
        )


def test_500_unverified_content_ids_never_create_items_or_rewards(monkeypatch):
    import asyncio
    from app.api.v1.endpoints import collections as endpoint
    from app.api.v1.endpoints.collections import CollectionItemCreate

    class NoWriteDb:
        def __init__(self):
            self.created = 0
        def get_cached_content(self, content_id, content_type):
            return None
        def get_collection_by_id(self, user_id, item_id):
            return None
        def create_collection(self, user_id, payload):
            self.created += 1
            raise AssertionError("unverified content must never be persisted")

    db = NoWriteDb()
    async def missing_movie(_content_id):
        raise ValueError("not found")

    monkeypatch.setattr(endpoint, "get_db_service", lambda: db)
    monkeypatch.setattr(endpoint.tmdb_service, "get_movie_details", missing_movie)
    awards = []
    monkeypatch.setattr(endpoint, "award_verified_event", lambda *args, **kwargs: awards.append(args))
    monkeypatch.setattr(endpoint, "record_activity", lambda *args, **kwargs: awards.append(("streak",)))
    monkeypatch.setattr(endpoint, "check_and_unlock_badges", lambda *args, **kwargs: awards.append(("badge",)))

    for content_id in range(1, 501):
        payload = CollectionItemCreate(
            contentId=str(content_id),
            contentType="movie",
            title="Unverified",
        )
        with pytest.raises(HTTPException) as error:
            asyncio.run(endpoint.add_to_collection(payload, current_user={"id": "alice"}))
        assert error.value.status_code == 422

    assert db.created == 0
    assert awards == []


def test_quiz_input_cannot_coerce_boolean_or_string_answers():
    from pydantic import ValidationError
    from app.api.v1.endpoints.quiz import QuizSubmission

    for answer in (True, "1", 1.5):
        with pytest.raises(ValidationError):
            QuizSubmission(answers=[answer])
    assert QuizSubmission(answers=[0, 1]).answers == [0, 1]


def test_quiz_rejects_malformed_answer_key_and_unscored_reward(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("malformed").set({
        "questions": [{"options": ["a", "b"], "correct_answer": 5}],
    })
    install_fake_transactions(monkeypatch, client)
    with pytest.raises(ValueError):
        gamification.complete_verified_quiz("alice", "malformed", [0])
    with pytest.raises(ValueError):
        gamification.award_verified_event("alice", "quiz_completion", "malformed", 50)
    assert not client.collection("userQuizResults").document("alice").collection("results").document("malformed").get().exists


def test_quiz_badge_retry_is_explicit_but_deletion_error_is_not_hidden(monkeypatch):
    client = FakeClient()
    client.collection("quizzes").document("quiz-pending").set({
        "questions": [{"options": ["a", "b"], "correct_answer": 0}],
    })
    install_fake_transactions(monkeypatch, client)

    def contention(uid):
        raise HTTPException(status_code=503, detail="Concurrent operation temporarily unavailable")

    monkeypatch.setattr(gamification, "check_and_unlock_badges", contention)
    first = gamification.complete_verified_quiz("alice", "quiz-pending", [0])
    assert first["badge_status"] == "retry_pending"
    assert first["score"] == 100

    def deletion(uid):
        raise HTTPException(status_code=409, detail="Account deletion in progress")

    monkeypatch.setattr(gamification, "check_and_unlock_badges", deletion)
    with pytest.raises(HTTPException) as error:
        gamification.complete_verified_quiz("alice", "quiz-pending", [1])
    assert error.value.status_code == 409
    assert error.value.detail == "Account deletion in progress"
