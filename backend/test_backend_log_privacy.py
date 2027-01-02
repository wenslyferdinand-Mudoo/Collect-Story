"""Synthetic privacy regressions for backend access and upstream diagnostics."""
import os
import logging
import asyncio
import pytest

os.environ.setdefault("JWT_SECRET", "synthetic_test_secret_long_enough_12345")
os.environ.setdefault("INTERNAL_API_KEY", "synthetic_local_test_key")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "synthetic-unused")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "synthetic@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "synthetic")
os.environ.setdefault("YOUTUBE_API_KEY", "synthetic")

import httpx
from fastapi import FastAPI
from fastapi.testclient import TestClient
from structlog.testing import capture_logs
from app.core.middleware import RequestIdMiddleware, RequestLoggingMiddleware
from app.services.youtube_service import YouTubeService, YouTubeUnavailable


def test_request_logging_uses_route_template_not_private_request_data():
    app = FastAPI()
    app.add_middleware(RequestLoggingMiddleware)
    app.add_middleware(RequestIdMiddleware)

    @app.get("/item/{item_id}")
    async def item(item_id: str):
        return {"ok": True}

    with capture_logs() as records:
        with TestClient(app) as client:
            response = client.get(
                "/item/SYNTHETIC_PRIVATE_PATH?q=SYNTHETIC_PRIVATE_QUERY",
                headers={"User-Agent": "SYNTHETIC_PRIVATE_UA",
                         "X-Request-Id": "SYNTHETIC_PRIVATE_REQUEST_ID"},
            )
    assert response.status_code == 200
    assert response.headers["X-Request-Id"] != "SYNTHETIC_PRIVATE_REQUEST_ID"
    record = next(r for r in records if r["event"] == "Request completed")
    assert "SYNTHETIC_PRIVATE" not in repr(record)
    assert record["path"] == "/item/{item_id}"
    assert "client_ip" not in record and "user_agent" not in record


def test_upstream_failure_does_not_log_private_body_or_url(monkeypatch, caplog):
    marker = "SYNTHETIC_PRIVATE_UPSTREAM"
    original = httpx.AsyncClient

    def failed(request):
        return httpx.Response(403, json={"error": marker}, request=request)

    def client(*args, **kwargs):
        return original(transport=httpx.MockTransport(failed), **kwargs)

    monkeypatch.setattr(httpx, "AsyncClient", client)
    service = YouTubeService()
    service._api_key = marker
    with caplog.at_level(logging.ERROR):
        with pytest.raises(YouTubeUnavailable):
            asyncio.run(service._search(marker, 1))
        with pytest.raises(YouTubeUnavailable):
            asyncio.run(service._get_video_details([marker]))
    assert marker not in caplog.text
    assert "403" in caplog.text


def test_backend_unhandled_error_is_generic_even_in_development():
    from main import general_exception_handler
    app = FastAPI()
    app.add_middleware(RequestLoggingMiddleware)
    app.add_exception_handler(Exception, general_exception_handler)

    @app.get("/failure/{item}")
    async def failure(item: str):
        raise RuntimeError("SYNTHETIC_PRIVATE_EXCEPTION")

    with capture_logs() as records:
        with TestClient(app, raise_server_exceptions=False) as client:
            response = client.get("/failure/SYNTHETIC_PRIVATE_ITEM")
    assert response.status_code == 500
    assert response.json()["error"] == "Internal server error"
    assert "SYNTHETIC_PRIVATE" not in repr(records)


def test_http_client_url_logging_is_suppressed_and_asgi_exception_safe(caplog):
    from main import SENTRY_OPTIONS  # initialize the real log configuration
    from app.core.logging_config import _ServerExceptionFilter
    assert SENTRY_OPTIONS
    marker = "SYNTHETIC_PRIVATE_KEY"

    def handler(request):
        return httpx.Response(200, json={"ok": True}, request=request)

    async def fetch():
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            await client.get("https://synthetic.example.invalid/?key=" + marker)

    with caplog.at_level(logging.INFO):
        asyncio.run(fetch())
    assert marker not in caplog.text
    assert logging.getLogger("httpx").getEffectiveLevel() > logging.CRITICAL
    assert logging.getLogger("uvicorn.access").disabled
    try:
        raise RuntimeError(marker)
    except RuntimeError:
        import sys
        record = logging.LogRecord("uvicorn.error", logging.ERROR, __file__, 1,
                                   "raw %s", (marker,), sys.exc_info())
        assert _ServerExceptionFilter().filter(record)
        assert marker not in record.getMessage()
        assert record.exc_info is None
