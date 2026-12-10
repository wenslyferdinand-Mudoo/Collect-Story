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
            "id": "first_watch",
            "name": "Premier Pas",
            "description": "Ajoute ton premier contenu à ta collection",
            "iconPath": "assets/badges/first_watch.png",
            "rarity": "common",
            "xpBonus": 10,
        },
        {
            "id": "cinema_explorer",
            "name": "Explorateur",
            "description": "Ajoute 5 films à ta collection",
            "iconPath": "assets/badges/explorer.png",
            "rarity": "common",
            "xpBonus": 25,
        },
        {
            "id": "anime_starter",
            "name": "Otaku Débutant",
            "description": "Ajoute ton premier anime",
            "iconPath": "assets/badges/anime_starter.png",
            "rarity": "common",
            "xpBonus": 15,
        },
        {
            "id": "memory_builder",
            "name": "Architecte de Mémoires",
            "description": "Ajoute 10 tags mémoire à ta collection",
            "iconPath": "assets/badges/memory_builder.png",
            "rarity": "uncommon",
            "xpBonus": 50,
        },
        {
            "id": "critic",
            "name": "Critique",
            "description": "Écris 10 reviews",
            "iconPath": "assets/badges/critic.png",
            "rarity": "uncommon",
            "xpBonus": 50,
        },
        {
            "id": "streak_7",
            "name": "Semaine Parfaite",
            "description": "Maintiens une streak de 7 jours",
            "iconPath": "assets/badges/streak_7.png",
            "rarity": "uncommon",
            "xpBonus": 75,
        },
        {
            "id": "100_collection_club",
            "name": "Club des 100",
            "description": "Atteins 100 items dans ta collection",
            "iconPath": "assets/badges/100_club.png",
            "rarity": "rare",
            "xpBonus": 150,
        },
        {
            "id": "consistency_master",
            "name": "Maître de la Consistance",
            "description": "Maintiens une streak de 30 jours",
            "iconPath": "assets/badges/consistency_master.png",
            "rarity": "rare",
            "xpBonus": 200,
        },
        {
            "id": "quiz_wizard",
            "name": "Sorcier du Quiz",
            "description": "Complète 10 quizzes avec un score parfait",
            "iconPath": "assets/badges/quiz_wizard.png",
            "rarity": "rare",
            "xpBonus": 100,
        },
        {
            "id": "level_20",
            "name": "Maître Collectionneur",
            "description": "Atteins le niveau 20",
            "iconPath": "assets/badges/level_20.png",
            "rarity": "epic",
            "xpBonus": 300,
        },
        {
            "id": "500_collection_club",
            "name": "Club des 500",
            "description": "Atteins 500 items dans ta collection",
            "iconPath": "assets/badges/500_club.png",
            "rarity": "epic",
            "xpBonus": 400,
        },
        {
            "id": "legendary_collector",
            "name": "Collectionneur Légendaire",
            "description": "Atteins 1000 items dans ta collection",
            "iconPath": "assets/badges/legendary.png",
            "rarity": "legendary",
            "xpBonus": 1000,
        },
        {
            "id": "level_50",
            "name": "Immortel du Cinéma",
            "description": "Atteins le niveau 50",
            "iconPath": "assets/badges/level_50.png",
            "rarity": "legendary",
            "xpBonus": 2000,
        },
        {
            "id": "streak_365",
            "name": "Année Parfaite",
            "description": "Maintiens une streak de 365 jours",
            "iconPath": "assets/badges/streak_365.png",
            "rarity": "legendary",
            "xpBonus": 5000,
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

    async def award_collection_activity(
        self,
        user_id: str,
        event_id: str,
        content_type: str,
        *,
        has_review: bool = False,
        has_memory_tag: bool = False,
    ) -> Dict[str, Any]:
        """Atomically award one collection event and persist its idempotency key."""
        counter_fields = {
            "movie": "totalMovies",
            "tv": "totalSeries",
            "series": "totalSeries",
            "anime": "totalAnime",
            "manga": "totalManga",
            "comic": "totalComics",
            "comics": "totalComics",
        }
        counter_field = counter_fields.get(content_type.lower())
        amount = settings.XP_BASE_MULTIPLIER
        if has_review:
            amount += settings.XP_REVIEW_BONUS
        if has_memory_tag:
            amount += settings.XP_MEMORY_TAG_BONUS

        client = get_firestore_client()
        user_ref = client.collection("users").document(user_id)
        legacy_ref = client.collection("userStats").document(user_id)
        event_ref = user_ref.collection("gamificationEvents").document(
            f"collection_{event_id}"
        )

        @gcf.transactional
        def _update(transaction):
            event_snapshot = event_ref.get(transaction=transaction)
            user_snapshot = user_ref.get(transaction=transaction)
            legacy_snapshot = legacy_ref.get(transaction=transaction)
            if event_snapshot.exists:
                return {
                    "already_processed": True,
                    "xp_added": 0,
                    "total_xp": None,
                }

            user = user_snapshot.to_dict() or {}
            legacy = legacy_snapshot.to_dict() or {}
            previous_xp = max(
                int(user.get("totalXp") or 0),
                int(legacy.get("totalXp") or 0),
            )
            previous_level = _level_for_xp(previous_xp)
            new_xp = previous_xp + amount
            new_level = _level_for_xp(new_xp)

            updates = {
                "totalXp": new_xp,
                "currentLevel": new_level,
                "levelTitle": _title_for_level(new_level),
                "updatedAt": gcf.SERVER_TIMESTAMP,
            }
            counter_value = None
            if counter_field:
                counter_value = int(user.get(counter_field) or 0) + 1
                updates[counter_field] = counter_value

            badges = list(user.get("badges") or [])
            known_badges = {
                item.get("id") for item in badges if isinstance(item, dict)
            }
            for legacy_badge in legacy.get("badges") or []:
                if (
                    isinstance(legacy_badge, dict)
                    and legacy_badge.get("id") not in known_badges
                ):
                    badges.append(legacy_badge)
                    known_badges.add(legacy_badge.get("id"))

            total_movies = int(user.get("totalMovies") or 0)
            total_series = int(user.get("totalSeries") or 0)
            total_anime = int(user.get("totalAnime") or 0)
            total_manga = int(user.get("totalManga") or 0)
            total_comics = int(user.get("totalComics") or 0)
            if counter_field == "totalMovies":
                total_movies = counter_value
            elif counter_field == "totalSeries":
                total_series = counter_value
            elif counter_field == "totalAnime":
                total_anime = counter_value
            elif counter_field == "totalManga":
                total_manga = counter_value
            elif counter_field == "totalComics":
                total_comics = counter_value
            total_items = (
                total_movies + total_series + total_anime + total_manga + total_comics
            )

            eligible_ids = []
            if total_items >= 1:
                eligible_ids.append("first_watch")
            if total_movies >= 5:
                eligible_ids.append("cinema_explorer")
            if total_anime >= 1:
                eligible_ids.append("anime_starter")
            if total_items >= 100:
                eligible_ids.append("100_collection_club")
            if total_items >= 500:
                eligible_ids.append("500_collection_club")
            if total_items >= 1000:
                eligible_ids.append("legendary_collector")
            if has_review:
                eligible_ids.append("critic")
            if has_memory_tag:
                eligible_ids.append("memory_builder")
            if new_level >= 20:
                eligible_ids.append("level_20")
            if new_level >= 50:
                eligible_ids.append("level_50")

            badge_by_id = {badge["id"]: badge for badge in self.BADGES}
            awarded_ids = []
            for badge_id in eligible_ids:
                badge = badge_by_id.get(badge_id)
                if badge and badge_id not in known_badges:
                    badges.append(
                        {
                            "id": badge["id"],
                            "name": badge["name"],
                            "description": badge["description"],
                            "iconPath": badge["iconPath"],
                            "rarity": badge["rarity"],
                            "xpBonus": badge["xpBonus"],
                            "isUnlocked": True,
                            "unlockedAt": gcf.SERVER_TIMESTAMP,
                        }
                    )
                    known_badges.add(badge_id)
                    awarded_ids.append(badge_id)

            if badges:
                updates["badges"] = badges

            transaction.set(user_ref, updates, merge=True)
            transaction.set(
                event_ref,
                {
                    "eventType": "collection_added",
                    "sourceId": event_id,
                    "contentType": content_type,
                    "xpAwarded": amount,
                    "processedAt": gcf.SERVER_TIMESTAMP,
                },
            )
            return {
                "already_processed": False,
                "xp_added": amount,
                "total_xp": new_xp,
                "previous_level": previous_level,
                "new_level": new_level,
                "leveled_up": new_level > previous_level,
                "counter_field": counter_field,
                "counter_value": counter_value,
                "badges": awarded_ids,
            }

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
                    "iconPath": badge["iconPath"],
                    "rarity": badge["rarity"],
                    "xpBonus": badge["xpBonus"],
                    "isUnlocked": True,
                    "unlockedAt": gcf.SERVER_TIMESTAMP,
                }
            )
            transaction.set(
                user_ref,
                {"badges": badges, "updatedAt": gcf.SERVER_TIMESTAMP},
                merge=True,
            )
            return True

        return _update(client.transaction())


async def add_xp_for_collection(
    user_id: str,
    event_id: str,
    content_type: str,
    *,
    has_review: bool = False,
    has_memory_tag: bool = False,
) -> Dict[str, Any]:
    """Award one collection event; retries are idempotent by collection ID."""
    service = GamificationService()
    return await service.award_collection_activity(
        user_id,
        event_id,
        content_type,
        has_review=has_review,
        has_memory_tag=has_memory_tag,
    )
