"""Stable wire types for shared authentication and account control APIs."""
import os

os.environ.setdefault("ENV", "testing")
os.environ.setdefault("JWT_SECRET", "qa-only-response-contract-secret-not-production")
os.environ.setdefault("INTERNAL_API_KEY", "qa-only-internal-contract-key")
os.environ.setdefault("FIREBASE_PROJECT_ID", "demo-collect-story")
os.environ.setdefault("FIREBASE_PRIVATE_KEY", "qa-only")
os.environ.setdefault("FIREBASE_CLIENT_EMAIL", "test@example.invalid")

os.environ.setdefault("DATABASE_URL", "postgresql://qa:qa@localhost:5432/qa")
os.environ.setdefault("TMDB_API_KEY", "qa-only-tmdb")
os.environ.setdefault("YOUTUBE_API_KEY", "qa-only-youtube")

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.api.v1.endpoints import auth, users
from app.core.security import get_current_user


def _app():
    app = FastAPI()
    app.include_router(auth.router, prefix="/auth")
    app.include_router(users.router, prefix="/users")
    return app


def test_explicit_success_response_models_for_account_control():
    spec = _app().openapi()
    expected = {
        ("/auth/me", "get"): ("AuthIdentityResponse", {"id", "email", "auth_provider"}),
        ("/auth/logout", "post"): ("MessageResponse", {"message"}),
        ("/users/me", "patch"): ("MessageResponse", {"message"}),
        ("/users/me", "delete"): ("AccountDeletionResponse", {"deleted"}),
    }
    for (path, method), (model, required) in expected.items():
        schema = spec["paths"][path][method]["responses"]["200"]["content"]["application/json"]["schema"]
        assert schema["$ref"] == f"#/components/schemas/{model}"
        definition = spec["components"]["schemas"][model]
        assert set(definition["required"]) == required
        assert set(definition["properties"]) == required


def test_identity_contract_preserves_nullable_fields_and_keeps_session_private():
    app = _app()
    app.dependency_overrides[get_current_user] = lambda: {
        "id": "qa-user", "email": None, "auth_provider": None,
        "session_id": "private-qa-session", "firebase_iat": 123,
    }
    with TestClient(app) as client:
        response = client.get("/auth/me")
    assert response.status_code == 200
    assert response.json() == {"id": "qa-user", "email": None, "auth_provider": None}


def test_profile_update_response_remains_unchanged(monkeypatch):
    app = _app()
    app.dependency_overrides[get_current_user] = lambda: {"id": "qa-user"}
    writes = []

    class DB:
        def update_user_doc(self, uid, data):
            writes.append((uid, data))

    monkeypatch.setattr(users, "get_db_service", DB)
    with TestClient(app) as client:
        response = client.patch("/users/me", params={"display_name": "  QA  User  "})
    assert response.status_code == 200
    assert response.json() == {"message": "Profile updated successfully"}
    assert writes == [("qa-user", {"displayName": "QA User"})]
