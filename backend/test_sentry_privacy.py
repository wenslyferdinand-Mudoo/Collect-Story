"""Regression tests for Sentry event privacy filtering."""

import os

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

from main import SENTRY_OPTIONS


def test_sentry_default_pii_is_disabled():
    # sentry-sdk 3.x no longer sends PII by default; the legacy
    # `send_default_pii` option was removed upstream. The privacy
    # contract is: the flag must not be enabled explicitly.
    assert SENTRY_OPTIONS.get("send_default_pii") is not True


def test_sentry_before_send_removes_credentials_bodies_and_ip_addresses():
    before_send = SENTRY_OPTIONS["before_send"]
    event = {
        "request": {
            "headers": {
                "Authorization": "Bearer secret-token",
                "Cookie": "session=secret",
                "X-API-Key": "secret-api-key",
                "X-Auth-Token": "secret-auth-token",
                "X-Forwarded-For": "203.0.113.10",
                "Content-Type": "application/json",
            },
            "env": {
                "HTTP_AUTHORIZATION": "Bearer env-secret",
                "REMOTE_ADDR": "203.0.113.10",
                "HTTP_X_REAL_IP": "203.0.113.10",
                "REQUEST_METHOD": "POST",
            },
            "data": {"password": "request-body-secret"},
            "body": "raw-request-body-secret",
            "cookies": {"session": "cookie-secret"},
        },
        "user": {"id": "user-123", "ip_address": "203.0.113.10"},
        "contexts": {"client": {"ip_address": "203.0.113.10", "name": "test-client"}},
        "ip_address": "203.0.113.10",
    }

    result = before_send(event, {})

    assert result is event
    assert "request" not in result
    assert "user" not in result
    assert "contexts" not in result
    assert "ip_address" not in result
    assert result["message"] == "Backend error"


def test_sentry_filter_does_not_export_untrusted_url_exception_or_stack_values():
    marker = "SYNTHETIC_PRIVATE_MARKER"
    event = {
        "event_id": "a" * 32,
        "timestamp": "2027-01-02T06:00:00Z",
        "level": "error",
        "request": {"url": "https://synthetic.invalid/" + marker, "query_string": marker},
        "user": {"id": marker},
        "breadcrumbs": {"values": [{"message": marker, "data": {"url": marker}}]},
        "extra": {"token": marker},
        "tags": {"query": marker},
        "message": marker,
        "exception": {"values": [{"type": "RuntimeError", "value": marker, "stacktrace": {"frames": [
            {"module": "app.api.v1.endpoints.content", "function": "get_movie_details",
             "lineno": 42, "filename": "content.py", "vars": {"key": marker},
             "abs_path": "/private/" + marker, "context_line": marker},
        ]}}]},
    }
    result = SENTRY_OPTIONS["before_send"](event, {})
    assert marker not in repr(result)
    assert result["event_id"] == "a" * 32
    assert result["exception"]["values"][0]["type"] == "RuntimeError"
    assert result["exception"]["values"][0]["stacktrace"]["frames"][0]["lineno"] == 42


def test_sentry_requires_explicit_opt_in_and_dsn(monkeypatch):
    from types import SimpleNamespace
    import main
    calls = []
    monkeypatch.setattr(main.sentry_sdk, "init", lambda **kwargs: calls.append(kwargs))
    assert main._configure_sentry(SimpleNamespace(SENTRY_ENABLED=False, SENTRY_DSN="synthetic")) is False
    assert main._configure_sentry(SimpleNamespace(SENTRY_ENABLED=True, SENTRY_DSN=None)) is False
    assert calls == []
    assert main._configure_sentry(SimpleNamespace(SENTRY_ENABLED=True, SENTRY_DSN="synthetic")) is True
    assert len(calls) == 1
    assert calls[0]["default_integrations"] is False
    assert calls[0]["traces_sample_rate"] is None


def test_installed_sdk_accepts_minimal_configuration_without_transport(monkeypatch):
    import sentry_sdk
    monkeypatch.delenv("SENTRY_DSN", raising=False)
    client = sentry_sdk.Client(dsn="", **SENTRY_OPTIONS)
    try:
        assert client.transport is None
        assert client.options["max_breadcrumbs"] == 0
        assert client.options["traces_sample_rate"] is None
        assert client.options["data_collection"]["stack_frame_variables"] is False
        assert SENTRY_OPTIONS["before_send_log"]({}, {}) is None
        assert SENTRY_OPTIONS["before_send_metric"]({}, {}) is None
    finally:
        client.close()
