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
COLLECTION_XP = max(1, int(settings.XP_BASE_MULTIPLIER))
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


def award_verified_event(uid: str, source: str, source_id: str, amount: int):
    """Award a server-calculated event once, applying a per-user daily cap."""
    if not source or not source_id or amount < 0:
        raise ValueError("Invalid verified event")
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    event_id = event_document_id(source, source_id)
    event_ref = user_ref.collection("xpHistory").document(event_id)
    today = datetime.now(timezone.utc).date().isoformat()
    daily_ref = user_ref.collection("xpDaily").document(today)

    @firestore.transactional
    def apply(transaction):
        event = event_ref.get(transaction=transaction)
        if event.exists:
            return event.to_dict()
        user_snapshot = user_ref.get(transaction=transaction)
        daily_snapshot = daily_ref.get(transaction=transaction)
        user_data = user_snapshot.to_dict() or {}
        daily_data = daily_snapshot.to_dict() or {}
        already_awarded = int(daily_data.get("awardedXp", 0))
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
        transaction.set(daily_ref, {
            "day": today,
            "awardedXp": already_awarded + awarded,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }, merge=True)
        transaction.set(user_ref, {
            "totalXp": new_xp,
            "currentLevel": new_level,
            "levelTitle": level_title(new_level),
            "lastActivityDate": firestore.SERVER_TIMESTAMP,
        }, merge=True)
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
        timezone_name = preferences.get("timezone", "UTC")
        try:
            user_tz = ZoneInfo(timezone_name)
        except (ZoneInfoNotFoundError, TypeError):
            user_tz = ZoneInfo("UTC")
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
                return {"currentStreak": previous_streak,
                        "longestStreak": longest, "countedToday": True}
            current = previous_streak + 1 if difference == 1 else 1
        else:
            current = 1
        longest = max(longest, current)
        transaction.set(user_ref, {
            "currentStreak": current,
            "longestStreak": longest,
            "lastActivityDate": firestore.SERVER_TIMESTAMP,
        }, merge=True)
        return {"currentStreak": current, "longestStreak": longest,
                "countedToday": False}

    return apply(client.transaction())


def check_and_unlock_badges(uid: str):
    """Evaluate server-derived profile counters and unlock eligible badges."""
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    badge_rules = (
        ("first_collection", lambda d: sum(int(d.get(k, 0)) for k in
            ("totalMovies", "totalSeries", "totalAnime", "totalManga", "totalComics")) >= 1),
        ("movie_buff", lambda d: int(d.get("totalMovies", 0)) >= 50),
        ("series_binger", lambda d: int(d.get("totalSeries", 0)) >= 20),
        ("anime_fan", lambda d: int(d.get("totalAnime", 0)) >= 30),
        ("manga_collector", lambda d: int(d.get("totalManga", 0)) >= 25),
        ("streak_keeper", lambda d: int(d.get("currentStreak", 0)) >= 7),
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
                unlocked.append({"id": badge_id, "unlockedAt": datetime.now(timezone.utc).isoformat()})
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
