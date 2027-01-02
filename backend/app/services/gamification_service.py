"""Static badge catalogue. Unlock decisions are made by authoritative_gamification."""
from typing import Any, Dict, List


class GamificationService:
    BADGES: List[Dict[str, Any]] = [
        {
            "id": "first_watch", "name": "Premier Pas",
            "description": "Enregistre ton premier contenu vu", "icon": "🏁", "rarity": "common",
        },
        {
            "id": "cinema_explorer", "name": "Explorateur",
            "description": "Enregistre 5 films vus", "icon": "🎬", "rarity": "common",
        },
        {
            "id": "anime_starter", "name": "Otaku Débutant",
            "description": "Enregistre ton premier anime vu", "icon": "🍜", "rarity": "common",
        },
        {
            "id": "memory_builder", "name": "Architecte de Mémoires",
            "description": "Ajoute 10 tags mémoire", "icon": "🧠", "rarity": "uncommon",
        },
        {
            "id": "critic", "name": "Critique",
            "description": "Rédige 10 critiques", "icon": "✍️", "rarity": "uncommon",
        },
        {
            "id": "100_collection_club", "name": "Club des 100",
            "description": "Enregistre 100 contenus vus", "icon": "📚", "rarity": "rare",
        },
        {
            "id": "500_collection_club", "name": "Club des 500",
            "description": "Enregistre 500 contenus vus", "icon": "🏅", "rarity": "epic",
        },
        {
            "id": "legendary_collector", "name": "Collectionneur Légendaire",
            "description": "Enregistre 1000 contenus vus", "icon": "🏆", "rarity": "legendary",
        },
        {
            "id": "streak_7", "name": "Semaine Parfaite",
            "description": "Maintiens une série de 7 jours", "icon": "🔥", "rarity": "uncommon",
        },
        {
            "id": "consistency_master", "name": "Maître de la Consistance",
            "description": "Maintiens une série de 30 jours", "icon": "🔥", "rarity": "rare",
        },
        {
            "id": "streak_365", "name": "Année Parfaite",
            "description": "Maintiens une série de 365 jours", "icon": "🌟", "rarity": "legendary",
        },
        {
            "id": "level_20", "name": "Maître Collectionneur",
            "description": "Atteins le niveau 20", "icon": "🎖️", "rarity": "epic",
        },
        {
            "id": "level_50", "name": "Immortel du Cinéma",
            "description": "Atteins le niveau 50", "icon": "👑", "rarity": "legendary",
        },
        {
            "id": "quiz_wizard", "name": "Sorcier du Quiz",
            "description": "Complète 10 quiz parfaits", "icon": "🧠", "rarity": "rare",
        },
    ]

    def get_all_badges(self) -> List[Dict[str, Any]]:
        return self.BADGES
