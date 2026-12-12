from datetime import datetime, timezone

import pytest

from scripts.migrate_legacy_collections import canonical_item, matches_canonical


def test_legacy_collection_is_normalized_to_canonical_flutter_schema():
    added = datetime(2026, 12, 12, tzinfo=timezone.utc)
    item_id, item = canonical_item(
        "alice",
        "legacy-random-id",
        {
            "contentId": "42",
            "contentType": "movie",
            "title": "Example",
            "posterUrl": "/poster.jpg",
            "memoryTags": ["childhood", "travel"],
            "notes": "A review",
            "rating": "adoré",
            "addedAt": added,
            "xpEarned": 999999,
            "quizScore": 100,
            "quizCompleted": True,
        },
    )
    assert item_id == "movie_42"
    assert item["userId"] == "alice"
    assert item["posterPath"] == "/poster.jpg"
    assert item["memoryTag"] == "childhood"
    assert item["review"] == "A review"
    assert item["rating"] == "adoré"
    assert item["addedAt"] == added
    assert "xpEarned" not in item
    assert "quizScore" not in item
    assert "quizCompleted" not in item


@pytest.mark.parametrize(
    "owner,data",
    [
        ("", {"contentId": "42", "contentType": "movie"}),
        ("alice", {"contentType": "movie"}),
        ("alice", {"contentId": "42"}),
    ],
)
def test_legacy_collection_without_identity_is_rejected(owner, data):
    with pytest.raises(ValueError):
        canonical_item(owner, "legacy", data)


def test_existing_destination_must_match_entire_payload_before_legacy_delete():
    expected = {
        "userId": "alice",
        "contentId": "42",
        "contentType": "movie",
        "title": "Canonical title",
        "isFavorite": False,
    }
    assert matches_canonical(dict(expected), expected)
    changed = {**expected, "isFavorite": True}
    assert not matches_canonical(changed, expected)
