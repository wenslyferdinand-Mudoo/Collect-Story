"""Static badge catalogue. All unlock decisions are made by authoritative_gamification."""
from typing import Any, Dict, List


class GamificationService:
    BADGES: List[Dict[str, Any]] = [
        {"id": "first_collection", "name": "First Steps", "description": "Add your first item to collection", "icon": "🏁", "rarity": "common"},
        {"id": "movie_buff", "name": "Movie Buff", "description": "Add 50 movies to your collection", "icon": "🎬", "rarity": "rare"},
        {"id": "series_binger", "name": "Series Binger", "description": "Add 20 TV series to your collection", "icon": "📺", "rarity": "rare"},
        {"id": "anime_fan", "name": "Anime Fan", "description": "Add 30 anime to your collection", "icon": "🍜", "rarity": "rare"},
        {"id": "manga_collector", "name": "Manga Collector", "description": "Add 25 manga to your collection", "icon": "📚", "rarity": "epic"},
        {"id": "quiz_master", "name": "Quiz Master", "description": "Complete 10 perfect quizzes", "icon": "🏆", "rarity": "legendary"},
        {"id": "streak_keeper", "name": "Streak Keeper", "description": "Maintain a 7-day streak", "icon": "🔥", "rarity": "rare"},
    ]

    def get_all_badges(self) -> List[Dict[str, Any]]:
        return self.BADGES
