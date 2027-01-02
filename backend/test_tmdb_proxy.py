"""
Tests for TMDb internal proxy endpoint security validations.
Verifies path traversal and SSRF protections.
"""

import os
import pytest
from unittest.mock import AsyncMock, patch

# Ensure required env vars are present for configuration
os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_chars_long!!")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_12345")
os.environ.setdefault("DATABASE_URL", "postgresql+asyncpg://user:pass@localhost/db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "test-project")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\nMIIEvgIBADANBgkqhkiG9w0BAQEFAASCBKgwggSkAgEAAoIBAQC...\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase@example.com")
os.environ.setdefault("TMDB_API_KEY", "test_tmdb_key")
os.environ.setdefault("YOUTUBE_API_KEY", "test_youtube_key")

from app.services.tmdb_service import TmdbService


@pytest.mark.asyncio
async def test_proxy_request_rejects_path_traversal():
    """Verify proxy_request raises ValueError on path traversal attempts."""
    service = TmdbService()
    traversal_payloads = [
        "../leak",
        "movie/../../secret",
        "..",
        "/../",
        "https://evil.com/api",
        "http://169.254.169.254/latest/meta-data/",
        "movie/550?query=1",  # query character in path
        "movie#fragment",
    ]

    for payload in traversal_payloads:
        with pytest.raises(ValueError):
            await service.proxy_request(payload)


@pytest.mark.asyncio
async def test_proxy_request_allows_valid_endpoints():
    """Verify proxy_request accepts valid endpoint paths."""
    service = TmdbService()
    valid_endpoints = [
        "movie/550",
        "/movie/550",
        "trending/all/day",
        "search/movie",
        "tv/123/season/1",
    ]

    with patch.object(service, "_make_request", new_callable=AsyncMock) as mock_make:
        mock_make.return_value = {"success": True}
        for endpoint in valid_endpoints:
            res = await service.proxy_request(endpoint)
            assert res == {"success": True}
            mock_make.assert_called()


@pytest.mark.asyncio
async def test_proxy_rejects_non_catalog_operations_and_credential_params():
    service = TmdbService()
    with patch.object(service, "_make_request", new_callable=AsyncMock) as make:
        for endpoint, params in [
            ("authentication/token/new", None),
            ("account/42", None),
            ("movie/42", "api_key=SYNTHETIC_PRIVATE"),
            ("movie/42", "session_id=SYNTHETIC_PRIVATE"),
            ("movie/42", "append_to_response=account_states"),
            ("search/movie", "query=synthetic&page=501"),
            ("search/movie", "query=synthetic&query=duplicate"),
            ("search/movie", "query=synthetic&include_adult=true"),
        ]:
            with pytest.raises(ValueError):
                await service.proxy_request(endpoint, params)
        make.assert_not_awaited()


@pytest.mark.asyncio
async def test_proxy_public_catalog_params_remain_available():
    service = TmdbService()
    with patch.object(service, "_make_request", new_callable=AsyncMock) as make:
        await service.proxy_request("search/movie", "query=Synthetic+movie&page=2&language=fr-FR")
        endpoint, params = make.call_args.args
        assert endpoint == "search/movie"
        assert params["query"] == "Synthetic movie" and params["page"] == "2"
        assert params["include_adult"] == "false"
