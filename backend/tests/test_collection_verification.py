import pytest
from fastapi import HTTPException

from app.api.v1.endpoints import collections


@pytest.mark.asyncio
async def test_collection_metadata_comes_from_trusted_provider(monkeypatch):
    async def fake_movie_details(content_id):
        assert content_id == 42
        return {"title": "Canonical Provider Title", "poster_path": None}

    monkeypatch.setattr(
        collections.tmdb_service,
        "get_movie_details",
        fake_movie_details,
    )

    result = await collections._verify_content(42, "movie")

    assert result == {
        "title": "Canonical Provider Title",
        "posterUrl": None,
    }


@pytest.mark.asyncio
async def test_unverified_content_is_rejected(monkeypatch):
    async def missing_movie(content_id):
        raise ValueError("not found")

    monkeypatch.setattr(
        collections.tmdb_service,
        "get_movie_details",
        missing_movie,
    )

    with pytest.raises(HTTPException) as error:
        await collections._verify_content(999999999, "movie")

    assert error.value.status_code == 404


def test_series_alias_is_accepted_by_request_schema():
    item = collections.CollectionItemCreate(
        content_id="123",
        content_type="series",
        title="Untrusted client title",
    )

    assert item.content_id == 123
    assert item.content_type == "series"
