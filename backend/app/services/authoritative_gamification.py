"""Trusted, idempotent gamification operations.

Only backend code calls these functions. Client-supplied XP amounts, scores and
badge identifiers are deliberately not accepted by the HTTP API.
"""
from datetime import date, datetime, time, timedelta, timezone
from hashlib import sha256
import logging
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from google.cloud import firestore
from fastapi import HTTPException
from app.core.firebase import get_firestore_client, new_profile_payload
from app.core.firestore_transactions import run_transaction
from app.core.config import settings
from app.core.account_deletion import require_account_writable

logger = logging.getLogger(__name__)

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
FIRESTORE_INT_MAX = 2**63 - 1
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
    return 150 * level


def level_for_xp(total_xp: int) -> int:
    return max(1, total_xp // 150)


class ProfileReconciliationConflict(HTTPException):
    """Deliberate profile-reconciliation gate, distinct from account deletion."""

    def __init__(self, detail: str):
        super().__init__(status_code=409, detail=detail)


class ProfileProgressionConflict(ProfileReconciliationConflict):
    def __init__(self):
        super().__init__("Profile progression requires reconciliation")


def profile_counter(data: dict, field: str, default=None, *, minimum: int = 0) -> int:
    """Keep legacy malformed values unknown; never silently coerce them."""
    value = data.get(field, default)
    if type(value) is not int or not minimum <= value <= FIRESTORE_INT_MAX:
        raise ProfileProgressionConflict()
    return value


def checked_counter_sum(value: int, increment: int) -> int:
    result = value + increment
    if not 0 <= result <= FIRESTORE_INT_MAX:
        raise ProfileProgressionConflict()
    return result


def daily_counter(data: dict, field: str, date_field: str, today: str) -> int:
    count = profile_counter(data, field, 0)
    day = data.get(date_field)
    if day is None and count == 0:
        return 0
    try:
        if not isinstance(day, str) or date.fromisoformat(day).isoformat() != day or day > today:
            raise ValueError("invalid day")
    except ValueError:
        raise ProfileProgressionConflict() from None
    return count if day == today else 0


def profile_badges(data: dict) -> list:
    value = data.get("badges", [])
    if not isinstance(value, list):
        raise ProfileProgressionConflict()
    return value


def level_title(level: int) -> str:
    title = LEVEL_TITLES[0][1]
    for threshold, candidate in LEVEL_TITLES:
        if level >= threshold:
            title = candidate
    return title


def event_document_id(source: str, source_id: str) -> str:
    return sha256(f"{source}:{source_id}".encode("utf-8")).hexdigest()


def _score_quiz(quiz: dict, answers: list[int]) -> dict:
    questions = quiz.get("questions")
    if not isinstance(questions, list) or not questions or len(answers) != len(questions):
        raise ValueError("Answer count does not match the stored quiz")
    correct = combo = max_combo = 0
    question_results = []
    for index, (answer, question) in enumerate(zip(answers, questions)):
        if type(answer) is not int or not isinstance(question, dict):
            raise ValueError("Invalid answer or stored question")
        expected = question.get("correct_answer")
        options = question.get("options")
        if (type(expected) is not int or not isinstance(options, list)
                or not 0 <= expected < len(options) or not 0 <= answer < len(options)):
            raise ValueError("Stored quiz is malformed or answer index is invalid")
        is_correct = answer == expected
        if is_correct:
            correct += 1
            combo += 1
            max_combo = max(max_combo, combo)
        else:
            combo = 0
        correction = {"index": index, "correct": is_correct, "correct_answer": expected}
        explanation = question.get("explanation")
        if isinstance(explanation, str) and explanation.strip():
            correction["explanation"] = explanation
        question_results.append(correction)
    total = len(questions)
    return {
        "score": round(correct * 100 / total),
        "correctAnswers": correct, "totalQuestions": total,
        "maxCombo": max_combo, "questionResults": question_results,
    }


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
    quiz_answers: list[int] | None = None,
):
    """Award an idempotent server event, optionally gated by its persisted collection item.

    The collection guard reads eligibility in the same transaction as the XP
    history and profile; a stale HTTP payload cannot grant rewards.
    """
    if not source or not source_id or amount < 0:
        raise ValueError("Invalid verified event")
    if ((source == "quiz_completion") != (quiz_answers is not None)
            or (quiz_answers is not None and require_watched_collection)):
        raise ValueError("Invalid quiz event")
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    event_id = event_document_id(source, source_id)
    event_ref = user_ref.collection("xpHistory").document(event_id)
    event_time = datetime.now(timezone.utc)
    today = event_time.date().isoformat()

    @firestore.transactional
    def apply(transaction):
        require_account_writable(client, transaction, uid)
        resolved_amount = amount
        resolved_type = content_type
        resolved_increment = increment_field
        item_ref = None
        marker = None
        collection_data = {}
        quiz_result_ref = None
        quiz_result = None
        if quiz_answers is not None:
            quiz_result_ref = (client.collection("userQuizResults").document(uid)
                               .collection("results").document(source_id))
            stored_result = quiz_result_ref.get(transaction=transaction)
            if stored_result.exists:
                # A result from an older implementation remains authoritative.
                return {"quizResult": stored_result.to_dict() or {}, "alreadyCompleted": True}
            quiz_snapshot = client.collection("quizzes").document(source_id).get(transaction=transaction)
            if not quiz_snapshot.exists:
                return None
            quiz_result = _score_quiz(quiz_snapshot.to_dict() or {}, quiz_answers)
            resolved_amount = round(QUIZ_XP_MAX * quiz_result["correctAnswers"] / quiz_result["totalQuestions"])
            resolved_increment = ("perfectQuizCount"
                                  if quiz_result["correctAnswers"] == quiz_result["totalQuestions"] else None)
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
            if quiz_result_ref is not None:
                # A legacy ledger with no immutable result cannot reveal which
                # answers were originally accepted. Never fabricate one.
                raise HTTPException(status_code=409, detail="Quiz reward already recorded; reconciliation required")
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
        already_awarded = daily_counter(user_data, "dailyXpAwarded", "dailyXpDate", today)
        awarded = min(resolved_amount, max(0, DAILY_XP_CAP - already_awarded))
        previous_xp = profile_counter(user_data, "totalXp", 0)
        previous_level = profile_counter(user_data, "currentLevel", 1, minimum=1)
        new_xp = checked_counter_sum(previous_xp, awarded)
        new_level = level_for_xp(new_xp)
        counted_for_collection = True
        if source == "collection_item":
            collection_count = daily_counter(
                user_data, "dailyCollectionItemCount", "dailyCollectionItemDate", today,
            )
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
            profile_update[counter_field] = checked_counter_sum(profile_counter(user_data, counter_field, 0), 1)
        if resolved_increment:
            profile_update[resolved_increment] = checked_counter_sum(
                profile_counter(user_data, resolved_increment, 0), 1,
            )
        if quiz_result_ref is not None:
            # Quiz completion, XP ledger and first activity share one transaction.
            activity_update, _ = _activity_updates(user_data, event_time)
            profile_update.update(activity_update)
        if not user_snapshot.exists:
            profile_update = {**new_profile_payload(uid), **profile_update}
        transaction.set(event_ref, event_data)
        transaction.set(user_ref, profile_update, merge=True)
        if marker:
            marker_update = {marker: True}
            if source == "collection_rewatch":
                marker_update["rewatchPendingIndex"] = firestore.DELETE_FIELD
            transaction.set(item_ref, marker_update, merge=True)
        if quiz_result_ref is not None and quiz_result is not None:
            quiz_result = {"quizId": source_id, **quiz_result, "xpEarned": awarded}
            transaction.set(quiz_result_ref, {**quiz_result, "completedAt": firestore.SERVER_TIMESTAMP})
            event_result["quizResult"] = quiz_result
        return {
            **event_result,
            "previousXp": previous_xp,
            "totalXp": new_xp,
            "currentLevel": new_level,
            "leveledUp": new_level > previous_level,
        }

    return run_transaction(client, apply)


def _activity_updates(data: dict, now: datetime) -> tuple[dict, dict]:
    """Calculate streak and preserved preferences from the transaction snapshot."""
    preferences = data.get("preferences", {})
    if not isinstance(preferences, dict):
        raise ProfileReconciliationConflict("Profile preferences require reconciliation")
    timezone_name = preferences.get("timezone", "UTC")
    try:
        user_tz = ZoneInfo(timezone_name)
    except (ZoneInfoNotFoundError, TypeError, ValueError):
        raise ProfileReconciliationConflict("Profile preferences require reconciliation") from None
    timezone_changed = preferences.get("timezone") != timezone_name
    if timezone_changed:
        preferences = {**preferences, "timezone": timezone_name}
    today = now.astimezone(user_tz).date()
    next_activity_check = datetime.combine(
        today + timedelta(days=1), time.min, tzinfo=user_tz,
    ).astimezone(timezone.utc).isoformat()
    last = data.get("lastActivityDate")
    if hasattr(last, "to_datetime"):
        last = last.to_datetime()
    previous_streak = profile_counter(data, "currentStreak", 0)
    longest = profile_counter(data, "longestStreak", 0)
    if isinstance(last, str):
        try:
            last = datetime.fromisoformat(last)
            if last.tzinfo is None:
                raise ValueError("legacy date has no timezone")
        except ValueError:
            raise ProfileReconciliationConflict("Profile activity requires reconciliation") from None
    if last is not None and not isinstance(last, datetime):
        raise ProfileReconciliationConflict("Profile activity requires reconciliation")
    if last is None and previous_streak:
        raise ProfileReconciliationConflict("Profile activity requires reconciliation")
    if isinstance(last, datetime):
        if last.tzinfo is None:
            last = last.replace(tzinfo=timezone.utc)
        last_day = last.astimezone(user_tz).date()
        difference = (today - last_day).days
        if difference < 0:
            raise ProfileReconciliationConflict("Profile activity requires reconciliation")
        if difference == 0:
            update = {"preferences": preferences} if timezone_changed else {}
            return update, {
                "previousStreak": previous_streak,
                "currentStreak": previous_streak,
                "newStreak": previous_streak,
                "longestStreak": longest,
                "countedToday": True,
                "nextActivityCheckAt": next_activity_check,
            }
        current = checked_counter_sum(previous_streak, 1) if difference == 1 else 1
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
    return update, {
        "previousStreak": previous_streak,
        "currentStreak": current,
        "newStreak": current,
        "longestStreak": longest,
        "countedToday": False,
        "nextActivityCheckAt": next_activity_check,
    }


def record_activity(uid: str):
    """Update streak once per local calendar day using the user's IANA timezone."""
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)

    @firestore.transactional
    def apply(transaction):
        require_account_writable(client, transaction, uid)
        snapshot = user_ref.get(transaction=transaction)
        update, result = _activity_updates(snapshot.to_dict() or {}, datetime.now(timezone.utc))
        if not snapshot.exists:
            update = {**new_profile_payload(uid), **update}
        if update:
            transaction.set(user_ref, update, merge=True)
        return result

    return run_transaction(client, apply)


# The same qualification counters drive unlocks and client-visible progress.
# Missing canonical counters start at zero; malformed legacy values are unknown.
_BADGE_ITEM_FIELDS = ("totalMovies", "totalSeries", "totalAnime", "totalManga", "totalComics")
BADGE_RULES = (
    ("first_watch", _BADGE_ITEM_FIELDS, 1, 10),
    ("cinema_explorer", ("totalMovies",), 5, 25),
    ("anime_starter", ("totalAnime",), 1, 15),
    ("critic", ("totalReviews",), 10, 50),
    ("memory_builder", ("totalMemoryTags",), 10, 50),
    ("100_collection_club", _BADGE_ITEM_FIELDS, 100, 150),
    ("500_collection_club", _BADGE_ITEM_FIELDS, 500, 400),
    ("legendary_collector", _BADGE_ITEM_FIELDS, 1000, 1000),
    ("streak_7", ("currentStreak",), 7, 75),
    ("consistency_master", ("currentStreak",), 30, 200),
    ("streak_365", ("currentStreak",), 365, 5000),
    ("level_20", ("currentLevel",), 20, 300),
    ("level_50", ("currentLevel",), 50, 2000),
    ("quiz_wizard", ("perfectQuizCount",), 10, 100),
)


def badge_progress(data: dict) -> dict:
    progress = {}
    for badge_id, fields, target, bonus in BADGE_RULES:
        values = [data.get(field, 1 if field == "currentLevel" else 0) for field in fields]
        if any(type(value) is not int or not 0 <= value <= FIRESTORE_INT_MAX for value in values):
            continue
        progress[badge_id] = {"current": sum(values), "target": target, "max_bonus": bonus}
    return progress


def check_and_unlock_badges(uid: str):
    """Unlock server-qualified badges and award their XP bonus exactly once."""
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)

    @firestore.transactional
    def apply(transaction):
        require_account_writable(client, transaction, uid)
        snapshot = user_ref.get(transaction=transaction)
        data = snapshot.to_dict() or {}
        existing = profile_badges(data)
        if any(not isinstance(item, dict) or not isinstance(item.get("id"), str)
               or not item["id"] for item in existing):
            raise ProfileProgressionConflict()
        existing_ids = {
            item.get("id") for item in existing if isinstance(item, dict)
        }
        eligible = [
            (badge_id, progress["max_bonus"])
            for badge_id, progress in badge_progress(data).items()
            if badge_id not in existing_ids and progress["current"] >= progress["target"]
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
        daily_awarded = daily_counter(data, "dailyXpAwarded", "dailyXpDate", today)
        total_xp = profile_counter(data, "totalXp", 0)
        unlocked = []
        for badge_id, bonus in eligible:
            event_ref = event_refs[badge_id]
            event_snapshot = event_snapshots[badge_id]
            awarded = 0
            if not event_snapshot.exists:
                awarded = min(bonus, max(0, DAILY_XP_CAP - daily_awarded))
                daily_awarded += awarded
                total_xp = checked_counter_sum(total_xp, awarded)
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


def evaluate_badges_after_commit(uid: str) -> tuple[list, str]:
    """Keep a committed activity/result distinct from secondary badge evaluation."""
    badge_status = "confirmed"
    try:
        badges = check_and_unlock_badges(uid)
    except ProfileProgressionConflict:
        badge_status, badges = "reconciliation_required", []
        logger.warning("badge_reconciliation_required")
    except HTTPException as exc:
        if exc.status_code != 503:
            # In particular, never turn a deletion lock into a success.
            raise
        badge_status, badges = "retry_pending", []
        logger.warning("badge_retry_pending")
    return badges, badge_status


def complete_verified_quiz(uid: str, quiz_id: str, answers: list[int]):
    """Persist the first verified result and its reward in one transaction."""
    if (not quiz_id or "/" in quiz_id or len(quiz_id) > 128
            or not isinstance(answers, list) or not 1 <= len(answers) <= 100):
        raise ValueError("Quiz ID and answers are required")
    event = award_verified_event(uid, "quiz_completion", quiz_id, 0, quiz_answers=answers)
    if event is None:
        return None
    stored = event["quizResult"]
    first_completion = not event.get("alreadyCompleted")
    badges, badge_status = evaluate_badges_after_commit(uid)
    result = {
        "quiz_id": quiz_id,
        "already_completed": not first_completion,
        "score": stored.get("score"),
        "correct_answers": stored.get("correctAnswers"),
        "total_questions": stored.get("totalQuestions"),
        "xp_earned": stored.get("xpEarned", 0),
        "max_combo": stored.get("maxCombo", 0),
        "question_results": stored.get("questionResults"),
        "new_badges": badges,
        "badge_status": badge_status,
    }
    if first_completion:
        result.update({"total_xp": event.get("totalXp"), "leveled_up": event.get("leveledUp", False)})
    return result
