"""Provider API keys travel in query strings: they must not reach errors or logs."""

import os
from unittest.mock import patch

import httpx
import pytest

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_chars_long!!")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_12345")
os.environ.setdefault("DATABASE_URL", "postgresql+asyncpg://user:pass@localhost/db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "test-project")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\ntest\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase@example.com")
os.environ.setdefault("TMDB_API_KEY", "test_tmdb_key")
os.environ.setdefault("YOUTUBE_API_KEY", "test_youtube_key")

from app.services.tmdb_service import TmdbService  # noqa: E402
from app.services.youtube_service import YouTubeService, YouTubeUnavailable  # noqa: E402


def _client_returning(status_code: int):
    real_client = httpx.AsyncClient
    transport = httpx.MockTransport(lambda request: httpx.Response(status_code, json={}))
    return lambda *args, **kwargs: real_client(transport=transport)


@pytest.mark.asyncio
async def test_tmdb_http_error_message_hides_api_key():
    service = TmdbService()
    service.read_token = None
    service.api_key = "SECRET-TMDB-KEY"

    with patch("app.services.tmdb_service.httpx.AsyncClient", _client_returning(401)):
        with pytest.raises(httpx.HTTPStatusError) as error:
            await service.get_popular("movie")

    assert error.value.response.status_code == 401
    assert "SECRET-TMDB-KEY" not in str(error.value)


@pytest.mark.asyncio
async def test_youtube_video_details_error_log_hides_api_key():
    service = YouTubeService()
    service._api_key = "SECRET-YOUTUBE-KEY"

    # Le logger est substitué : d'autres tests désactivent les loggers existants.
    with patch("app.services.youtube_service.logger") as logger, patch(
        "app.services.youtube_service.httpx.AsyncClient", _client_returning(403)
    ):
        with pytest.raises(YouTubeUnavailable):
            await service._get_video_details(["abc"])

    logged = " ".join(str(call.args[0]) for call in logger.error.call_args_list)
    assert "403" in logged
    assert "SECRET-YOUTUBE-KEY" not in logged
