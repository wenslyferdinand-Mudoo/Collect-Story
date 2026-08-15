"""
Collect Story - Gamification Service
Business logic for XP, levels, badges, and streaks
"""

from typing import Dict, Any, List
from datetime import datetime, timedelta

from app.core.config import settings
from app.core.firebase import firestore, get_db_service, calculate_level, title_for_level


class GamificationService:
    """Gamification engine for Collect Story"""
    
    # Predefined badges — kept in one canonical registry so the server can
    # validate badge IDs awarded by the Flutter client. The Flutter UI owns
    # localized names, asset icons, and xpBonus values; the backend only stores
    # the id and awardedAt timestamp in the user document.
    BADGES = [
        # Original backend badges
        {
            "id": "first_collection",
            "name": "First Steps",
            "description": "Add your first item to collection",
            "icon": "🏁",
            "rarity": "common"
        },
        {
            "id": "movie_buff",
            "name": "Movie Buff",
            "description": "Add 50 movies to your collection",
            "icon": "🎬",
            "rarity": "rare"
        },
        {
            "id": "series_binger",
            "name": "Series Binger",
            "description": "Add 20 TV series to your collection",
            "icon": "📺",
            "rarity": "rare"
        },
        {
            "id": "anime_fan",
            "name": "Anime Fan",
            "description": "Add 30 anime to your collection",
            "icon": "🍜",
            "rarity": "rare"
        },
        {
            "id": "manga_collector",
            "name": "Manga Collector",
            "description": "Add 25 manga to your collection",
            "icon": "📚",
            "rarity": "epic"
        },
        {
            "id": "quiz_master",
            "name": "Quiz Master",
            "description": "Complete 10 quizzes with 100% score",
            "icon": "🏆",
            "rarity": "legendary"
        },
        {
            "id": "streak_keeper",
            "name": "Streak Keeper",
            "description": "Maintain a 7-day streak",
            "icon": "🔥",
            "rarity": "rare"
        },
        {
            "id": "memory_maker",
            "name": "Memory Maker",
            "description": "Add memory tags to 20 items",
            "icon": "📝",
            "rarity": "common"
        },
        # Flutter client badge IDs
        {
            "id": "first_watch",
            "name": "First Watch",
            "description": "Add your first content to the collection",
            "icon": "🏁",
            "rarity": "common"
        },
        {
            "id": "cinema_explorer",
            "name": "Cinema Explorer",
            "description": "Add 5 movies to your collection",
            "icon": "🎬",
            "rarity": "common"
        },
        {
            "id": "anime_starter",
            "name": "Anime Starter",
            "description": "Add your first anime to the collection",
            "icon": "🍜",
            "rarity": "common"
        },
        {
            "id": "memory_builder",
            "name": "Memory Builder",
            "description": "Add memory tags to your collection",
            "icon": "📝",
            "rarity": "uncommon"
        },
        {
            "id": "critic",
            "name": "Critic",
            "description": "Write reviews for your collection items",
            "icon": "✍️",
            "rarity": "uncommon"
        },
        {
            "id": "streak_7",
            "name": "Perfect Week",
            "description": "Maintain a 7-day streak",
            "icon": "🔥",
            "rarity": "uncommon"
        },
        {
            "id": "100_collection_club",
            "name": "100 Club",
            "description": "Reach 100 items in your collection",
            "icon": "💯",
            "rarity": "rare"
        },
        {
            "id": "consistency_master",
            "name": "Consistency Master",
            "description": "Maintain a 30-day streak",
            "icon": "🔥",
            "rarity": "rare"
        },
        {
            "id": "quiz_wizard",
            "name": "Quiz Wizard",
            "description": "Complete quizzes with perfect scores",
            "icon": "🧙",
            "rarity": "rare"
        },
        {
            "id": "level_20",
            "name": "Collection Master",
            "description": "Reach level 20",
            "icon": "🎖️",
            "rarity": "epic"
        },
        {
            "id": "500_collection_club",
            "name": "500 Club",
            "description": "Reach 500 items in your collection",
            "icon": "🏅",
            "rarity": "epic"
        },
        {
            "id": "genre_diversifier",
            "name": "Genre Diversifier",
            "description": "Collect content across 15 genres",
            "icon": "🌈",
            "rarity": "epic"
        },
        {
            "id": "legendary_collector",
            "name": "Legendary Collector",
            "description": "Reach 1000 items in your collection",
            "icon": "👑",
            "rarity": "legendary"
        },
        {
            "id": "level_50",
            "name": "Immortel du Cinéma",
            "description": "Reach level 50",
            "icon": "🏆",
            "rarity": "legendary"
        },
        {
            "id": "streak_365",
            "name": "Perfect Year",
            "description": "Maintain a 365-day streak",
            "icon": "🔥",
            "rarity": "legendary"
        },
    ]
    
    def get_all_badges(self) -> List[Dict[str, Any]]:
        """Get all available badges"""
        return self.BADGES
    
    async def add_xp(self, user_id: str, amount: int, reason: str) -> Dict[str, Any]:
        """Add XP to user and handle level up"""
        db = get_db_service()
        
        # Get current stats
        stats = db.get_user_stats(user_id) or {
            "userId": user_id,
            "totalXp": 0,
            "currentLevel": 1
        }
        
        old_level = stats.get("currentLevel", 1)
        old_xp = stats.get("totalXp", 0)

        # Add XP
        new_xp = old_xp + amount
        new_level = calculate_level(new_xp)

        # Update stats in the canonical users/{uid} document
        stats["totalXp"] = new_xp
        stats["currentLevel"] = new_level
        stats["levelTitle"] = title_for_level(new_level)
        stats["lastActivityDate"] = firestore.SERVER_TIMESTAMP
        db.update_user_stats(user_id, stats)

        # Check for level up
        leveled_up = new_level > old_level

        return {
            "xp_added": amount,
            "total_xp": new_xp,
            "old_level": old_level,
            "new_level": new_level,
            "leveled_up": leveled_up,
            "reason": reason
        }
    
    async def check_and_award_badge(self, user_id: str, badge_id: str) -> bool:
        """Check if user qualifies for badge and award it"""
        db = get_db_service()
        
        stats = db.get_user_stats(user_id)
        if not stats:
            return False
        
        current_badges = stats.get("badges", [])
        
        # Check if already has badge
        if any(b["id"] == badge_id for b in current_badges):
            return False
        
        # Get badge info
        badge = next((b for b in self.BADGES if b["id"] == badge_id), None)
        if not badge:
            return False
        
        # Add badge
        badge_award = {
            "id": badge_id,
            "awardedAt": firestore.SERVER_TIMESTAMP
        }
        current_badges.append(badge_award)
        stats["badges"] = current_badges
        
        db.update_user_stats(user_id, stats)
        
        # Award XP for badge
        await self.add_xp(user_id, 100, f"Badge earned: {badge['name']}")
        
        return True
    
    async def update_streak(self, user_id: str) -> Dict[str, Any]:
        """Update user's activity streak in the canonical users/{uid} document."""
        db = get_db_service()

        streak = db.get_user_streak(user_id) or {
            "currentStreak": 0,
            "longestStreak": 0,
            "lastActivityDate": None,
        }

        now = datetime.now(timezone.utc)
        last_activity = streak.get("lastActivityDate")

        if last_activity:
            # Firestore returns timestamps as datetime objects with UTC tzinfo.
            if hasattr(last_activity, "to_datetime"):
                last_date = last_activity.to_datetime()
            elif isinstance(last_activity, datetime):
                last_date = last_activity
            else:
                # Fallback for legacy ISO strings during migration.
                last_date = datetime.fromisoformat(last_activity)

            days_since = (now.date() - last_date.date()).days

            if days_since == 0:
                # Already active today
                streak["lastActivityDate"] = firestore.SERVER_TIMESTAMP
                db.update_streak(user_id, streak)
                return streak
            elif days_since == 1:
                # Continue streak
                streak["currentStreak"] += 1
            elif days_since <= settings.STREAK_RESET_HOURS / 24:
                # Within grace period, continue streak
                streak["currentStreak"] += 1
            else:
                # Streak broken
                streak["currentStreak"] = 1
        else:
            # First activity
            streak["currentStreak"] = 1

        # Update longest streak
        if streak["currentStreak"] > streak["longestStreak"]:
            streak["longestStreak"] = streak["currentStreak"]

        streak["lastActivityDate"] = firestore.SERVER_TIMESTAMP
        db.update_streak(user_id, streak)

        # Award XP for streak
        streak_xp = min(streak["currentStreak"] * 5, 50)  # Cap at 50 XP
        await self.add_xp(user_id, streak_xp, f"{streak['currentStreak']} day streak!")

        return streak
    
    def get_level_title(self, level: int) -> str:
        """Get title for level (delegates to the canonical title list)."""
        return title_for_level(level)


# Helper functions for endpoints
async def add_xp_for_collection(user_id: str, content_type: str):
    """Add XP when user adds item to collection"""
    service = GamificationService()
    
    base_xp = settings.XP_BASE_MULTIPLIER
    await service.add_xp(user_id, base_xp, f"Added {content_type} to collection")
    
    # Update streak
    await service.update_streak(user_id)


async def complete_quiz(user_id: str, quiz_id: str, score: int, correct: int, total: int) -> Dict[str, Any]:
    """Handle quiz completion and award XP"""
    service = GamificationService()
    
    # Calculate XP based on score
    accuracy = correct / total if total > 0 else 0
    base_xp = settings.XP_QUIZ_CORRECT_BONUS
    bonus_xp = int(base_xp * accuracy)
    
    result = await service.add_xp(user_id, bonus_xp, f"Completed quiz: {quiz_id}")
    
    # Check for perfect score badge
    if accuracy == 1.0:
        await service.check_and_award_badge(user_id, "quiz_master")
    
    return {
        **result,
        "quiz_id": quiz_id,
        "score": score,
        "correct_answers": correct,
        "total_questions": total,
        "accuracy": accuracy
    }
