"""Transaction integrity for malformed synthetic progression in demo Firestore."""
from datetime import datetime, timedelta, timezone
import os

import pytest
from fastapi import HTTPException
from app.core.config import settings
from app.core.firebase import FirestoreService
from app.services import authoritative_gamification as service

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
    reason="loopback demo Firestore required",
)
UID = "synthetic-legacy-progression-owner"


@pytest.fixture
def qa(monkeypatch):
    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    db = FirestoreService().db
    ref = db.collection("users").document(UID)
    monkeypatch.setattr(service, "get_firestore_client", lambda: db)
    try:
        yield ref
    finally:
        for document in ref.collection("xpHistory").stream():
            document.reference.delete()
        ref.delete()


@pytest.mark.parametrize("data", [
    {"totalXp": "100"},
    {"totalXp": 100.9},
    {"totalXp": True},
    {"totalXp": -1},
    {"totalXp": 8, "currentLevel": False},
    {"totalXp": 8, "totalMovies": "4"},
    {"totalXp": 8, "totalMovies": 2**63-1},
    {"totalXp": 8, "dailyXpAwarded": "40", "dailyXpDate": datetime.now(timezone.utc).date().isoformat()},
    {"totalXp": 8, "dailyCollectionItemCount": "4"},
])
def test_bad_legacy_award_preserves_document_and_ledger(qa, data):
    qa.set(data)
    with pytest.raises(HTTPException) as error:
        service.award_verified_event(UID, "collection_item", "synthetic-item", 10, "movie")
    assert error.value.status_code == 409
    assert qa.get().to_dict() == data
    assert list(qa.collection("xpHistory").stream()) == []


@pytest.mark.parametrize("data", [
    {"totalXp": 8, "preferences": "legacy"},
    {"totalXp": 8, "preferences": {"timezone": "Not/AZone", "other": "old"}},
    {"totalXp": 8, "currentStreak": "5"},
    {"totalXp": 8, "longestStreak": 6.9},
    {"totalXp": 8, "lastActivityDate": "unparsed-legacy-date", "currentStreak": 5},
    {"totalXp": 8, "lastActivityDate": datetime.now(timezone.utc) + timedelta(days=2), "currentStreak": 5},
])
def test_activity_preserves_malformed_data(qa, data):
    qa.set(data)
    before = qa.get().to_dict()
    with pytest.raises(HTTPException) as error:
        service.record_activity(UID)
    assert error.value.status_code == 409
    assert qa.get().to_dict() == before


@pytest.mark.parametrize("data", [
    {"totalXp": "10", "totalMovies": 1},
    {"totalXp": 10, "totalMovies": 1, "badges": {"old": True}},
    {"totalXp": 10, "totalMovies": 1, "badges": ["old"]},
])
def test_badge_transaction_does_not_overwrite_malformed_data(qa, data):
    qa.set(data)
    with pytest.raises(HTTPException) as error:
        service.check_and_unlock_badges(UID)
    assert error.value.status_code == 409
    assert qa.get().to_dict() == data
    assert list(qa.collection("xpHistory").stream()) == []


@pytest.mark.parametrize("data", [
    {"totalXp": 2**63-1},
    {"totalXp": 20, "dailyXpDate": "unknown-date"},
    {"totalXp": 20, "dailyXpDate": "9999-12-31", "dailyXpAwarded": 10},
    {"totalXp": 20, "dailyXpAwarded": 450},
])
def test_award_overflow_or_ambiguous_daily_quota_has_no_side_effect(qa, data):
    qa.set(data)
    with pytest.raises(HTTPException) as error:
        service.award_verified_event(UID, "verified", "synthetic", 10)
    assert error.value.status_code == 409
    assert qa.get().to_dict() == data
    assert list(qa.collection("xpHistory").stream()) == []


def test_legacy_valid_timezone_aware_date_is_read_without_rewriting(qa):
    now = datetime.now(timezone.utc)
    data = {"totalXp": 100, "currentStreak": 3, "longestStreak": 5,
            "lastActivityDate": now.isoformat(), "preferences": {"timezone": "UTC", "legacy": "preserve"}}
    qa.set(data)
    result = service.record_activity(UID)
    assert result["countedToday"] is True
    assert result["currentStreak"] == 3
    assert qa.get().to_dict() == data


def test_valid_award_preserves_unrelated_legacy_metadata(qa):
    qa.set({"totalXp": 10, "preferences": {"legacyTheme": "dark"}})
    first = service.award_verified_event(UID, "verified", "synthetic", 10)
    second = service.award_verified_event(UID, "verified", "synthetic", 10)
    assert first["awardedXp"] == second["awardedXp"] == 10
    assert qa.get().to_dict()["totalXp"] == 20
    assert qa.get().to_dict()["preferences"] == {"legacyTheme": "dark"}
    assert len(list(qa.collection("xpHistory").stream())) == 1
