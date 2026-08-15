"""Unit tests for the backend auth/security layer."""

import uuid

import pytest

from app.core.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    is_refresh_jti_revoked,
    revoke_refresh_jti,
    verify_token_type,
)


@pytest.fixture
def token_payload():
    return {"sub": str(uuid.uuid4()), "email": "test@example.com"}


class TestCreateAccessToken:
    def test_contains_expected_claims(self, token_payload):
        token = create_access_token(token_payload)
        payload = decode_token(token)
        assert payload is not None
        assert payload["sub"] == token_payload["sub"]
        assert payload["email"] == token_payload["email"]
        assert payload["type"] == "access"
        assert "jti" in payload
        assert "exp" in payload


class TestCreateRefreshToken:
    def test_contains_expected_claims(self, token_payload):
        token = create_refresh_token(token_payload)
        payload = decode_token(token)
        assert payload is not None
        assert payload["type"] == "refresh"
        assert "jti" in payload

    def test_jti_is_unique(self, token_payload):
        t1 = create_refresh_token(token_payload)
        t2 = create_refresh_token(token_payload)
        p1 = decode_token(t1)
        p2 = decode_token(t2)
        assert p1["jti"] != p2["jti"]


class TestVerifyTokenType:
    def test_validates_matching_type(self, token_payload):
        access = create_access_token(token_payload)
        refresh = create_refresh_token(token_payload)
        assert verify_token_type(decode_token(access), "access")
        assert verify_token_type(decode_token(refresh), "refresh")

    def test_rejects_mismatched_type(self, token_payload):
        access = create_access_token(token_payload)
        assert not verify_token_type(decode_token(access), "refresh")


class TestRefreshTokenRevocation:
    async def test_revoked_jti_is_detected_in_fallback(self, token_payload):
        jti = "test-revoked-jti-1"
        await revoke_refresh_jti(jti)
        assert await is_refresh_jti_revoked(jti) is True

    async def test_non_revoked_jti_returns_false(self, token_payload):
        assert await is_refresh_jti_revoked("not-revoked") is False
