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
    assert result["request"]["headers"] == {"Content-Type": "application/json"}
    assert result["request"]["env"] == {"REQUEST_METHOD": "POST"}
    assert "data" not in result["request"]
    assert "body" not in result["request"]
    assert "cookies" not in result["request"]
    assert result["user"] == {"id": "user-123"}
    assert result["contexts"]["client"] == {"name": "test-client"}
    assert "ip_address" not in result
