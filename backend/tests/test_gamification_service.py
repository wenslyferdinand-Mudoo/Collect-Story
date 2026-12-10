import pytest

from app.core.config import settings
from app.services import gamification_service as module


@pytest.mark.parametrize(
    ("total_xp", "expected_level"),
    [
        (0, 1),
        (299, 1),
        (300, 2),
        (449, 2),
        (450, 3),
        (750, 5),
    ],
)
def test_level_for_xp_matches_client_curve(total_xp, expected_level):
    assert module._level_for_xp(total_xp) == expected_level


def test_level_title_uses_highest_unlocked_threshold():
    assert module._title_for_level(1) == "Beginner Watcher"
    assert module._title_for_level(9) == "Cinema Explorer"
    assert module._title_for_level(50) == "Immortel du Cinéma"


@pytest.mark.asyncio
async def test_collection_rewards_are_calculated_from_server_settings(monkeypatch):
    calls = {}

    class FakeGamificationService:
        def __init__(self):
            pass

        async def add_xp(self, user_id, amount, reason):
            calls["xp"] = (user_id, amount, reason)
            return {"xp_added": amount}

        def increment_content_count(self, user_id, content_type):
            calls["counter"] = (user_id, content_type)
            return {"totalMovies": 1}

        async def check_and_award_badge(self, user_id, badge_id):
            calls.setdefault("badges", []).append((user_id, badge_id))
            return False

    monkeypatch.setattr(module, "GamificationService", FakeGamificationService)

    result = await module.add_xp_for_collection(
        "user-123",
        "movie",
        has_review=True,
        has_memory_tag=True,
    )

    expected_xp = (
        settings.XP_BASE_MULTIPLIER
        + settings.XP_REVIEW_BONUS
        + settings.XP_MEMORY_TAG_BONUS
    )
    assert result == {"xp_added": expected_xp}
    assert calls["xp"][0:2] == ("user-123", expected_xp)
    assert calls["counter"] == ("user-123", "movie")
    assert ("user-123", "first_collection") in calls["badges"]


@pytest.mark.asyncio
async def test_client_cannot_submit_arbitrary_xp():
    from fastapi import HTTPException
    from app.api.v1.endpoints.gamification import award_xp_is_disabled

    with pytest.raises(HTTPException) as error:
        await award_xp_is_disabled({"id": "user-123"})

    assert error.value.status_code == 410


@pytest.mark.asyncio
async def test_quiz_rewards_stay_disabled_without_server_scored_attempts():
    from fastapi import HTTPException
    from app.api.v1.endpoints.gamification import complete_quiz_is_disabled

    with pytest.raises(HTTPException) as error:
        await complete_quiz_is_disabled({"id": "user-123"})

    assert error.value.status_code == 501
