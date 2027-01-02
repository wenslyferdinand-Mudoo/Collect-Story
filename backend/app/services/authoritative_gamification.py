"""Trusted, idempotent gamification operations.

Only backend code calls these functions. Client-supplied XP amounts, scores and
badge identifiers are deliberately not accepted by the HTTP API.
"""
from datetime import datetime, timezone
from hashlib import sha256
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from google.cloud import firestore
from app.core.firebase import get_firestore_client
from app.core.firestore_transactions import run_transaction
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
DAILY_COLLECTION_ITEM_CAP = 20
REVIEW_XP = 8
MEMORY_TAG_XP = 7
REWATCH_XP = 5
# Approved first-watch base rewards; badge and metadata bonuses remain separate.
COLLECTION_WATCH_XP = {"movie": 10, "tv": 10, "comic": 10, "anime": 12, "manga": 12}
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
    *,
    require_watched_collection: bool = False,
    collection_item_id: str | None = None,
    rewatch_index: int | None = None,
):
    """Award an idempotent server event, optionally gated by its persisted collection item.

    The collection guard reads eligibility in the same transaction as the XP
    history and profile; a stale HTTP payload cannot grant rewards.
    """
    if not source or not source_id or amount < 0:
        raise ValueError("Invalid verified event")
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    event_id = event_document_id(source, source_id)
    event_ref = user_ref.collection("xpHistory").document(event_id)
    today = datetime.now(timezone.utc).date().isoformat()

    @firestore.transactional
    def apply(transaction):
        resolved_amount = amount
        resolved_type = content_type
        resolved_increment = increment_field
        item_ref = None
        marker = None
        collection_data = {}
        if require_watched_collection:
            item_key = collection_item_id or source_id
            item_ref = user_ref.collection("collection").document(item_key)
            item = item_ref.get(transaction=transaction)
            collection_data = (item.to_dict() or {}) if item.exists else {}
            # Explicit False is required: absent/malformed legacy state is not
            # silently considered watched, and an item in the trash is ineligible.
            if (
                collection_data.get("userId") != uid
                or collection_data.get("watchlist") is not False
                or collection_data.get("deleted") is True
            ):
                return None
            resolved_type = collection_data.get("contentType")
            if (
                not isinstance(resolved_type, str)
                or resolved_type not in COLLECTION_WATCH_XP
                or f"{resolved_type}_{collection_data.get('contentId')}" != item_key
            ):
                return None
            if source == "collection_item":
                resolved_amount = COLLECTION_WATCH_XP[resolved_type]
                resolved_increment = None
            elif source == "collection_review":
                review = collection_data.get("review")
                if not isinstance(review, str) or not review.strip():
                    return None
                resolved_amount, resolved_increment = REVIEW_XP, "totalReviews"
                marker = "reviewXpAwarded"
            elif source == "collection_memory_tag":
                tag = collection_data.get("memoryTag")
                if not isinstance(tag, str) or not tag.strip():
                    return None
                resolved_amount, resolved_increment = MEMORY_TAG_XP, "totalMemoryTags"
                marker = "memoryTagXpAwarded"
            elif source == "collection_rewatch":
                if (type(rewatch_index) is not int or rewatch_index < 1 or rewatch_index > 10000
                        or source_id != f"{item_key}:{rewatch_index}"
                        or collection_data.get("rewatchPendingIndex") != rewatch_index
                        or collection_data.get("rewatchCount") != rewatch_index):
                    return None
                resolved_amount, resolved_increment = REWATCH_XP, None
                marker = f"rewatch{rewatch_index}XpAwarded"
            else:
                raise ValueError("Invalid watched collection event")

        event = event_ref.get(transaction=transaction)
        if event.exists:
            # Preserve the historical event/amount. Recover a missing marker
            # without issuing another award (e.g. interrupted old write).
            if marker and (collection_data.get(marker) is not True or source == "collection_rewatch"):
                recovery = {marker: True}
                if source == "collection_rewatch":
                    recovery["rewatchPendingIndex"] = firestore.DELETE_FIELD
                transaction.set(item_ref, recovery, merge=True)
            return event.to_dict()
        # Historical marker with absent ledger: do not grant an ambiguous bonus
        # automatically. A separate, explicitly approved reconciliation owns it.
        if marker and collection_data.get(marker) is True:
            if source == "collection_rewatch":
                transaction.set(item_ref, {"rewatchPendingIndex": firestore.DELETE_FIELD}, merge=True)
            return None
        user_snapshot = user_ref.get(transaction=transaction)
        user_data = user_snapshot.to_dict() or {}
        already_awarded = (
            int(user_data.get("dailyXpAwarded", 0))
            if user_data.get("dailyXpDate") == today
            else 0
        )
        awarded = min(resolved_amount, max(0, DAILY_XP_CAP - already_awarded))
        previous_xp = int(user_data.get("totalXp", 0))
        new_xp = previous_xp + awarded
        new_level = level_for_xp(new_xp)
        counted_for_collection = True
        collection_count = int(user_data.get("dailyCollectionItemCount", 0))
        if source == "collection_item":
            if user_data.get("dailyCollectionItemDate") != today:
                collection_count = 0
            counted_for_collection = collection_count < DAILY_COLLECTION_ITEM_CAP
            if counted_for_collection:
                collection_count += 1
        event_data = {
            "eventId": event_id,
            "source": source,
            "sourceId": source_id,
            "awardedXp": awarded,
            "countedForCollection": counted_for_collection if source == "collection_item" else None,
            "createdAt": firestore.SERVER_TIMESTAMP,
        }
        transaction.set(event_ref, event_data)
        # The SERVER_TIMESTAMP sentinel is a write-only marker and cannot be
        # JSON-serialized — exclude it from the value returned to the API.
        event_result = {
            key: value for key, value in event_data.items()
            if key != "createdAt"
        }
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
        }.get(resolved_type) if source == "collection_item" else None
        if source == "collection_item":
            profile_update["dailyCollectionItemDate"] = today
            profile_update["dailyCollectionItemCount"] = collection_count
        if counter_field and counted_for_collection:
            profile_update[counter_field] = int(user_data.get(counter_field, 0)) + 1
        if resolved_increment:
            profile_update[resolved_increment] = int(user_data.get(resolved_increment, 0)) + 1
        transaction.set(user_ref, profile_update, merge=True)
        if marker:
            marker_update = {marker: True}
            if source == "collection_rewatch":
                marker_update["rewatchPendingIndex"] = firestore.DELETE_FIELD
            transaction.set(item_ref, marker_update, merge=True)
        return {
            **event_result,
            "previousXp": previous_xp,
            "totalXp": new_xp,
            "currentLevel": new_level,
            "leveledUp": new_level > int(user_data.get("currentLevel", 1)),
        }

    return run_transaction(client, apply)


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

    return run_transaction(client, apply)


def check_and_unlock_badges(uid: str):
    """Unlock server-qualified badges and award their XP bonus exactly once."""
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
        ("first_watch", lambda data: total_items(data) >= 1, 10),
        ("cinema_explorer", lambda data: int(data.get("totalMovies", 0)) >= 5, 25),
        ("anime_starter", lambda data: int(data.get("totalAnime", 0)) >= 1, 15),
        ("critic", lambda data: int(data.get("totalReviews", 0)) >= 10, 50),
        ("memory_builder", lambda data: int(data.get("totalMemoryTags", 0)) >= 10, 50),
        ("100_collection_club", lambda data: total_items(data) >= 100, 150),
        ("500_collection_club", lambda data: total_items(data) >= 500, 400),
        ("legendary_collector", lambda data: total_items(data) >= 1000, 1000),
        ("streak_7", lambda data: int(data.get("currentStreak", 0)) >= 7, 75),
        ("consistency_master", lambda data: int(data.get("currentStreak", 0)) >= 30, 200),
        ("streak_365", lambda data: int(data.get("currentStreak", 0)) >= 365, 5000),
        ("level_20", lambda data: int(data.get("currentLevel", 1)) >= 20, 300),
        ("level_50", lambda data: int(data.get("currentLevel", 1)) >= 50, 2000),
        ("quiz_wizard", lambda data: int(data.get("perfectQuizCount", 0)) >= 10, 100),
    )

    @firestore.transactional
    def apply(transaction):
        snapshot = user_ref.get(transaction=transaction)
        data = snapshot.to_dict() or {}
        existing = data.get("badges") or []
        existing_ids = {
            item.get("id") for item in existing if isinstance(item, dict)
        }
        eligible = [
            (badge_id, bonus)
            for badge_id, qualifies, bonus in badge_rules
            if badge_id not in existing_ids and qualifies(data)
        ]
        if not eligible:
            return []

        # Read every idempotency document before issuing any transaction writes.
        event_refs = {
            badge_id: user_ref.collection("xpHistory").document(
                event_document_id("badge_unlock", badge_id)
            )
            for badge_id, _ in eligible
        }
        event_snapshots = {
            badge_id: event_ref.get(transaction=transaction)
            for badge_id, event_ref in event_refs.items()
        }

        today = datetime.now(timezone.utc).date().isoformat()
        daily_awarded = (
            int(data.get("dailyXpAwarded", 0))
            if data.get("dailyXpDate") == today
            else 0
        )
        total_xp = int(data.get("totalXp", 0))
        unlocked = []
        for badge_id, bonus in eligible:
            event_ref = event_refs[badge_id]
            event_snapshot = event_snapshots[badge_id]
            awarded = 0
            if not event_snapshot.exists:
                awarded = min(bonus, max(0, DAILY_XP_CAP - daily_awarded))
                daily_awarded += awarded
                total_xp += awarded
                transaction.set(event_ref, {
                    "eventId": event_ref.id,
                    "source": "badge_unlock",
                    "sourceId": badge_id,
                    "awardedXp": awarded,
                    "createdAt": firestore.SERVER_TIMESTAMP,
                })
            unlocked.append({
                "id": badge_id,
                "unlockedAt": datetime.now(timezone.utc).isoformat(),
                "xpAwarded": awarded,
            })

        update = {"badges": existing + unlocked}
        if any(not event_snapshots[badge_id].exists for badge_id, _ in eligible):
            new_level = level_for_xp(total_xp)
            update.update({
                "totalXp": total_xp,
                "currentLevel": new_level,
                "levelTitle": level_title(new_level),
                "dailyXpDate": today,
                "dailyXpAwarded": daily_awarded,
            })
        transaction.set(user_ref, update, merge=True)
        return unlocked

    return run_transaction(client, apply)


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
        stored = existing_result.to_dict() or {}
        return {
            "quiz_id": quiz_id,
            "score": stored.get("score"),
            "correct_answers": stored.get("correctAnswers"),
            "total_questions": stored.get("totalQuestions"),
            "xp_earned": stored.get("xpEarned", 0),
            "max_combo": stored.get("maxCombo", 0),
            "question_results": stored.get("questionResults"),
            "new_badges": badges,
        }
    questions = quiz.get("questions")
    if not isinstance(questions, list) or not questions or len(answers) != len(questions):
        raise ValueError("Answer count does not match the stored quiz")
    correct = 0
    question_results = []
    combo = 0
    max_combo = 0
    for index, (answer, question) in enumerate(zip(answers, questions)):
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
        is_correct = answer == expected
        if is_correct:
            correct += 1
            combo += 1
            max_combo = max(max_combo, combo)
        else:
            combo = 0
        question_results.append({
            "index": index,
            "correct": is_correct,
            "correct_answer": expected,
        })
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
    record_activity(uid)
    result_ref.set({
        "quizId": quiz_id,
        "score": score,
        "correctAnswers": correct,
        "totalQuestions": total,
        "xpEarned": int(event.get("awardedXp", 0)),
        "maxCombo": max_combo,
        "questionResults": question_results,
        "completedAt": firestore.SERVER_TIMESTAMP,
    }, merge=True)
    badges = check_and_unlock_badges(uid)
    return {
        "quiz_id": quiz_id,
        "score": score,
        "correct_answers": correct,
        "total_questions": total,
        "xp_earned": int(event.get("awardedXp", 0)),
        "max_combo": max_combo,
        "question_results": question_results,
        "total_xp": event.get("totalXp"),
        "leveled_up": event.get("leveledUp", False),
        "new_badges": badges,
    }
