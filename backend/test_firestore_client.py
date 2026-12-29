"""Unit tests for the backend Firestore client database selection."""

import os

os.environ.setdefault("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
os.environ.setdefault("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
os.environ.setdefault("DATABASE_URL", "sqlite:///unused-test.db")
os.environ.setdefault("FIREBASE_PROJECT_ID", "collect-story-test")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
os.environ.setdefault("TMDB_API_KEY", "test-tmdb-key")
os.environ.setdefault("YOUTUBE_API_KEY", "test-youtube-key")

from unittest.mock import MagicMock

import pytest
from google.cloud import firestore as google_firestore

from app.core.config import Settings
from app.core import firebase as firebase_module


@pytest.mark.parametrize(
    ("environment_database_id", "expected_database_id"),
    [
        (None, "default"),
        ("collect-story-override-test", "collect-story-override-test"),
    ],
)
def test_get_firestore_client_uses_configured_database(
    monkeypatch, environment_database_id, expected_database_id
):
    """The Admin-backed client must receive the default or environment override."""
    monkeypatch.setenv("JWT_SECRET", "test_jwt_secret_at_least_32_characters_long_12345")
    monkeypatch.setenv("INTERNAL_API_KEY", "test_internal_api_key_for_backend_only")
    monkeypatch.setenv("DATABASE_URL", "sqlite:///unused-test.db")
    monkeypatch.setenv("FIREBASE_PROJECT_ID", "collect-story-test")
    monkeypatch.setenv(
        "FIREBASE_PRIVATE_KEY",
        "-----BEGIN PRIVATE KEY-----\\ntest\\n-----END PRIVATE KEY-----",
    )
    monkeypatch.setenv("FIREBASE_CLIENT_EMAIL", "firebase-test@example.invalid")
    monkeypatch.setenv("TMDB_API_KEY", "test-tmdb-key")
    monkeypatch.setenv("YOUTUBE_API_KEY", "test-youtube-key")

    if environment_database_id is None:
        monkeypatch.delenv("FIRESTORE_DATABASE_ID", raising=False)
    else:
        monkeypatch.setenv("FIRESTORE_DATABASE_ID", environment_database_id)

    test_settings = Settings(_env_file=None)
    monkeypatch.setattr(firebase_module, "settings", test_settings)
    monkeypatch.setattr(firebase_module, "initialize_firebase", lambda: None)

    credential = MagicMock()
    app = MagicMock()
    app.credential.get_credential.return_value = credential
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app", lambda: app)

    client_mock = MagicMock()
    monkeypatch.setattr(google_firestore, "Client", client_mock)

    result = firebase_module.get_firestore_client()

    client_mock.assert_called_once_with(
        project=test_settings.FIREBASE_PROJECT_ID,
        credentials=credential,
        database=expected_database_id,
    )
    assert result is client_mock.return_value
