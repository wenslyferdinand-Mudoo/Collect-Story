"""
Collect Story - Firebase Admin SDK Integration
Server-side Firebase operations with Admin SDK
"""

import json
import os
from functools import lru_cache
from typing import Optional, Dict, Any

import firebase_admin
from firebase_admin import credentials, auth, firestore, exceptions as firebase_exceptions
from fastapi import HTTPException, status

from app.core.config import settings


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


def get_firestore_client():
    """Get Firestore client"""
    initialize_firebase()
    return firestore.client()


# ====================
# Authentication
# ====================

async def verify_firebase_token(token: str) -> Optional[Dict[str, Any]]:
    """Verify Firebase ID token"""
    try:
        initialize_firebase()
        decoded_token = auth.verify_id_token(token)
        return decoded_token
    except firebase_exceptions.InvalidIdTokenError:
        return None
    except firebase_exceptions.ExpiredIdTokenError:
        return None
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
    def get_user_collections(self, user_id: str, limit: int = 50) -> list:
        """Get user's collections"""
        docs = self.db.collection("collections").where("userId", "==", user_id).limit(limit).stream()
        return [{"id": doc.id, **doc.to_dict()} for doc in docs]

    def create_collection(
        self,
        user_id: str,
        collection_data: Dict[str, Any],
        document_id: Optional[str] = None,
    ):
        """Create or idempotently address a collection document."""
        collection_data["userId"] = user_id
        collection_data["createdAt"] = firestore.SERVER_TIMESTAMP
        collection_ref = self.db.collection("collections")
        doc_ref = (
            collection_ref.document(document_id)
            if document_id
            else collection_ref.document()
        )
        doc_ref.set(collection_data)
        collection_data["id"] = doc_ref.id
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
        docs = (
            query.orderBy("viewedAt", direction=firestore.Query.DESCENDING)
            .limit(limit)
            .stream()
        )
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

    # Gamification - User Stats
    def get_user_stats(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Get user's gamification stats"""
        doc = self.db.collection("userStats").document(user_id).get()
        return doc.to_dict() if doc.exists else None

    def update_user_stats(self, user_id: str, stats: Dict[str, Any]):
        """Update user stats (XP, level, etc.)"""
        stats["updatedAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("userStats").document(user_id).set(stats, merge=True)
        return stats

    def add_xp(self, user_id: str, xp_amount: int, reason: str):
        """Add XP to user"""
        stats_ref = self.db.collection("userStats").document(user_id)

        @firestore.transactional
        def update_in_transaction(transaction, stats_ref, xp_amount):
            snapshot = stats_ref.get(transaction=transaction)
            current_stats = snapshot.to_dict() or {"totalXp": 0, "currentLevel": 1}

            new_xp = current_stats.get("totalXp", 0) + xp_amount
            new_level = calculate_level(new_xp)

            transaction.update(stats_ref, {
                "totalXp": new_xp,
                "currentLevel": new_level,
                "updatedAt": firestore.SERVER_TIMESTAMP
            })

            return new_xp, new_level

        transaction = self.db.transaction()
        return update_in_transaction(transaction, stats_ref, xp_amount)

    # Streaks
    def get_user_streak(self, user_id: str) -> Optional[Dict[str, Any]]:
        """Get user's streak data"""
        doc = self.db.collection("streaks").document(user_id).get()
        return doc.to_dict() if doc.exists else None

    def update_streak(self, user_id: str, streak_data: Dict[str, Any]):
        """Update user's streak"""
        streak_data["updatedAt"] = firestore.SERVER_TIMESTAMP
        self.db.collection("streaks").document(user_id).set(streak_data, merge=True)
        return streak_data

    # Content Cache
    def get_cached_content(self, content_id: str, content_type: str) -> Optional[Dict[str, Any]]:
        """Get cached content from Firestore"""
        cache_key = f"{content_type}_{content_id}"
        doc = self.db.collection("contentCache").document(cache_key).get()
        if doc.exists:
            data = doc.to_dict()
            # Check if cache is still valid
            cached_at = data.get("cachedAt")
            ttl = data.get("ttl", 3600)
            if cached_at and (firestore.SERVER_TIMESTAMP - cached_at).seconds < ttl:
                return data.get("content")
        return None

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
# Gamification Helpers
# ====================

def calculate_level(total_xp: int) -> int:
    """Calculate level based on total XP"""
    # Level formula: XP needed = level^2 * 100
    import math
    return max(1, int(math.sqrt(total_xp / 100)))


def xp_for_next_level(current_level: int) -> int:
    """Calculate XP needed for next level"""
    return (current_level + 1) ** 2 * 100


def xp_progress_in_level(total_xp: int, current_level: int) -> float:
    """Calculate XP progress percentage in current level"""
    xp_for_current = (current_level ** 2) * 100
    xp_for_next = ((current_level + 1) ** 2) * 100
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
