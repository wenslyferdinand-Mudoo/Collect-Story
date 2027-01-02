"""Server-only write barrier for account deletion and stale authenticated requests.

The minimal lock has no profile/collection data. Production must approve
retention and configure removal after purgeAfter; never remove it at the
instant of Auth deletion because previously minted Firebase tokens may still
reach Firestore rules.
"""
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException
from google.cloud import firestore

from app.core.firestore_transactions import run_transaction

LOCK_COLLECTION = "accountDeletionLocks"
LOCK_RETENTION_HOURS = 24


def _ref(client, uid):
    return client.collection(LOCK_COLLECTION).document(uid)


def require_account_writable(client, transaction, uid):
    """Read the same lock inside each potentially recreating write transaction.

    A concurrent begin-deletion commit conflicts with a transaction that read
    the absence of this document. The SDK retry then fails closed.
    """
    if _ref(client, uid).get(transaction=transaction).exists:
        raise HTTPException(status_code=409, detail="Account deletion in progress")


def begin_account_deletion(client, uid):
    ref = _ref(client, uid)

    @firestore.transactional
    def apply(transaction):
        if not ref.get(transaction=transaction).exists:
            transaction.set(ref, {"status": "pending", "startedAt": firestore.SERVER_TIMESTAMP})

    run_transaction(client, apply)


def complete_account_deletion(client, uid):
    ref = _ref(client, uid)

    @firestore.transactional
    def apply(transaction):
        snapshot = ref.get(transaction=transaction)
        data = snapshot.to_dict() or {}
        if data.get("status") == "completed" and data.get("purgeAfter") is not None:
            return
        transaction.set(ref, {
            "status": "completed",
            "completedAt": firestore.SERVER_TIMESTAMP,
            "purgeAfter": datetime.now(timezone.utc) + timedelta(hours=LOCK_RETENTION_HOURS),
        }, merge=True)

    run_transaction(client, apply)
