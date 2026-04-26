"""
Collect Story - Gamification Service
Business logic for XP, levels, badges, and streaks
"""

from typing import Dict, Any, List
from datetime import datetime, timedelta

from app.core.config import settings
from app.core.firebase import get_db_service, calculate_level, xp_for_next_level


class GamificationService:
    """Gamification engine for Collect Story"""
    
    # Predefined badges
    BADGES = [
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
        }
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
        
        # Update stats
        stats["totalXp"] = new_xp
        stats["currentLevel"] = new_level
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
            "awardedAt": "__server_timestamp__"
        }
        current_badges.append(badge_award)
        stats["badges"] = current_badges
        
        db.update_user_stats(user_id, stats)
        
        # Award XP for badge
        await self.add_xp(user_id, 100, f"Badge earned: {badge['name']}")
        
        return True
    
    async def update_streak(self, user_id: str) -> Dict[str, Any]:
        """Update user's activity streak"""
        db = get_db_service()
        
        streak = db.get_user_streak(user_id) or {
            "userId": user_id,
            "currentStreak": 0,
            "longestStreak": 0,
            "lastActivity": None
        }
        
        now = datetime.now()
        last_activity = streak.get("lastActivity")
        
        if last_activity:
            last_date = datetime.fromisoformat(last_activity)
            days_since = (now - last_date).days
            
            if days_since == 0:
                # Already active today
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
        
        streak["lastActivity"] = now.isoformat()
        db.update_streak(user_id, streak)
        
        # Award XP for streak
        streak_xp = min(streak["currentStreak"] * 5, 50)  # Cap at 50 XP
        await self.add_xp(user_id, streak_xp, f"{streak['currentStreak']} day streak!")
        
        return streak
    
    def get_level_title(self, level: int) -> str:
        """Get title for level"""
        titles = {
            1: "Novice Collector",
            5: "Junior Archivist",
            10: "Story Keeper",
            20: "Collection Master",
            30: "Legendary Curator",
            50: "Mythical Historian",
            75: "Supreme Archivist",
            100: "Grandmaster of Stories"
        }
        
        # Find highest applicable title
        applicable = [title for lvl, title in titles.items() if lvl <= level]
        return applicable[-1] if applicable else "Novice Collector"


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
