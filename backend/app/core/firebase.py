"""
Collect Story - Firebase Admin SDK Integration
Server-side Firebase operations with Admin SDK
"""

import json
import os
from functools import lru_cache
from typing import Optional, Dict, Any

import firebase_admin
from firebase_admin import credentials, auth, exceptions as firebase_exceptions
from google.cloud import firestore as gcf
from fastapi import HTTPException, status

from app.core.config import settings
from app.core.redis_client import get_redis_client

# Aliases so existing code using firestore.SERVER_TIMESTAMP etc. still works
firestore = gcf


# ====================
# Firebase Initialization
# ====================

def initialize_firebase():
    """Initialize Firebase Admin SDK"""
    try:
        # Check if already initialized
        firebase_admin.get_app()
    except ValueError:
        # Not initialized, proceed with initialization
        cred = None
        
        # Try credentials path first
        if settings.FIREBASE_CREDENTIALS_PATH and os.path.exists(settings.FIREBASE_CREDENTIALS_PATH):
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
        
        firebase_admin.initialize_app(cred, {
            'projectId': settings.FIREBASE_PROJECT_ID,
        })


def is_firebase_initialized() -> bool:
    """Return True if the Firebase Admin SDK has a default app registered.

    Used by the readiness probe so the orchestrator can stop routing traffic
    if the SDK failed to start (e.g. invalid service account credentials).
    """
    try:
        firebase_admin.get_app()
        return True
    except ValueError:
        return False


_firestore_client = None

def get_firestore_client():
    """Get Firestore client (cached singleton)."""
    global _firestore_client
    if _firestore_client is not None:
        return _firestore_client

    initialize_firebase()
    # The Firestore database for this project was created with the ID
    # 'default' (without parentheses). The firebase_admin firestore.client()
    # defaults to '(default)' which doesn't exist, so we create the client
    # directly with the correct database ID.
    from google.oauth2 import service_account

    service_account_info = {
        "type": "service_account",
        "project_id": settings.FIREBASE_PROJECT_ID,
        "private_key": settings.FIREBASE_PRIVATE_KEY.replace("\\n", "\n"),
        "client_email": settings.FIREBASE_CLIENT_EMAIL,
        "token_uri": "https://oauth2.googleapis.com/token",
    }
    creds = service_account.Credentials.from_service_account_info(
        service_account_info,
        scopes=["https://www.googleapis.com/auth/datastore"],
    )
    _firestore_client = gcf.Client(
        project=settings.FIREBASE_PROJECT_ID,
        credentials=creds,
        database="default",
    )
    return _firestore_client


# ====================
# Authentication
# ====================

async def verify_firebase_token(token: str) -> Optional[Dict[str, Any]]:
    """Verify Firebase ID token"""
    try:
        initialize_firebase()
        decoded_token = auth.verify_id_token(token)
        return decoded_token
    except Exception:
        return None


async def get_user_by_uid(uid: str) -> Optional[Dict[str, Any]]:
    """Get user by Firebase UID"""
    try:
        initialize_firebase()
        user = auth.get_user(uid)
        return {
            "uid": user.uid,
            "email": user.email,
            "display_name": user.display_name,
            "photo_url": user.photo_url,
            "email_verified": user.email_verified,
            "disabled": user.disabled,
            "custom_claims": user.custom_claims,
        }
    except firebase_exceptions.UserNotFoundError:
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
        auth.revoke_refresh_tokens(uid)
        return True
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to revoke tokens: {str(e)}"
        )


# ====================
# Firestore Operations
# ====================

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
        """Create user document"""
        data["createdAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("users").document(user_id).set(data)
        return data
    
    def update_user_doc(self, user_id: str, data: Dict[str, Any]):
        """Update user document"""
        data["updatedAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("users").document(user_id).update(data)
        return data
    
    # Collections
    def get_user_collections_page(
        self,
        user_id: str,
        limit: int = 50,
        cursor: Optional[str] = None,
    ) -> tuple:
        """Get one page of the user's collection, ordered by addedAt desc.

        Returns (items, next_cursor, has_more). `cursor` is the document id
        of the last item from the previous page (opaque to the client).

        This replaces the old `get_user_collections(limit=50)` which silently
        truncated any collection above 50 items with no way to fetch the
        rest — a real data-loss bug for active users.
        """
        query = (
            self.db.collection("collections")
            .where("userId", "==", user_id)
            .order_by("addedAt", direction=firestore.Query.DESCENDING)
        )

        if cursor:
            cursor_doc = self.db.collection("collections").document(cursor).get()
            if cursor_doc.exists:
                query = query.start_after(cursor_doc)

        # Fetch one extra document to know whether there is a next page.
        docs = list(query.limit(limit + 1).stream())
        has_more = len(docs) > limit
        docs = docs[:limit]

        items = [{"id": doc.id, **doc.to_dict()} for doc in docs]
        next_cursor = items[-1]["id"] if has_more and items else None
        return items, next_cursor, has_more

    def get_all_user_collections(self, user_id: str, hard_cap: int = 5000) -> list:
        """Fetch the user's *entire* collection across pages.

        Used internally where the full set is required regardless of UI
        pagination (duplicate-content check on add, aggregate stats). Bounded
        by `hard_cap` as a safety net against pathological collections.
        """
        items: list = []
        cursor = None
        page_size = 200
        while len(items) < hard_cap:
            page_items, cursor, has_more = self.get_user_collections_page(
                user_id, limit=page_size, cursor=cursor,
            )
            items.extend(page_items)
            if not has_more:
                break
        return items[:hard_cap]

    
    def create_collection(self, user_id: str, collection_data: Dict[str, Any]):
        """Create new collection and update user counters atomically."""
        collection_data["userId"] = user_id
        collection_data["createdAt"] = firestore.SERVER_TIMESTAMP
        collection_data["addedAt"] = collection_data.get("addedAt") or firestore.SERVER_TIMESTAMP
        doc_ref = self.db.collection("collections").document()

        @firestore.transactional
        def _create_in_transaction(tx, doc_ref, collection_data):
            tx.set(doc_ref, collection_data)

            # Update per-type counters in the canonical user document.
            content_type = collection_data.get("contentType")
            counter_field = {
                "movie": "totalMovies",
                "tv": "totalSeries",
                "anime": "totalAnime",
                "manga": "totalManga",
            }.get(content_type)

            user_ref = self.db.collection("users").document(user_id)
            user_updates: Dict[str, Any] = {
                "lastActivityDate": firestore.SERVER_TIMESTAMP,
            }
            if counter_field:
                user_updates[counter_field] = firestore.Increment(1)
            tx.set(user_ref, user_updates, merge=True)

            return doc_ref.id

        transaction = self.db.transaction()
        doc_id = _create_in_transaction(transaction, doc_ref, collection_data)
        collection_data["id"] = doc_id
        return collection_data
    
    def get_collection_by_id(self, item_id: str) -> Optional[Dict[str, Any]]:
        """Get a collection item by its document id."""
        doc = self.db.collection("collections").document(item_id).get()
        if not doc.exists:
            return None
        data = doc.to_dict()
        data["id"] = doc.id
        return data
    
    def update_collection(self, item_id: str, collection_data: Dict[str, Any]):
        """Update an existing collection item"""
        collection_data["updatedAt"] = firestore.SERVER_TIMESTAMP
        doc_ref = self.db.collection("collections").document(item_id)
        doc_ref.update(collection_data)
        return {**collection_data, "id": item_id}
    
    def delete_collection(self, item_id: str):
        """Delete a collection item"""
        self.db.collection("collections").document(item_id).delete()
        return {"message": "Item removed", "item_id": item_id}

    # Viewing History
    def get_viewing_history(
        self,
        user_id: str,
        content_id: Optional[str] = None,
        content_type: Optional[str] = None,
        limit: int = 100,
    ) -> list:
        """Get user's viewing history, optionally filtered by content."""
        query = self.db.collection("viewingHistory").where("userId", "==", user_id)
        if content_id is not None:
            query = query.where("contentId", "==", content_id)
        if content_type is not None:
            query = query.where("contentType", "==", content_type)
        query = query.order_by("viewedAt", direction=firestore.Query.DESCENDING)
        docs = query.limit(limit).stream()
        return [{"id": doc.id, **doc.to_dict()} for doc in docs]

    def create_viewing_history(self, user_id: str, data: Dict[str, Any]):
        """Create a viewing history entry."""
        data["userId"] = user_id
        data["viewedAt"] = data.get("viewedAt") or firestore.SERVER_TIMESTAMP
        doc_ref = self.db.collection("viewingHistory").document()
        doc_ref.set(data)
        data["id"] = doc_ref.id
        return data

    def update_viewing_history(self, entry_id: str, data: Dict[str, Any]):
        """Update a viewing history entry."""
        data["updatedAt"] = firestore.SERVER_TIMESTAMP
        doc_ref = self.db.collection("viewingHistory").document(entry_id)
        doc_ref.update(data)
        data["id"] = entry_id
        return data

    def delete_viewing_history(self, entry_id: str):
        """Delete a viewing history entry."""
        self.db.collection("viewingHistory").document(entry_id).delete()
        return {"message": "Entry removed", "entry_id": entry_id}

    # Gamification - User Stats (canonical users/{uid} document)
    def get_user_stats(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Get user's gamification stats from the canonical user document."""
        doc = self.db.collection("users").document(user_id).get()
        return doc.to_dict() if doc.exists else None

    def update_user_stats(self, user_id: str, stats: Dict[str, Any]):
        """Update user stats (XP, level, badges, etc.) in the canonical user document."""
        stats["updatedAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("users").document(user_id).set(stats, merge=True)
        return stats

    def add_xp(self, user_id: str, xp_amount: int, reason: str):
        """Atomically add XP to the canonical user document and recompute level."""
        user_ref = self.db.collection("users").document(user_id)

        @firestore.transactional
        def update_in_transaction(transaction, user_ref, xp_amount):
            snapshot = user_ref.get(transaction=transaction)
            current_data = snapshot.to_dict() or {"totalXp": 0, "currentLevel": 1}

            new_xp = current_data.get("totalXp", 0) + xp_amount
            new_level = calculate_level(new_xp)

            transaction.update(user_ref, {
                "totalXp": new_xp,
                "currentLevel": new_level,
                "levelTitle": title_for_level(new_level),
                "lastActivityDate": firestore.SERVER_TIMESTAMP,
                "updatedAt": firestore.SERVER_TIMESTAMP,
            })

            return new_xp, new_level

        transaction = self.db.transaction()
        return update_in_transaction(transaction, user_ref, xp_amount)

    # Streaks (canonical users/{uid} document)
    def get_user_streak(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Get user's streak data from the canonical user document."""
        doc = self.db.collection("users").document(user_id).get()
        if not doc.exists:
            return None
        data = doc.to_dict()
        return {
            "currentStreak": data.get("currentStreak", 0),
            "longestStreak": data.get("longestStreak", 0),
            "lastActivityDate": data.get("lastActivityDate"),
        }

    def update_streak(self, user_id: str, streak_data: Dict[str, Any]):
        """Update user's streak in the canonical user document."""
        streak_data["updatedAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("users").document(user_id).set(streak_data, merge=True)
        return streak_data
    
    # Content Cache (Redis-backed)
    async def get_cached_content(
        self,
        content_id: str,
        content_type: str,
    ) -> Optional[Dict[str, Any]]:
        """Get cached content from Redis (with graceful fallback)."""
        client = get_redis_client()
        if client is None:
            return None
        try:
            raw = await client.get(f"content_cache:{content_type}:{content_id}")
            if raw:
                return json.loads(raw)
        except Exception:
            pass
        return None

    async def cache_content(
        self,
        content_id: str,
        content_type: str,
        content: Dict[str, Any],
        ttl: int = 3600,
    ):
        """Cache content in Redis (with graceful fallback)."""
        client = get_redis_client()
        if client is None:
            return
        try:
            await client.setex(
                f"content_cache:{content_type}:{content_id}",
                ttl,
                json.dumps(content),
            )
        except Exception:
            pass


# ====================
# Gamification Helpers
# ====================

# XP curve: XP needed to reach level n = round(100 * n * 1.5).
# This mirrors the Flutter FirestoreUserService.xpForLevel and the
# server-authoritative /gamification/award-xp endpoint.
LEVEL_TITLES = [
    (1, "Beginner Watcher"),
    (5, "Cinema Explorer"),
    (10, "Movie Archivist"),
    (15, "Series Master"),
    (20, "Master Collector"),
    (25, "Cinema Legend"),
    (30, "Ultimate Collector"),
    (50, "Immortel du Cinéma"),
]


def title_for_level(level: int) -> str:
    """Return the title for the given level."""
    current = LEVEL_TITLES[0][1]
    for threshold, title in LEVEL_TITLES:
        if level >= threshold:
            current = title
    return current


def calculate_level(total_xp: int) -> int:
    """Calculate level based on total XP."""
    level = 1
    while round(100 * (level + 1) * 1.5) <= total_xp:
        level += 1
    return level


def xp_for_next_level(current_level: int) -> int:
    """Calculate XP needed to reach the next level."""
    return round(100 * (current_level + 1) * 1.5)


def xp_progress_in_level(total_xp: int, current_level: int) -> float:
    """Calculate XP progress percentage in current level."""
    xp_for_current = round(100 * current_level * 1.5)
    xp_for_next = round(100 * (current_level + 1) * 1.5)
    current_level_xp = total_xp - xp_for_current
    next_level_xp = xp_for_next - xp_for_current
    return min(1.0, current_level_xp / next_level_xp) if next_level_xp > 0 else 1.0


# ====================
# Global Service Instance
# ====================

_db_service = None

def get_db_service() -> FirestoreService:
    """Get Firestore service singleton"""
    global _db_service
    if _db_service is None:
        _db_service = FirestoreService()
    return _db_service
