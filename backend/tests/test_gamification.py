"""Unit tests for backend gamification helpers and operations."""

from unittest.mock import MagicMock, patch

import pytest

from app.core.firebase import (
    FirestoreService,
    calculate_level,
    title_for_level,
    xp_for_next_level,
    xp_progress_in_level,
)


class TestXpFormula:
    def test_xp_for_next_level(self):
        assert xp_for_next_level(1) == 300
        assert xp_for_next_level(2) == 450
        assert xp_for_next_level(5) == 900

    def test_calculate_level(self):
        assert calculate_level(0) == 1
        assert calculate_level(299) == 1
        assert calculate_level(300) == 2
        assert calculate_level(749) == 4
        assert calculate_level(750) == 5

    def test_title_for_level(self):
        assert title_for_level(1) == "Beginner Watcher"
        assert title_for_level(5) == "Cinema Explorer"
        assert title_for_level(10) == "Movie Archivist"
        assert title_for_level(50) == "Immortel du Cinéma"

    def test_xp_progress_in_level(self):
        assert xp_progress_in_level(150, 1) == 0.0
        assert xp_progress_in_level(225, 1) == 0.5
        assert xp_progress_in_level(300, 2) == 0.0


@pytest.fixture
def service():
    svc = FirestoreService.__new__(FirestoreService)
    svc.db = MagicMock()
    return svc


class TestAddXp:
    def test_adds_xp_and_recomputes_level(self, service):
        user_ref = MagicMock()
        service.db.collection.return_value.document.return_value = user_ref

        snapshot = MagicMock()
        snapshot.to_dict.return_value = {"totalXp": 200, "currentLevel": 1}
        user_ref.get.return_value = snapshot

        with patch("app.core.firebase.firestore.transactional") as mock_txn:
            mock_txn.side_effect = lambda fn: fn
            new_xp, new_level = service.add_xp("u1", 150, "test")

        assert new_xp == 350
        assert new_level == 2


class TestGetUserStats:
    def test_returns_none_when_missing(self, service):
        doc = MagicMock()
        doc.exists = False
        service.db.collection.return_value.document.return_value.get.return_value = doc
        assert service.get_user_stats("u1") is None

    def test_returns_data_when_present(self, service):
        doc = MagicMock()
        doc.exists = True
        doc.to_dict.return_value = {"totalXp": 500, "currentLevel": 2}
        service.db.collection.return_value.document.return_value.get.return_value = doc
        assert service.get_user_stats("u1") == {"totalXp": 500, "currentLevel": 2}


class TestGetUserStreak:
    def test_returns_default_streak(self, service):
        doc = MagicMock()
        doc.exists = True
        doc.to_dict.return_value = {}
        service.db.collection.return_value.document.return_value.get.return_value = doc
        streak = service.get_user_streak("u1")
        assert streak["currentStreak"] == 0
        assert streak["longestStreak"] == 0
