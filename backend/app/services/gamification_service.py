"""
Collect Story - Gamification Service
Server-authoritative XP, levels, badges, and collection counters.
"""

from typing import Any, Dict, List

from google.cloud import firestore as gcf

from app.core.config import settings
from app.core.firebase import get_firestore_client


_LEVEL_TITLES = [
    (1, "Beginner Watcher"),
    (5, "Cinema Explorer"),
    (10, "Movie Archivist"),
    (15, "Series Master"),
    (20, "Master Collector"),
    (25, "Cinema Legend"),
    (30, "Ultimate Collector"),
    (50, "Immortel du Cinéma"),
]


def _level_for_xp(total_xp: int) -> int:
    """Keep the XP curve aligned with the Flutter UserEntity formula."""
    level = 1
    while round(100 * (level + 1) * 1.5) <= total_xp:
        level += 1
    return level


def _title_for_level(level: int) -> str:
    title = _LEVEL_TITLES[0][1]
    for threshold, candidate in _LEVEL_TITLES:
        if level >= threshold:
            title = candidate
    return title


class GamificationService:
    """Mutate authoritative gamification fields only through Firebase Admin."""

    BADGES = [
        {
            "id": "first_collection",
            "name": "First Steps",
            "description": "Add your first item to collection",
            "icon": "🏁",
            "rarity": "common",
        },
        {
            "id": "movie_buff",
            "name": "Movie Buff",
            "description": "Add 50 movies to your collection",
            "icon": "🎬",
            "rarity": "rare",
        },
        {
            "id": "series_binger",
            "name": "Series Binger",
            "description": "Add 20 TV series to your collection",
            "icon": "📺",
            "rarity": "rare",
        },
        {
            "id": "anime_fan",
            "name": "Anime Fan",
            "description": "Add 30 anime to your collection",
            "icon": "🍜",
            "rarity": "rare",
        },
        {
            "id": "manga_collector",
            "name": "Manga Collector",
            "description": "Add 25 manga to your collection",
            "icon": "📚",
            "rarity": "epic",
        },
        {
            "id": "quiz_master",
            "name": "Quiz Master",
            "description": "Complete 10 quizzes with 100% score",
            "icon": "🏆",
            "rarity": "legendary",
        },
        {
            "id": "streak_keeper",
            "name": "Streak Keeper",
            "description": "Maintain a 7-day streak",
            "icon": "🔥",
            "rarity": "rare",
        },
        {
            "id": "memory_maker",
            "name": "Memory Maker",
            "description": "Add memory tags to 20 items",
            "icon": "📝",
            "rarity": "common",
        },
    ]

    def get_all_badges(self) -> List[Dict[str, Any]]:
        return self.BADGES

    async def add_xp(self, user_id: str, amount: int, reason: str) -> Dict[str, Any]:
        """Add server-calculated XP to users/{uid} in a transaction."""
        if amount <= 0:
            return {"xp_added": 0, "total_xp": 0, "reason": reason}

        client = get_firestore_client()
        user_ref = client.collection("users").document(user_id)
        legacy_ref = client.collection("userStats").document(user_id)

        @gcf.transactional
        def _update(transaction):
            snapshot = user_ref.get(transaction=transaction)
            legacy_snapshot = legacy_ref.get(transaction=transaction)
            user = snapshot.to_dict() or {}
            legacy = legacy_snapshot.to_dict() or {}
            old_xp = max(
                int(user.get("totalXp") or 0),
                int(legacy.get("totalXp") or 0),
            )
            old_level = _level_for_xp(old_xp)
            new_xp = old_xp + amount
            new_level = _level_for_xp(new_xp)
            transaction.set(
                user_ref,
                {
                    "totalXp": new_xp,
                    "currentLevel": new_level,
                    "levelTitle": _title_for_level(new_level),
                    "updatedAt": gcf.SERVER_TIMESTAMP,
                },
                merge=True,
            )
            return {
                "xp_added": amount,
                "total_xp": new_xp,
                "old_level": old_level,
                "new_level": new_level,
                "leveled_up": new_level > old_level,
                "reason": reason,
            }

        return _update(client.transaction())

    def increment_content_count(self, user_id: str, content_type: str) -> Dict[str, int]:
        """Increment the server-owned counter for a successfully added item."""
        fields = {
            "movie": "totalMovies",
            "tv": "totalSeries",
            "series": "totalSeries",
            "anime": "totalAnime",
            "manga": "totalManga",
            "comic": "totalComics",
            "comics": "totalComics",
        }
        field = fields.get(content_type.lower())
        if field is None:
            return {}

        client = get_firestore_client()
        user_ref = client.collection("users").document(user_id)

        @gcf.transactional
        def _update(transaction):
            snapshot = user_ref.get(transaction=transaction)
            user = snapshot.to_dict() or {}
            new_value = int(user.get(field) or 0) + 1
            transaction.set(
                user_ref,
                {field: new_value, "updatedAt": gcf.SERVER_TIMESTAMP},
                merge=True,
            )
            return {field: new_value}

        return _update(client.transaction())

    async def check_and_award_badge(self, user_id: str, badge_id: str) -> bool:
        """Award a known badge once; badge contents are selected by the server."""
        badge = next((item for item in self.BADGES if item["id"] == badge_id), None)
        if badge is None:
            return False

        client = get_firestore_client()
        user_ref = client.collection("users").document(user_id)
        legacy_ref = client.collection("userStats").document(user_id)

        @gcf.transactional
        def _update(transaction):
            snapshot = user_ref.get(transaction=transaction)
            legacy_snapshot = legacy_ref.get(transaction=transaction)
            user = snapshot.to_dict() or {}
            legacy = legacy_snapshot.to_dict() or {}
            badges = list(user.get("badges") or [])
            known_badge_ids = {
                item.get("id") for item in badges if isinstance(item, dict)
            }
            for legacy_badge in legacy.get("badges") or []:
                if (
                    isinstance(legacy_badge, dict)
                    and legacy_badge.get("id") not in known_badge_ids
                ):
                    badges.append(legacy_badge)
                    known_badge_ids.add(legacy_badge.get("id"))
            if badge_id in known_badge_ids:
                return False

            badges.append(
                {
                    "id": badge["id"],
                    "name": badge["name"],
                    "description": badge["description"],
                    "icon": badge["icon"],
                    "rarity": badge["rarity"],
                    "awardedAt": gcf.SERVER_TIMESTAMP,
                }
            )
            transaction.set(
                user_ref,
                {"badges": badges, "updatedAt": gcf.SERVER_TIMESTAMP},
                merge=True,
            )
            return True

        awarded = _update(client.transaction())
        if awarded:
            await self.add_xp(user_id, 100, f"Badge earned: {badge['name']}")
        return awarded


async def add_xp_for_collection(
    user_id: str,
    content_type: str,
    *,
    has_review: bool = False,
    has_memory_tag: bool = False,
) -> Dict[str, Any]:
    """Award collection XP and counters using server-derived request data."""
    service = GamificationService()
    amount = settings.XP_BASE_MULTIPLIER
    if has_review:
        amount += settings.XP_REVIEW_BONUS
    if has_memory_tag:
        amount += settings.XP_MEMORY_TAG_BONUS

    result = await service.add_xp(
        user_id,
        amount,
        f"Added {content_type} to collection",
    )
    counters = service.increment_content_count(user_id, content_type)

    await service.check_and_award_badge(user_id, "first_collection")
    if counters.get("totalMovies", 0) >= 50:
        await service.check_and_award_badge(user_id, "movie_buff")
    if counters.get("totalSeries", 0) >= 20:
        await service.check_and_award_badge(user_id, "series_binger")
    if counters.get("totalAnime", 0) >= 30:
        await service.check_and_award_badge(user_id, "anime_fan")
    if counters.get("totalManga", 0) >= 25:
        await service.check_and_award_badge(user_id, "manga_collector")

    return result
