"""Legacy profile reads must never invent or coerce earned progression."""
import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from test_lot_b_authoritative import FakeClient
from app.api.v1.endpoints import gamification as endpoint
from app.services import authoritative_gamification as service


def client_for(monkeypatch, data):
    db = FakeClient()
    ref = db.collection("users").document("synthetic")
    if data is not None:
        ref.set(data)
    monkeypatch.setattr(endpoint, "get_firestore_client", lambda: db)
    app = FastAPI()
    app.include_router(endpoint.router)
    app.dependency_overrides[endpoint.get_current_firebase_user] = lambda: {"id": "synthetic"}
    return TestClient(app), ref


def test_level_computation_is_bounded_and_integer_exact(monkeypatch):
    original = service.xp_for_level
    calls = 0

    def bounded(level):
        nonlocal calls
        calls += 1
        assert calls <= 2, "level lookup must not iterate over earned levels"
        return original(level)

    monkeypatch.setattr(service, "xp_for_level", bounded)
    maximum = 2**63 - 1
    assert service.level_for_xp(maximum) == maximum // 150
    assert original(maximum // 150) == (maximum // 150) * 150
    assert service.level_for_xp(0) == 1
    assert service.level_for_xp(299) == 1
    assert service.level_for_xp(300) == 2


def test_missing_profile_does_not_claim_authoritative_zero(monkeypatch):
    http, ref = client_for(monkeypatch, None)
    for path in ("/stats", "/streak", "/badges/my"):
        assert http.get(path).status_code == 404
    assert ref.data == {}


@pytest.mark.parametrize("data", [
    {"nickname": "Synthetic"},
    {"totalXp": "100"},
    {"totalXp": 100.5},
    {"totalXp": True},
    {"totalXp": -10},
    {"totalXp": 20, "currentLevel": 0},
    {"totalXp": 20, "currentLevel": True},
    {"totalXp": 20, "currentStreak": "4"},
    {"totalXp": 20, "longestStreak": 2.5},
    {"totalXp": 20, "badges": {"legacy": True}},
])
def test_malformed_legacy_stats_are_not_confirmed(monkeypatch, data):
    http, ref = client_for(monkeypatch, data)
    response = http.get("/stats")
    assert response.status_code == 409
    assert ref.data == data


def test_valid_minimal_profile_has_explicit_zero_xp(monkeypatch):
    http, ref = client_for(monkeypatch, {"totalXp": 0})
    result = http.get("/stats")
    assert result.status_code == 200
    assert result.json()["total_xp"] == 0
    assert result.json()["current_level"] == 1
    assert result.json()["current_streak"] == 0
    assert ref.data == {"totalXp": 0}


@pytest.mark.parametrize(("path", "data"), [
    ("/stats", {"totalXp": 2**63}),
    ("/stats", {"totalXp": None}),
    ("/streak", {"currentStreak": "4"}),
    ("/badges/my", {"badges": None}),
])
def test_legacy_and_out_of_range_values_remain_unmodified(monkeypatch, path, data):
    http, ref = client_for(monkeypatch, data)
    assert http.get(path).status_code == 409
    assert ref.data == data
