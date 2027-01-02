"""Real Firestore profile patch tests using a synthetic demo UID only."""
import os

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import users
from app.core.config import settings
from app.core.firebase import FirestoreService

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_FIREBASE_EMULATOR_INTEGRATION") != "1",
    reason="loopback demo Firestore required",
)
UID = "synthetic-profile-preferences-owner"


@pytest.fixture
def qa(monkeypatch):
    assert settings.FIREBASE_PROJECT_ID.startswith("demo-")
    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    service = FirestoreService()
    ref = service.db.collection("users").document(UID)
    monkeypatch.setattr(users, "get_db_service", lambda: service)
    app = FastAPI()
    app.include_router(users.router)
    app.dependency_overrides[users.get_current_user] = lambda: {"id": UID}
    try:
        with TestClient(app) as http:
            yield ref, http
    finally:
        ref.delete()


def test_timezone_patch_preserves_existing_legacy_preferences_and_xp(qa):
    ref, http = qa
    ref.set({"id": UID, "totalXp": 42, "preferences": {"timezone": "UTC", "legacyTheme": "dark"}})
    response = http.patch("/me", json={"timezone": "America/Port-au-Prince"})
    assert response.status_code == 200
    saved = ref.get().to_dict()
    assert saved["preferences"] == {"timezone": "America/Port-au-Prince", "legacyTheme": "dark"}
    assert saved["totalXp"] == 42


def test_malformed_legacy_preferences_are_not_overwritten(qa):
    ref, http = qa
    ref.set({"id": UID, "totalXp": 42, "preferences": "legacy-unparsed"})
    response = http.patch("/me", json={"timezone": "UTC"}, params={"display_name": "New name"})
    assert response.status_code == 409
    saved = ref.get().to_dict()
    assert saved["preferences"] == "legacy-unparsed"
    assert "displayName" not in saved and saved["totalXp"] == 42


def test_name_only_update_preserves_malformed_legacy_preferences(qa):
    ref, http = qa
    ref.set({"id": UID, "totalXp": 42, "preferences": "legacy-unparsed"})
    response = http.patch("/me", params={"display_name": "New name"})
    assert response.status_code == 200
    saved = ref.get().to_dict()
    assert saved["displayName"] == "New name"
    assert saved["preferences"] == "legacy-unparsed" and saved["totalXp"] == 42


def test_first_timezone_preference_creates_only_requested_value(qa):
    ref, http = qa
    ref.set({"id": UID, "totalXp": 42})
    response = http.patch("/me", json={"timezone": "UTC"})
    assert response.status_code == 200
    saved = ref.get().to_dict()
    assert saved["preferences"] == {"timezone": "UTC"}
    assert saved["totalXp"] == 42
