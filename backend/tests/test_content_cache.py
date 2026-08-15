"""Unit tests for the Redis-backed content cache helpers."""

import json
from unittest.mock import AsyncMock, MagicMock, patch

import pytest

from app.core.firebase import FirestoreService


@pytest.fixture
def mock_redis():
    client = MagicMock()
    client.get = AsyncMock(return_value=None)
    client.setex = AsyncMock()
    client.set = AsyncMock()
    client.pipeline = MagicMock(return_value=MagicMock())
    return client


@pytest.fixture
def service(mock_redis):
    svc = FirestoreService.__new__(FirestoreService)
    svc.db = MagicMock()
    return svc


@pytest.mark.asyncio
async def test_get_cached_content_returns_parsed_json(service, mock_redis):
    movie = {"id": "m_1", "title": "Test Movie"}
    mock_redis.get = AsyncMock(return_value=json.dumps(movie))

    with patch("app.core.firebase.get_redis_client", return_value=mock_redis):
        result = await service.get_cached_content("m_1", "movie")

    assert result == movie
    mock_redis.get.assert_awaited_once_with("content_cache:movie:m_1")


@pytest.mark.asyncio
async def test_get_cached_content_returns_none_when_missing(service, mock_redis):
    mock_redis.get = AsyncMock(return_value=None)

    with patch("app.core.firebase.get_redis_client", return_value=mock_redis):
        result = await service.get_cached_content("m_1", "movie")

    assert result is None


@pytest.mark.asyncio
async def test_cache_content_stores_json(service, mock_redis):
    movie = {"id": "m_1", "title": "Test Movie"}

    with patch("app.core.firebase.get_redis_client", return_value=mock_redis):
        await service.cache_content("m_1", "movie", movie, ttl=600)

    mock_redis.setex.assert_awaited_once()
    key, ttl, payload = mock_redis.setex.await_args[0]
    assert key == "content_cache:movie:m_1"
    assert ttl == 600
    assert json.loads(payload) == movie


@pytest.mark.asyncio
async def test_cache_content_gracefully_ignores_missing_redis(service):
    with patch("app.core.firebase.get_redis_client", return_value=None):
        await service.cache_content("m_1", "movie", {"id": "m_1"})


@pytest.mark.asyncio
async def test_get_cached_content_gracefully_ignores_redis_errors(service, mock_redis):
    mock_redis.get = AsyncMock(side_effect=ConnectionError("redis down"))

    with patch("app.core.firebase.get_redis_client", return_value=mock_redis):
        result = await service.get_cached_content("m_1", "movie")

    assert result is None
