"""Recommendations chosen by the user must survive add and edit."""

import asyncio

import pytest
from pydantic import ValidationError

from app.api.v1.endpoints import collections as endpoint

USER = {"id": "alice"}


class FakeDb:
    def __init__(self, existing=None):
        self.existing = existing
        self.written = None

    def get_collection_by_id(self, user_id, item_id):
        return self.existing

    def create_collection(self, user_id, data):
        self.written = data
        return {"id": "movie_1", **data}

    def update_collection(self, user_id, item_id, data):
        self.written = data
        return {"id": item_id, **data}


@pytest.fixture
def install_db(monkeypatch):
    async def verified(*_args):
        return {"id": "1"}

    monkeypatch.setattr(endpoint, "_verify_content_exists", verified)
    monkeypatch.setattr(endpoint, "award_verified_event", lambda *a, **k: {})
    monkeypatch.setattr(endpoint, "record_activity", lambda *a, **k: None)
    monkeypatch.setattr(endpoint, "check_and_unlock_badges", lambda *a, **k: [])

    def install(existing=None):
        db = FakeDb(existing)
        monkeypatch.setattr(endpoint, "get_db_service", lambda: db)
        return db

    return install


def test_add_persists_recommendations(install_db):
    db = install_db()
    payload = endpoint.CollectionItemCreate(
        contentId="1", contentType="movie", title="T", recommendations=["privé"]
    )
    asyncio.run(endpoint.add_to_collection(payload, current_user=USER))
    assert db.written["recommendations"] == ["privé"]


def test_update_persists_recommendations(install_db):
    db = install_db(existing={"id": "movie_1", "userId": "alice"})
    payload = endpoint.CollectionItemUpdate(recommendations=["pour amis"])
    asyncio.run(endpoint.update_collection_item("movie_1", payload, current_user=USER))
    assert db.written["recommendations"] == ["pour amis"]


@pytest.mark.parametrize("value", [["x" * 41], [""], ["a"] * 21])
def test_recommendations_are_bounded(value):
    with pytest.raises(ValidationError):
        endpoint.CollectionItemUpdate(recommendations=value)
