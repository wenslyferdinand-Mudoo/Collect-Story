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


def _binding_settings(monkeypatch, *, production=False, explicit_database=True):
    monkeypatch.setenv("ENV", "production" if production else "testing")
    monkeypatch.setenv("FIREBASE_PROJECT_ID", "synthetic-collect-story")
    monkeypatch.delenv("FIREBASE_AUTH_EMULATOR_HOST", raising=False)
    monkeypatch.delenv("FIRESTORE_EMULATOR_HOST", raising=False)
    monkeypatch.delenv("FIREBASE_CREDENTIALS_PATH", raising=False)
    if explicit_database:
        monkeypatch.setenv("FIRESTORE_DATABASE_ID", "default")
    else:
        monkeypatch.delenv("FIRESTORE_DATABASE_ID", raising=False)
    config = Settings(_env_file=None)
    monkeypatch.setattr(firebase_module, "settings", config)
    return config


def _bound_app(project, credential_project=None):
    app = MagicMock()
    app.project_id = project
    app.credential.project_id = credential_project or project
    return app


@pytest.mark.parametrize("emulator_var", ["FIREBASE_AUTH_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST"])
def test_production_rejects_emulator_environment(monkeypatch, emulator_var):
    config = _binding_settings(monkeypatch, production=True)
    monkeypatch.setenv(emulator_var, "127.0.0.1:9099")
    app = _bound_app(config.FIREBASE_PROJECT_ID)
    get_app = MagicMock(return_value=app)
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app", get_app)
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    assert firebase_module.is_firebase_initialized() is False
    get_app.assert_not_called()


def test_production_requires_explicit_database(monkeypatch):
    config = _binding_settings(monkeypatch, production=True, explicit_database=False)
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app",
                        lambda: _bound_app(config.FIREBASE_PROJECT_ID))
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    assert firebase_module.is_firebase_initialized() is False


@pytest.mark.parametrize(("app_project", "credential_project"), [
    ("unrelated-project", "synthetic-collect-story"),
    ("synthetic-collect-story", "unrelated-project"),
])
def test_existing_admin_binding_must_match_configured_project(monkeypatch, app_project, credential_project):
    _binding_settings(monkeypatch)
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app",
                        lambda: _bound_app(app_project, credential_project))
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    assert firebase_module.is_firebase_initialized() is False


def test_mismatched_certificate_does_not_initialize_admin(monkeypatch):
    _binding_settings(monkeypatch)
    get_app = MagicMock(side_effect=ValueError("not initialized"))
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app", get_app)
    cert = MagicMock()
    cert.project_id = "unrelated-project"
    monkeypatch.setattr(firebase_module.credentials, "Certificate", lambda _: cert)
    init = MagicMock()
    monkeypatch.setattr(firebase_module.firebase_admin, "initialize_app", init)
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    init.assert_not_called()


def test_configured_credential_file_missing_does_not_fallback(monkeypatch, tmp_path):
    config = _binding_settings(monkeypatch)
    config.FIREBASE_CREDENTIALS_PATH = str(tmp_path / "missing.json")
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app", MagicMock(side_effect=ValueError("not initialized")))
    cert = MagicMock()
    cert.project_id = config.FIREBASE_PROJECT_ID
    monkeypatch.setattr(firebase_module.credentials, "Certificate", MagicMock(return_value=cert))
    init = MagicMock()
    monkeypatch.setattr(firebase_module.firebase_admin, "initialize_app", init)
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    init.assert_not_called()


def test_valid_explicit_production_binding_is_accepted(monkeypatch):
    config = _binding_settings(monkeypatch, production=True)
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app",
                        lambda: _bound_app(config.FIREBASE_PROJECT_ID))
    firebase_module.initialize_firebase()
    assert firebase_module.is_firebase_initialized() is True


def test_production_demo_project_cannot_be_initialized(monkeypatch):
    config = _binding_settings(monkeypatch, production=True)
    config.FIREBASE_PROJECT_ID = "demo-synthetic-collect-story"
    monkeypatch.setattr(firebase_module.firebase_admin, "get_app",
                        lambda: _bound_app(config.FIREBASE_PROJECT_ID))
    with pytest.raises(RuntimeError):
        firebase_module.initialize_firebase()
    assert firebase_module.is_firebase_initialized() is False


@pytest.mark.asyncio
async def test_production_auth_emulator_does_not_reach_token_verifier(monkeypatch):
    _binding_settings(monkeypatch, production=True)
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
    verifier = MagicMock()
    monkeypatch.setattr(firebase_module.auth, "verify_id_token", verifier)
    from fastapi import HTTPException
    with pytest.raises(HTTPException) as error:
        await firebase_module.verify_firebase_token("synthetic-never-valid")
    assert error.value.status_code == 503
    verifier.assert_not_called()
