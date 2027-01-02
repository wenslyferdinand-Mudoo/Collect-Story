"""Server-only persistent refresh rotation using Firestore transactions.

No raw tokens are stored. Each login has one session document inside the
account's recursively deleted subtree; each rotation updates that same doc.
"""
from datetime import datetime, timezone
from hashlib import sha256

from fastapi import HTTPException
from google.cloud import firestore
from starlette.concurrency import run_in_threadpool

from app.core.firestore_transactions import run_transaction
from app.core.firebase import get_firestore_client
from app.core.account_deletion import require_account_writable


def _session_ref(uid: str, sid: str):
    return get_firestore_client().collection("users").document(uid).collection("authSessions").document(sid)


def _jti_hash(jti: str) -> str:
    return sha256(jti.encode("utf-8")).hexdigest()


def _active(data: dict, payload: dict, now: int) -> bool:
    return (
        data.get("revoked") is False
        and data.get("firebase_iat") == payload["firebase_iat"]
        and type(data.get("expires_at")) is int
        and data["expires_at"] > now
    )


def _now() -> int:
    return int(datetime.now(timezone.utc).timestamp())


async def create_session(payload: dict) -> None:
    """Persist a fresh session before returning either token to the caller."""
    def create():
        db = get_firestore_client()
        uid = payload["sub"]
        ref = db.collection("users").document(uid).collection("authSessions").document(payload["sid"])

        @firestore.transactional
        def apply(transaction):
            require_account_writable(db, transaction, uid)
            if ref.get(transaction=transaction).exists:
                raise HTTPException(status_code=409, detail="Authentication session already exists")
            transaction.set(ref, {
                "refresh_hash": _jti_hash(payload["jti"]),
                "firebase_iat": payload["firebase_iat"],
                "expires_at": payload["exp"],
                "revoked": False,
            })

        run_transaction(db, apply)

    try:
        await run_in_threadpool(create)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication session store unavailable") from exc


async def active_session(payload: dict) -> bool:
    def read():
        snapshot = _session_ref(payload["sub"], payload["sid"]).get()
        return snapshot.exists and _active(snapshot.to_dict() or {}, payload, _now())

    try:
        return await run_in_threadpool(read)
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication session store unavailable") from exc


async def rotate_session(previous: dict, replacement: dict) -> bool:
    """Compare-and-set; only one request can consume each refresh JTI."""
    if any(previous[k] != replacement[k] for k in ("sub", "sid", "firebase_iat")):
        return False

    def rotate():
        db = get_firestore_client()
        ref = db.collection("users").document(previous["sub"]).collection("authSessions").document(previous["sid"])

        @firestore.transactional
        def apply(transaction):
            require_account_writable(db, transaction, previous["sub"])
            snapshot = ref.get(transaction=transaction)
            data = snapshot.to_dict() or {}
            if (
                not snapshot.exists
                or not _active(data, previous, _now())
                or data.get("refresh_hash") != _jti_hash(previous["jti"])
            ):
                return False
            transaction.update(ref, {
                "refresh_hash": _jti_hash(replacement["jti"]),
                "expires_at": replacement["exp"],
            })
            return True

        return run_transaction(db, apply)

    try:
        return await run_in_threadpool(rotate)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication session store unavailable") from exc


async def revoke_session(uid: str, sid: str) -> None:
    """Revocation wins over concurrent rotations and never recreates a missing session."""
    def revoke():
        db = get_firestore_client()
        ref = db.collection("users").document(uid).collection("authSessions").document(sid)

        @firestore.transactional
        def apply(transaction):
            snapshot = ref.get(transaction=transaction)
            if snapshot.exists:
                transaction.update(ref, {"revoked": True})

        run_transaction(db, apply)

    try:
        await run_in_threadpool(revoke)
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Authentication session store unavailable") from exc
