"""Tests for the read-only legacy gamification migration planner."""
import os

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

from scripts.migrate_gamification import build_migration


def test_migration_uses_maximum_xp_candidate_without_double_counting():
    proposed, conflict, candidates = build_migration(
        {"totalXp": 250, "xp": 400, "currentLevel": 1},
        {"totalXp": 350, "badges": [{"id": "legacy"}]},
        {"currentStreak": 4, "longestStreak": 8},
    )
    assert conflict is True
    assert candidates["users.xp"] == 400
    assert candidates["users.currentLevel"] == 1
    assert proposed["totalXp"] == 400
    assert proposed["currentLevel"] == 2
    assert proposed["badges"] == [{"id": "legacy"}]
    assert proposed["currentStreak"] == 4
    assert proposed["longestStreak"] == 8


def test_migration_preserves_existing_canonical_values():
    proposed, conflict, _ = build_migration(
        {
            "totalXp": 600,
            "currentLevel": 3,
            "badges": [{"id": "canonical"}],
            "currentStreak": 9,
            "longestStreak": 12,
            "lastActivityDate": "2026-12-11T12:00:00+00:00",
        },
        {"totalXp": 100},
        {"currentStreak": 2, "longestStreak": 3, "lastActivity": "old"},
    )
    assert conflict is True
    assert proposed["totalXp"] == 600
    assert "badges" not in proposed  # Existing canonical badges are preserved, not overwritten.
    assert "currentStreak" not in proposed
    assert "longestStreak" not in proposed
    assert "lastActivityDate" not in proposed
