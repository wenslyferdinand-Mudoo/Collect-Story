"""
Collect Story - Firebase Admin SDK Integration
Server-side Firebase operations with Admin SDK
"""

import os
import hashlib
from threading import Lock
from uuid import UUID
from typing import Optional, Dict, Any

import firebase_admin
from firebase_admin import credentials, auth, firestore
from starlette.concurrency import run_in_threadpool
from fastapi import HTTPException, status

from app.core.firestore_transactions import run_transaction
from app.core.account_deletion import require_account_writable
from app.core.config import settings


# Only user-editable collection metadata is accepted by the storage service.
# Reward flags, canonical identity and timestamps are server-owned even when
# a future internal caller bypasses the HTTP request model.
_COLLECTION_EDITABLE_FIELDS = frozenset({
    "title", "posterPath", "rating", "memoryTag", "review", "recommendations",
    "isFavorite", "watchlist", "isRewatched", "rewatchCount", "watchedDate",
})
_COLLECTION_CREATE_FIELDS = _COLLECTION_EDITABLE_FIELDS | {
    "contentId", "contentType", "id", "userId", "addedAt",
}


# ====================
# Firebase Initialization
# ====================

_firebase_init_lock = Lock()


def initialize_firebase():
    """Initialize Firebase Admin SDK exactly once under concurrent requests."""
    with _firebase_init_lock:
        _initialize_firebase_locked()


def _require_firebase_configuration():
    project = settings.FIREBASE_PROJECT_ID
    database = settings.FIRESTORE_DATABASE_ID
    if not project or project.strip() != project or not database or database.strip() != database:
        raise RuntimeError("Firebase binding configuration invalid")
    if settings.is_production:
        if (project.startswith("demo-")
                or "FIRESTORE_DATABASE_ID" not in settings.model_fields_set
                or any(os.environ.get(name) for name in (
                    "FIREBASE_AUTH_EMULATOR_HOST", "FIRESTORE_EMULATOR_HOST",
                ))):
            raise RuntimeError("Firebase production binding configuration invalid")


def _require_firebase_project(app):
    expected = settings.FIREBASE_PROJECT_ID
    if app.project_id != expected or getattr(app.credential, "project_id", None) != expected:
        raise RuntimeError("Firebase project binding mismatch")


def _initialize_firebase_locked():
    _require_firebase_configuration()
    try:
        # Reuse only an app bound to the intended authentication project.
        app = firebase_admin.get_app()
    except ValueError:
        # Not initialized, proceed with initialization
        cred = None

        # Try credentials path first
        if settings.FIREBASE_CREDENTIALS_PATH:
            if not os.path.isfile(settings.FIREBASE_CREDENTIALS_PATH):
                raise RuntimeError("Configured Firebase credential file unavailable")
            cred = credentials.Certificate(settings.FIREBASE_CREDENTIALS_PATH)
        else:
            # Use environment variables
            service_account_info = {
                "type": "service_account",
                "project_id": settings.FIREBASE_PROJECT_ID,
                "private_key": settings.FIREBASE_PRIVATE_KEY.replace("\\n", "\n"),
                "client_email": settings.FIREBASE_CLIENT_EMAIL,
                "token_uri": "https://oauth2.googleapis.com/token",
            }
            cred = credentials.Certificate(service_account_info)

        if cred.project_id != settings.FIREBASE_PROJECT_ID:
            raise RuntimeError("Firebase credential project binding mismatch")
        app = firebase_admin.initialize_app(cred, {
            'projectId': settings.FIREBASE_PROJECT_ID,
        })
    _require_firebase_project(app)


def is_firebase_initialized() -> bool:
    """Return True only for a default Admin app with the intended binding."""
    try:
        _require_firebase_configuration()
        _require_firebase_project(firebase_admin.get_app())
        return True
    except (ValueError, RuntimeError):
        return False


def get_firestore_client():
    """Get Firestore client bound to the configured database.

    The candidate uses the named database `default` locally. Production
    requires an explicit owner-approved database; the authentication and
    Firestore project must match the configured Admin credentials.
    """
    initialize_firebase()
    from google.cloud import firestore as google_firestore

    app = firebase_admin.get_app()
    return google_firestore.Client(
        project=settings.FIREBASE_PROJECT_ID,
        credentials=app.credential.get_credential(),
        database=settings.FIRESTORE_DATABASE_ID,
    )


# ====================
# Authentication
# ====================

async def verify_firebase_token(token: str) -> Optional[Dict[str, Any]]:
    """Reject invalid/revoked identities; report infrastructure failure separately."""
    try:
        initialize_firebase()
    except Exception:
        raise HTTPException(status_code=503, detail="Authentication service unavailable") from None
    try:
        return await run_in_threadpool(auth.verify_id_token, token, check_revoked=True)
    except (auth.InvalidIdTokenError, auth.ExpiredIdTokenError, auth.RevokedIdTokenError,
            auth.UserDisabledError, auth.UserNotFoundError, ValueError):
        return None
    except Exception:
        raise HTTPException(status_code=503, detail="Authentication service unavailable") from None


async def get_user_by_uid(uid: str) -> Optional[Dict[str, Any]]:
    """Get user by Firebase UID"""
    try:
        initialize_firebase()
        user = await run_in_threadpool(auth.get_user, uid)
        return {
            "uid": user.uid,
            "email": user.email,
            "display_name": user.display_name,
            "photo_url": user.photo_url,
            "email_verified": user.email_verified,
            "disabled": user.disabled,
            "tokens_valid_after_timestamp": user.tokens_valid_after_timestamp,
            "custom_claims": user.custom_claims,
        }
    except auth.UserNotFoundError:
        return None


async def set_admin_claim(uid: str, is_admin: bool = True):
    """Set admin custom claim for user"""
    try:
        initialize_firebase()
        auth.set_custom_user_claims(uid, {"admin": is_admin})
        return True
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to set admin claim: {str(e)}"
        )


async def revoke_refresh_tokens(uid: str):
    """Revoke all refresh tokens for user"""
    try:
        initialize_firebase()
        await run_in_threadpool(auth.revoke_refresh_tokens, uid)
        return True
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Failed to revoke tokens; retry the request."
        ) from exc


# ====================
# Firestore Operations
# ====================

def new_profile_payload(user_id: str, email=None) -> dict:
    """Canonical initial profile for an absent document; never a migration."""
    # The same canonical safe defaults as the client bootstrap rules.
    # Never spread arbitrary data into a new privileged profile.
    return {
        "id": user_id,
        "email": email if isinstance(email, str) else "",
        "displayName": None,
        "photoUrl": None,
        "createdAt": firestore.SERVER_TIMESTAMP,
        "lastLoginAt": firestore.SERVER_TIMESTAMP,
        "totalXp": 0,
        "currentLevel": 1,
        "levelTitle": "Beginner Watcher",
        "currentStreak": 0,
        "longestStreak": 0,
        "totalMovies": 0,
        "totalSeries": 0,
        "totalAnime": 0,
        "totalManga": 0,
        "totalComics": 0,
        "totalWatchTimeMinutes": 0,
        "favoriteGenres": [],
        "isPremium": False,
        "preferences": {"timezone": "UTC"},
    }


class FirestoreService:
    """Firestore database service"""

    def __init__(self):
        self.db = get_firestore_client()

    # Users
    def get_user_doc(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Get user document"""
        doc = self.db.collection("users").document(user_id).get()
        return doc.to_dict() if doc.exists else None

    def create_user_doc(self, user_id: str, data: Dict[str, Any]):
        """Bootstrap once, without replacing a concurrently initialized profile."""
        doc_ref = self.db.collection("users").document(user_id)
        payload = new_profile_payload(user_id, data.get("email"))

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            if not snapshot.exists:
                transaction.set(doc_ref, payload)

        run_transaction(self.db, apply)
        saved = doc_ref.get().to_dict() or {}
        return {"id": user_id, **saved}

    def update_user_doc(self, user_id: str, data: Dict[str, Any]):
        """Update an existing owner profile only while writes are allowed."""
        doc_ref = self.db.collection("users").document(user_id)
        payload = {**data, "updatedAt": firestore.SERVER_TIMESTAMP}

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            if not snapshot.exists:
                raise HTTPException(status_code=404, detail="Account not found")
            updates = {**payload}
            if "preferences" in updates:
                existing = (snapshot.to_dict() or {}).get("preferences")
                incoming = updates["preferences"]
                if not isinstance(incoming, dict):
                    raise HTTPException(status_code=422, detail="Invalid profile preferences")
                if existing is not None and not isinstance(existing, dict):
                    raise HTTPException(status_code=409, detail="Legacy profile preferences require review")
                # Transactional merge of just the requested preferences. An
                # older profile may contain unknown keys that must survive.
                updates["preferences"] = {**(existing or {}), **incoming}
            transaction.update(doc_ref, updates)

        run_transaction(self.db, apply)
        saved = doc_ref.get().to_dict() or {}
        return {"id": user_id, **saved}

    # Collections — canonical path: users/{uid}/collection/{itemId}
    def _user_collection(self, user_id: str):
        return self.db.collection("users").document(user_id).collection("collection")

    @staticmethod
    def _valid_collection_id(item_id: str) -> bool:
        return (isinstance(item_id, str) and 1 <= len(item_id) <= 180
                and "/" not in item_id and "\x00" not in item_id
                and item_id not in (".", ".."))

    @staticmethod
    def _collection_payload(snapshot, user_id: str) -> dict:
        data = snapshot.to_dict() or {}
        if not snapshot.exists or data.get("userId") != user_id:
            # A conflicting stored owner is not a valid row. Never leak its
            # content or silently claim the remaining collection is complete.
            raise HTTPException(status_code=409, detail="Collection integrity conflict")
        return {**data, "id": snapshot.id, "userId": user_id}

    def get_user_collections(
        self, user_id: str, limit: int = 50, start_after: Optional[str] = None
    ) -> dict:
        """Read an owner-bound, stable document-identity cursor page.

        Ordering by addedAt quietly excludes legacy documents that have no
        date. Traverse document identity instead; the client sorts its
        confirmed collection by date after reading all pages. An anchor is
        a position in this owner's collection, not a cross-account lookup,
        and remains usable if its document was deleted between pages.
        """
        if type(limit) is not int or not 1 <= limit <= 100:
            raise ValueError("Invalid collection page size")
        owner_collection = self._user_collection(user_id)
        query = owner_collection.order_by("__name__")
        if start_after is not None:
            if not self._valid_collection_id(start_after):
                raise ValueError("Invalid collection cursor")
            query = query.start_after({"__name__": owner_collection.document(start_after)})
        docs = list(query.limit(limit + 1).stream())
        has_more = len(docs) > limit
        page_docs = docs[:limit]
        items = [self._collection_payload(doc, user_id) for doc in page_docs]
        return {
            "collections": items,
            "next_cursor": page_docs[-1].id if has_more and page_docs else None,
            "has_more": has_more,
        }

    def get_collection_stat_rows(self, user_id: str, limit: int) -> list:
        """Fetch only the fields needed for one bounded aggregate snapshot.

        Order by document identity, not addedAt: legacy collection items
        without a date are still part of the collection. The owner path
        is derived from the authenticated UID, never from client input.
        """
        query = self._user_collection(user_id).select(["contentType", "rating", "userId"])
        docs = query.order_by("__name__").limit(limit).stream()
        rows = []
        for doc in docs:
            verified = self._collection_payload(doc, user_id)
            rows.append({key: verified[key] for key in ("contentType", "rating") if key in verified})
        return rows

    def get_all_user_collections(self, user_id: str) -> list:
        """Read all canonical collection items for trusted aggregate calculations."""
        docs = self._user_collection(user_id).order_by("__name__").stream()
        return [self._collection_payload(doc, user_id) for doc in docs]

    def create_collection(self, user_id: str, collection_data: Dict[str, Any]):
        """Create a canonical collection item with a stable idempotency key."""
        data = dict(collection_data)
        if set(data) - _COLLECTION_CREATE_FIELDS:
            raise ValueError("Collection creation contains server-owned or unsupported fields")
        if "userId" in data and data["userId"] != user_id:
            raise ValueError("Collection identity conflict")
        content_type = str(data.get("contentType", "")).strip()
        content_id = str(data.get("contentId", "")).strip()
        if not content_type or not content_id:
            raise ValueError("contentType and contentId are required")
        item_id = f"{content_type}_{content_id}"
        if not self._valid_collection_id(item_id):
            raise ValueError("Invalid collection identity")
        if "id" in data and data["id"] != item_id:
            raise ValueError("Collection identity conflict")
        doc_ref = self._user_collection(user_id).document(item_id)
        data.update({"id": item_id, "userId": user_id, "addedAt": firestore.SERVER_TIMESTAMP})

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            current = doc_ref.get(transaction=transaction)
            if not current.exists:
                transaction.set(doc_ref, data)
            else:
                verified = self._collection_payload(current, user_id)
                if verified.get("contentType") != content_type or verified.get("contentId") != content_id:
                    raise HTTPException(status_code=409, detail="Collection identity conflict")

        run_transaction(self.db, apply)
        verified = self._collection_payload(doc_ref.get(), user_id)
        if verified.get("contentType") != content_type or verified.get("contentId") != content_id:
            raise HTTPException(status_code=409, detail="Collection identity conflict")
        return verified

    def get_collection_by_id(self, user_id: str, item_id: str) -> Optional[Dict[str, Any]]:
        """Read only an item beneath the authenticated user's collection."""
        if not self._valid_collection_id(item_id):
            return None
        doc = self._user_collection(user_id).document(item_id).get()
        if not doc.exists or (doc.to_dict() or {}).get("userId") != user_id:
            return None
        return self._collection_payload(doc, user_id)

    def update_collection(self, user_id: str, item_id: str, collection_data: Dict[str, Any]):
        """Update an item only within the authenticated user's collection."""
        if not self._valid_collection_id(item_id):
            raise ValueError("Collection item not found")
        data = dict(collection_data)
        if set(data) - (_COLLECTION_EDITABLE_FIELDS | {"updatedAt"}):
            raise ValueError("Collection update contains server-owned or unsupported fields")
        data["updatedAt"] = firestore.SERVER_TIMESTAMP
        doc_ref = self._user_collection(user_id).document(item_id)

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            current = snapshot.to_dict() or {}
            if not snapshot.exists or current.get("userId") != user_id:
                raise ValueError("Collection item not found")
            patch = dict(data)
            old_count = current.get("rewatchCount")
            if old_count is None:
                old_count = 0
            next_count = patch.get("rewatchCount", old_count)
            next_watchlist = patch.get("watchlist", current.get("watchlist"))
            pending = current.get("rewatchPendingIndex")
            if "rewatchCount" in patch:
                if (type(old_count) is not int or type(next_count) is not int
                        or old_count < 0 or not 0 <= next_count <= 10000):
                    raise ValueError("Invalid rewatch count")
                if next_count > old_count + 1:
                    raise ValueError("A rewatch must be recorded one at a time")
                if next_count > old_count and pending is not None:
                    raise ValueError("Previous rewatch reward must finish; retry previous request")
                if (next_count == old_count + 1 and current.get("watchlist") is False
                        and next_watchlist is False and current.get("deleted") is not True):
                    patch["rewatchPendingIndex"] = next_count
            if (next_watchlist is not False or current.get("deleted") is True
                    or (pending is not None and (type(pending) is not int
                        or type(next_count) is not int or next_count < pending))):
                if pending is not None:
                    patch["rewatchPendingIndex"] = firestore.DELETE_FIELD
            # Retried identical updates do not generate another write or
            # updatedAt timestamp, reducing contention with the XP transaction.
            patch = {
                key: value for key, value in patch.items()
                if key != "updatedAt" and (value is firestore.DELETE_FIELD or current.get(key) != value)
            }
            if patch:
                patch["updatedAt"] = firestore.SERVER_TIMESTAMP
                transaction.update(doc_ref, patch)

        run_transaction(self.db, apply)
        return self._collection_payload(doc_ref.get(), user_id)

    def delete_collection(self, user_id: str, item_id: str):
        """Recheck the owner in the same transaction as the deletion."""
        if not self._valid_collection_id(item_id):
            raise HTTPException(status_code=404, detail="Item not found")
        doc_ref = self._user_collection(user_id).document(item_id)

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            if not snapshot.exists or (snapshot.to_dict() or {}).get("userId") != user_id:
                raise HTTPException(status_code=404, detail="Item not found")
            transaction.delete(doc_ref)

        run_transaction(self.db, apply)
        return {"message": "Item removed", "item_id": item_id}

    # Viewing History
    def get_viewing_history(
        self, user_id: str, content_id: Optional[str] = None,
        content_type: Optional[str] = None, limit: int = 100,
        start_after: Optional[str] = None,
    ) -> dict:
        """Read one stable page, using a cursor scoped to owner and title."""
        from google.cloud.firestore_v1.base_query import FieldFilter

        collection = self.db.collection("viewingHistory")
        query = collection.where(filter=FieldFilter("userId", "==", user_id))
        if content_id is not None:
            query = query.where(filter=FieldFilter("contentId", "==", content_id))
        types = ("tv", "series") if content_type in ("tv", "series") else (content_type,)
        if content_type is not None:
            query = query.where(filter=FieldFilter(
                "contentType", "in" if len(types) > 1 else "==",
                list(types) if len(types) > 1 else content_type,
            ))
        query = query.order_by("viewedAt", direction=firestore.Query.DESCENDING).order_by(
            "__name__", direction=firestore.Query.DESCENDING,
        )
        if start_after is not None:
            if not 1 <= len(start_after) <= 128 or "/" in start_after:
                raise HTTPException(status_code=422, detail="Invalid viewing history cursor")
            cursor = collection.document(start_after).get()
            data = cursor.to_dict() or {}
            if (not cursor.exists or data.get("userId") != user_id
                    or data.get("viewedAt") is None
                    or (content_id is not None and data.get("contentId") != content_id)
                    or (content_type is not None and data.get("contentType") not in types)):
                raise HTTPException(status_code=422, detail="Invalid viewing history cursor")
            query = query.start_after(cursor)
        docs = list(query.limit(limit + 1).stream())
        page = docs[:limit]
        has_more = len(docs) > limit
        return {
            "entries": [{**(doc.to_dict() or {}), "id": doc.id} for doc in page],
            "has_more": has_more,
            "next_cursor": page[-1].id if has_more and page else None,
        }

    def create_viewing_history(
        self, user_id: str, data: Dict[str, Any], client_request_id: Optional[str] = None,
    ):
        """Create an experience; keyed clients can safely retry an uncertain response."""
        payload = {**data, "userId": user_id}
        payload.pop("id", None)
        payload["viewedAt"] = payload.get("viewedAt") or firestore.SERVER_TIMESTAMP
        history = self.db.collection("viewingHistory")
        if client_request_id is None:
            # Backward compatibility for existing clients without a request key.
            doc_ref = history.document()

            @firestore.transactional
            def apply_legacy(transaction):
                require_account_writable(self.db, transaction, user_id)
                transaction.set(doc_ref, payload)

            run_transaction(self.db, apply_legacy)
        else:
            try:
                parsed = UUID(client_request_id)
                if parsed.version != 4 or str(parsed) != client_request_id:
                    raise ValueError("not a canonical UUID v4")
            except (ValueError, TypeError, AttributeError):
                raise HTTPException(status_code=422, detail="Invalid request key") from None
            owner_ref = self.db.collection("users").document(user_id)
            request_ref = owner_ref.collection("viewingHistoryRequests").document(client_request_id)
            identity = hashlib.sha256(f"{user_id}\0{client_request_id}".encode()).hexdigest()
            doc_ref = history.document(f"vh_{identity}")

            @firestore.transactional
            def apply(transaction):
                require_account_writable(self.db, transaction, user_id)
                owner = owner_ref.get(transaction=transaction)
                request = request_ref.get(transaction=transaction)
                existing = doc_ref.get(transaction=transaction)
                if not owner.exists:
                    raise HTTPException(status_code=404, detail="Account not found")
                if request.exists:
                    marker = request.to_dict() or {}
                    current = existing.to_dict() or {}
                    # A deleted experience cannot be resurrected with its old key.
                    if (marker.get("entryId") != doc_ref.id or not existing.exists
                            or current.get("userId") != user_id
                            or current.get("contentId") != payload.get("contentId")
                            or current.get("contentType") != payload.get("contentType")):
                        raise HTTPException(status_code=409, detail="Request key already used")
                    return
                if existing.exists:
                    raise HTTPException(status_code=409, detail="Request key already used")
                transaction.set(doc_ref, payload)
                # Contains only the opaque ID, not title/notes/reactions. This
                # private marker survives entry deletion to reject stale replays.
                # Account cascade deletes the owner's entire subcollection.
                transaction.set(request_ref, {"entryId": doc_ref.id})

            run_transaction(self.db, apply)
        saved = doc_ref.get().to_dict() or {}
        if saved.get("userId") != user_id:
            raise HTTPException(status_code=409, detail="Experience no longer available")
        return {**saved, "id": doc_ref.id}

    def update_viewing_history(self, user_id: str, entry_id: str, data: Dict[str, Any]):
        """Authorize and update the same document in one Firestore transaction."""
        allowed = {
            "viewingDate", "viewingContext", "emotionalReactions",
            "personalNote", "score", "impactScore",
        }
        patch = {key: value for key, value in data.items() if key in allowed}
        doc_ref = self.db.collection("viewingHistory").document(entry_id)

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            current = snapshot.to_dict() or {}
            if not snapshot.exists or current.get("userId") != user_id:
                raise HTTPException(status_code=404, detail="Entry not found")
            changes = {key: value for key, value in patch.items() if current.get(key) != value}
            if changes:
                changes["updatedAt"] = firestore.SERVER_TIMESTAMP
                transaction.update(doc_ref, changes)

        run_transaction(self.db, apply)
        # A subsequent concurrent delete/replacement may happen after commit.
        # Never disclose a response belonging to another account.
        saved = doc_ref.get().to_dict() or {}
        if saved.get("userId") != user_id:
            raise HTTPException(status_code=404, detail="Entry not found")
        return {**saved, "id": entry_id}

    def delete_viewing_history(self, user_id: str, entry_id: str):
        """Authorize the delete atomically against the current owner."""
        doc_ref = self.db.collection("viewingHistory").document(entry_id)

        @firestore.transactional
        def apply(transaction):
            require_account_writable(self.db, transaction, user_id)
            snapshot = doc_ref.get(transaction=transaction)
            current = snapshot.to_dict() or {}
            if not snapshot.exists or current.get("userId") != user_id:
                raise HTTPException(status_code=404, detail="Entry not found")
            transaction.delete(doc_ref)

        run_transaction(self.db, apply)
        return {"message": "Entry deleted", "entry_id": entry_id}

    # Content Cache
    def get_cached_content(self, content_id: str, content_type: str) -> Optional[Dict[str, Any]]:
        """Read only a fresh, identity-matched catalog cache entry.

        Malformed metadata is a cache miss, not a confirmed catalog result
        and not an error that forces a client to retry the same corrupt data.
        The existing entry is never edited or deleted by this read.
        """
        from datetime import datetime, timezone

        cache_key = f"{content_type}_{content_id}"
        doc = self.db.collection("contentCache").document(cache_key).get()
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        cached_at = data.get("cachedAt")
        ttl = data.get("ttl", 3600)
        if (type(ttl) is not int or ttl <= 0
                or not isinstance(cached_at, datetime) or cached_at.utcoffset() is None):
            return None
        age = (datetime.now(timezone.utc) - cached_at).total_seconds()
        if not 0 <= age < ttl:
            return None
        if "contentId" in data and str(data["contentId"]) != content_id:
            return None
        if "contentType" in data and data["contentType"] != content_type:
            return None
        content = data.get("content")
        if (not isinstance(content, dict) or str(content.get("id")) != content_id
                or content.get("isCatalogFallback") is True
                or content.get("is_catalog_fallback") is True):
            return None
        return content

    def cache_content(self, content_id: str, content_type: str, content: Dict[str, Any], ttl: int = 3600):
        """Cache content in Firestore"""
        cache_key = f"{content_type}_{content_id}"
        self.db.collection("contentCache").document(cache_key).set({
            "content": content,
            "contentId": content_id,
            "contentType": content_type,
            "cachedAt": firestore.SERVER_TIMESTAMP,
            "ttl": ttl
        })


# ====================
# Global Service Instance
# ====================

_db_service = None
_db_service_lock = Lock()


def get_db_service() -> FirestoreService:
    """Get Firestore service singleton"""
    global _db_service
    if _db_service is None:
        with _db_service_lock:
            if _db_service is None:
                _db_service = FirestoreService()
    return _db_service
