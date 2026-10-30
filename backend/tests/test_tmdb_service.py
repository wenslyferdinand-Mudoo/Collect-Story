"""
Tests for TMDb service proxy endpoint validation and security.
"""

import pytest
from app.services.tmdb_service import TmdbService


@pytest.mark.asyncio
async def test_proxy_request_invalid_endpoints():
    service = TmdbService()

    invalid_endpoints = [
        "../account",
        "movie/123/../../secret",
        "@attacker.com/steal",
        "//evil.com/proxy",
        "https://evil.com/api",
        "http://169.254.169.254/latest/meta-data/",
        "movie/popular?api_key=hacked",
        "movie/popular#fragment",
        "movie/123:80",
        "\\windows\\system32",
        "   ",
        "/",
    ]

    for invalid_ep in invalid_endpoints:
        with pytest.raises(ValueError, match="Invalid endpoint path for proxy request"):
            await service.proxy_request(invalid_ep)


@pytest.mark.asyncio
async def test_proxy_request_valid_endpoint_formatting(mocker):
    service = TmdbService()

    # Mock _make_request so no real HTTP call is made
    mock_make_req = mocker.patch.object(service, "_make_request", return_value={"status": "ok"})

    res = await service.proxy_request("/movie/popular/", "page=1")

    assert res == {"status": "ok"}
    mock_make_req.assert_called_once_with("movie/popular/", {"page": "1"})
