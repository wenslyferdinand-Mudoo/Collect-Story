"""Trusted, idempotent gamification operations.

Only backend code calls these functions. Client-supplied XP amounts, scores and
badge identifiers are deliberately not accepted by the HTTP API.
"""
from datetime import datetime, timezone
from hashlib import sha256
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from google.cloud import firestore
from app.core.firebase import get_firestore_client
from app.core.config import settings

LEVEL_TITLES = (
    (1, "Beginner Watcher"),
    (5, "Cinema Explorer"),
    (10, "Movie Archivist"),
    (15, "Series Master"),
    (20, "Master Collector"),
    (25, "Cinema Legend"),
    (30, "Ultimate Collector"),
    (50, "Immortel du Cinéma"),
)
DAILY_XP_CAP = 500
REVIEW_XP = 8
MEMORY_TAG_XP = 7
QUIZ_XP_MAX = max(1, int(settings.XP_QUIZ_CORRECT_BONUS))


def xp_for_level(level: int) -> int:
    """Linear cumulative threshold: XP(n) = 100 × n × 1.5."""
    return round(100 * level * 1.5)


def level_for_xp(total_xp: int) -> int:
    level = 1
    while xp_for_level(level + 1) <= total_xp:
        level += 1
    return level


def level_title(level: int) -> str:
    title = LEVEL_TITLES[0][1]
    for threshold, candidate in LEVEL_TITLES:
        if level >= threshold:
            title = candidate
    return title


def event_document_id(source: str, source_id: str) -> str:
    return sha256(f"{source}:{source_id}".encode("utf-8")).hexdigest()


def award_verified_event(
    uid: str,
    source: str,
    source_id: str,
    amount: int,
    content_type: str | None = None,
    increment_field: str | None = None,
):
    """Award a server-calculated event once, applying a per-user daily cap."""
    if not source or not source_id or amount < 0:
        raise ValueError("Invalid verified event")
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    event_id = event_document_id(source, source_id)
    event_ref = user_ref.collection("xpHistory").document(event_id)
    today = datetime.now(timezone.utc).date().isoformat()

    @firestore.transactional
    def apply(transaction):
        event = event_ref.get(transaction=transaction)
        if event.exists:
            return event.to_dict()
        user_snapshot = user_ref.get(transaction=transaction)
        user_data = user_snapshot.to_dict() or {}
        already_awarded = (
            int(user_data.get("dailyXpAwarded", 0))
            if user_data.get("dailyXpDate") == today
            else 0
        )
        awarded = min(amount, max(0, DAILY_XP_CAP - already_awarded))
        previous_xp = int(user_data.get("totalXp", 0))
        new_xp = previous_xp + awarded
        new_level = level_for_xp(new_xp)
        event_data = {
            "eventId": event_id,
            "source": source,
            "sourceId": source_id,
            "awardedXp": awarded,
            "createdAt": firestore.SERVER_TIMESTAMP,
        }
        transaction.set(event_ref, event_data)
        profile_update = {
            "totalXp": new_xp,
            "currentLevel": new_level,
            "levelTitle": level_title(new_level),
            "dailyXpDate": today,
            "dailyXpAwarded": already_awarded + awarded,
        }
        counter_field = {
            "movie": "totalMovies", "tv": "totalSeries", "series": "totalSeries",
            "anime": "totalAnime", "manga": "totalManga", "comic": "totalComics",
            "comics": "totalComics",
        }.get(content_type) if source == "collection_item" else None
        if counter_field:
            profile_update[counter_field] = int(user_data.get(counter_field, 0)) + 1
        if increment_field:
            profile_update[increment_field] = int(user_data.get(increment_field, 0)) + 1
        transaction.set(user_ref, profile_update, merge=True)
        return {
            **event_data,
            "previousXp": previous_xp,
            "totalXp": new_xp,
            "currentLevel": new_level,
            "leveledUp": new_level > int(user_data.get("currentLevel", 1)),
        }

    return apply(client.transaction())


def record_activity(uid: str):
    """Update streak once per local calendar day using the user's IANA timezone."""
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)

    @firestore.transactional
    def apply(transaction):
        snapshot = user_ref.get(transaction=transaction)
        data = snapshot.to_dict() or {}
        preferences = data.get("preferences") or {}
        if not isinstance(preferences, dict):
            preferences = {}
        timezone_name = preferences.get("timezone", "UTC")
        try:
            user_tz = ZoneInfo(timezone_name)
        except (ZoneInfoNotFoundError, TypeError):
            timezone_name = "UTC"
            user_tz = ZoneInfo(timezone_name)
        timezone_changed = preferences.get("timezone") != timezone_name
        if timezone_changed:
            preferences = {**preferences, "timezone": timezone_name}
        now = datetime.now(timezone.utc)
        today = now.astimezone(user_tz).date()
        last = data.get("lastActivityDate")
        if hasattr(last, "to_datetime"):
            last = last.to_datetime()
        previous_streak = int(data.get("currentStreak", 0))
        longest = int(data.get("longestStreak", 0))
        if isinstance(last, datetime):
            if last.tzinfo is None:
                last = last.replace(tzinfo=timezone.utc)
            last_day = last.astimezone(user_tz).date()
            difference = (today - last_day).days
            if difference == 0:
                if timezone_changed:
                    transaction.set(user_ref, {"preferences": preferences}, merge=True)
                return {
                    "previousStreak": previous_streak,
                    "currentStreak": previous_streak,
                    "newStreak": previous_streak,
                    "longestStreak": longest,
                    "countedToday": True,
                }
            current = previous_streak + 1 if difference == 1 else 1
        else:
            current = 1
        longest = max(longest, current)
        update = {
            "currentStreak": current,
            "longestStreak": longest,
            "lastActivityDate": firestore.SERVER_TIMESTAMP,
        }
        if timezone_changed:
            update["preferences"] = preferences
        transaction.set(user_ref, update, merge=True)
        return {
            "previousStreak": previous_streak,
            "currentStreak": current,
            "newStreak": current,
            "longestStreak": longest,
            "countedToday": False,
        }

    return apply(client.transaction())


def check_and_unlock_badges(uid: str):
    """Evaluate server-derived profile counters and unlock eligible badges."""
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    def total_items(data: dict) -> int:
        return sum(
            int(data.get(key, 0))
            for key in (
                "totalMovies",
                "totalSeries",
                "totalAnime",
                "totalManga",
                "totalComics",
            )
        )
    badge_rules = (
        ("first_watch", lambda d: total_items(d) >= 1),
        ("cinema_explorer", lambda d: int(d.get("totalMovies", 0)) >= 5),
        ("anime_starter", lambda d: int(d.get("totalAnime", 0)) >= 1),
        ("critic", lambda d: int(d.get("totalReviews", 0)) >= 10),
        ("memory_builder", lambda d: int(d.get("totalMemoryTags", 0)) >= 10),
        ("100_collection_club", lambda d: total_items(d) >= 100),
        ("500_collection_club", lambda d: total_items(d) >= 500),
        ("legendary_collector", lambda d: total_items(d) >= 1000),
        ("streak_7", lambda d: int(d.get("currentStreak", 0)) >= 7),
        ("consistency_master", lambda d: int(d.get("currentStreak", 0)) >= 30),
        ("streak_365", lambda d: int(d.get("currentStreak", 0)) >= 365),
        ("level_20", lambda d: int(d.get("currentLevel", 1)) >= 20),
        ("level_50", lambda d: int(d.get("currentLevel", 1)) >= 50),
        ("quiz_wizard", lambda d: int(d.get("perfectQuizCount", 0)) >= 10),
    )

    @firestore.transactional
    def apply(transaction):
        snapshot = user_ref.get(transaction=transaction)
        data = snapshot.to_dict() or {}
        existing = data.get("badges") or []
        existing_ids = {item.get("id") for item in existing if isinstance(item, dict)}
        unlocked = []
        for badge_id, qualifies in badge_rules:
            if badge_id not in existing_ids and qualifies(data):
                unlocked.append({
                    "id": badge_id,
                    "unlockedAt": datetime.now(timezone.utc).isoformat(),
                })
        if unlocked:
            transaction.set(user_ref, {"badges": existing + unlocked}, merge=True)
        return unlocked

    return apply(client.transaction())


def get_xp_history(uid: str, limit: int = 50):
    client = get_firestore_client()
    query = (client.collection("users").document(uid).collection("xpHistory")
             .order_by("createdAt", direction=firestore.Query.DESCENDING)
             .limit(max(1, min(limit, 100))))
    return [{"id": doc.id, **(doc.to_dict() or {})} for doc in query.stream()]


def complete_verified_quiz(uid: str, quiz_id: str, answers: list[int]):
    """Score answers against the server-owned quiz document, never client scores."""
    if not quiz_id or not isinstance(answers, list) or not answers:
        raise ValueError("Quiz ID and answers are required")
    client = get_firestore_client()
    quiz_snapshot = client.collection("quizzes").document(quiz_id).get()
    if not quiz_snapshot.exists:
        return None
    quiz = quiz_snapshot.to_dict() or {}
    result_ref = (
        client.collection("userQuizResults")
        .document(uid)
        .collection("results")
        .document(quiz_id)
    )
    existing_result = result_ref.get()
    if existing_result.exists:
        badges = check_and_unlock_badges(uid)
        return {
            "quiz_id": quiz_id,
            **(existing_result.to_dict() or {}),
            "new_badges": badges,
        }
    questions = quiz.get("questions")
    if not isinstance(questions, list) or not questions or len(answers) != len(questions):
        raise ValueError("Answer count does not match the stored quiz")
    correct = 0
    for answer, question in zip(answers, questions):
        if not isinstance(answer, int) or isinstance(answer, bool):
            raise ValueError("Answers must be integer option indexes")
        if not isinstance(question, dict):
            raise ValueError("Stored quiz question is malformed")
        expected = question.get("correct_answer")
        options = question.get("options", [])
        if (
            not isinstance(expected, int)
            or not isinstance(options, list)
            or answer < 0
            or answer >= len(options)
        ):
            raise ValueError("Stored quiz is malformed or answer index is invalid")
        if answer == expected:
            correct += 1
    total = len(questions)
    score = round(correct * 100 / total)
    amount = round(QUIZ_XP_MAX * correct / total)
    event = award_verified_event(
        uid,
        "quiz_completion",
        quiz_id,
        amount,
        increment_field="perfectQuizCount" if correct == total else None,
    )
    result_ref.set({
        "quizId": quiz_id,
        "score": score,
        "correctAnswers": correct,
        "totalQuestions": total,
        "xpEarned": int(event.get("awardedXp", 0)),
        "completedAt": firestore.SERVER_TIMESTAMP,
    }, merge=True)
    badges = check_and_unlock_badges(uid)
    return {
        "quiz_id": quiz_id,
        "score": score,
        "correct_answers": correct,
        "total_questions": total,
        "xp_earned": int(event.get("awardedXp", 0)),
        "total_xp": event.get("totalXp"),
        "leveled_up": event.get("leveledUp", False),
        "new_badges": badges,
    }
