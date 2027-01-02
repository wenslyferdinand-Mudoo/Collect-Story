"""
Collect Story - AniList Token Storage Service
Encrypted at-rest storage of AniList OAuth tokens in Firestore.

Path: users/{firebase_uid}/integrations/anilist

Tokens are encrypted with Fernet (AES-128-CBC + HMAC-SHA256) before being
written to Firestore. The encryption key is read from
`ANILIST_TOKEN_ENCRYPTION_KEY` if provided, otherwise it is derived
deterministically from `JWT_SECRET` so existing deployments still work.

Firestore security rules MUST forbid client reads on this subcollection:
only the Admin SDK (this backend) is allowed to read/write.
"""

from __future__ import annotations

import base64
import hashlib
import logging
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, Optional

from cryptography.fernet import Fernet, InvalidToken
from firebase_admin import firestore

from app.core.config import settings
from app.core.firebase import get_firestore_client
from app.core.account_deletion import require_account_writable
from app.core.firestore_transactions import run_transaction


logger = logging.getLogger(__name__)


_INTEGRATION_DOC = "anilist"
_INTEGRATION_SUBCOLLECTION = "integrations"


def _derive_fernet_key() -> bytes:
    """Return the Fernet key used to encrypt AniList tokens.

    Priority:
      1. ANILIST_TOKEN_ENCRYPTION_KEY (must be a valid 32-byte urlsafe-b64 key).
      2. SHA-256(JWT_SECRET) → urlsafe-b64 (deterministic fallback).
    """
    explicit = settings.ANILIST_TOKEN_ENCRYPTION_KEY
    if explicit:
        try:
            # Validate length (Fernet requires 32 raw bytes -> 44-char b64).
            Fernet(explicit.encode())
            return explicit.encode()
        except Exception:  # pragma: no cover - defensive
            logger.warning(
                "ANILIST_TOKEN_ENCRYPTION_KEY is invalid, falling back to derived key",
            )

    digest = hashlib.sha256(settings.JWT_SECRET.encode("utf-8")).digest()
    return base64.urlsafe_b64encode(digest)


_fernet: Optional[Fernet] = None


def _get_fernet() -> Fernet:
    global _fernet
    if _fernet is None:
        _fernet = Fernet(_derive_fernet_key())
    return _fernet


def encrypt(value: str) -> str:
    """Encrypt a string value, return urlsafe-b64 ciphertext."""
    return _get_fernet().encrypt(value.encode("utf-8")).decode("utf-8")


def decrypt(value: str) -> str:
    """Decrypt a urlsafe-b64 ciphertext back to plaintext."""
    try:
        return _get_fernet().decrypt(value.encode("utf-8")).decode("utf-8")
    except InvalidToken as exc:
        raise ValueError("AniList token is corrupted or encrypted with a different key") from exc


def _doc_ref(firebase_uid: str):
    db = get_firestore_client()
    return (
        db.collection("users")
        .document(firebase_uid)
        .collection(_INTEGRATION_SUBCOLLECTION)
        .document(_INTEGRATION_DOC)
    )


def save_tokens(
    firebase_uid: str,
    *,
    access_token: str,
    refresh_token: Optional[str],
    expires_in: int,
    anilist_user_id: Optional[int] = None,
    anilist_username: Optional[str] = None,
    anilist_avatar: Optional[str] = None,
) -> Dict[str, Any]:
    """Persist AniList tokens (encrypted) for the given Firebase user."""
    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(seconds=max(60, int(expires_in or 0)))

    payload: Dict[str, Any] = {
        "accessToken": encrypt(access_token),
        "tokenType": "Bearer",
        "expiresAt": expires_at,
        "expiresIn": expires_in,
        "anilistUserId": anilist_user_id,
        "anilistUsername": anilist_username,
        "anilistAvatar": anilist_avatar,
        "updatedAt": firestore.SERVER_TIMESTAMP,
    }
    if refresh_token:
        payload["refreshToken"] = encrypt(refresh_token)

    client = get_firestore_client()
    ref = (
        client.collection("users").document(firebase_uid)
        .collection(_INTEGRATION_SUBCOLLECTION).document(_INTEGRATION_DOC)
    )

    @firestore.transactional
    def apply(transaction):
        require_account_writable(client, transaction, firebase_uid)
        transaction.set(ref, payload, merge=True)

    run_transaction(client, apply)
    return {
        "anilist_user_id": anilist_user_id,
        "anilist_username": anilist_username,
        "expires_at": expires_at.isoformat(),
    }


def load_tokens(firebase_uid: str) -> Optional[Dict[str, Any]]:
    """Return decrypted token payload or None if missing."""
    snap = _doc_ref(firebase_uid).get()
    if not snap.exists:
        return None

    raw = snap.to_dict() or {}
    access_enc = raw.get("accessToken")
    refresh_enc = raw.get("refreshToken")

    if not access_enc:
        return None

    expires_at = raw.get("expiresAt")
    if hasattr(expires_at, "to_datetime"):  # Firestore Timestamp
        expires_at = expires_at.to_datetime()

    return {
        "access_token": decrypt(access_enc),
        "refresh_token": decrypt(refresh_enc) if refresh_enc else None,
        "expires_at": expires_at,
        "anilist_user_id": raw.get("anilistUserId"),
        "anilist_username": raw.get("anilistUsername"),
        "anilist_avatar": raw.get("anilistAvatar"),
    }


def delete_tokens(firebase_uid: str) -> None:
    """Remove the AniList integration document entirely."""
    _doc_ref(firebase_uid).delete()


def is_expired(expires_at: Optional[datetime], skew_seconds: int = 60) -> bool:
    """True if `expires_at` is missing or within `skew_seconds` of now."""
    if not expires_at:
        return True
    if expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=timezone.utc)
    return datetime.now(timezone.utc) + timedelta(seconds=skew_seconds) >= expires_at
