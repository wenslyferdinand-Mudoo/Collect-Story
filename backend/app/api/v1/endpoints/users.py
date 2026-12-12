"""
Collect Story - Users Endpoints
User management and profile operations
"""

from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from firebase_admin import auth as firebase_auth

from app.core.security import get_current_user, get_current_firebase_user
from app.core.firebase import get_db_service, get_firestore_client, initialize_firebase

router = APIRouter()


@router.get("/me")
async def get_my_profile(current_user: dict = Depends(get_current_user)):
    """Get current user's profile"""
    db = get_db_service()
    user_data = db.get_user_doc(current_user["id"])

    if not user_data:
        # Create user doc if it doesn't exist
        user_data = db.create_user_doc(current_user["id"], {
            "id": current_user["id"],
            "email": current_user.get("email"),
            "createdAt": "__server_timestamp__"
        })

    return user_data


@router.patch("/me")
async def update_my_profile(
    display_name: Optional[str] = None,
    preferences: Optional[dict] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update current user's profile"""
    db = get_db_service()

    update_data = {}
    if display_name is not None:
        update_data["displayName"] = display_name
    if preferences is not None:
        update_data["preferences"] = preferences

    db.update_user_doc(current_user["id"], update_data)

    return {"message": "Profile updated successfully"}


@router.get("/{user_id}")
async def get_user_profile(user_id: str, current_user: dict = Depends(get_current_user)):
    """Get public profile of another user"""
    db = get_db_service()
    user_data = db.get_user_doc(user_id)

    if not user_data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    # Return only public fields
    return {
        "id": user_data.get("id"),
        "displayName": user_data.get("displayName"),
        "photoUrl": user_data.get("photoUrl"),
        "stats": user_data.get("publicStats", {}),
    }



@router.delete("/me")
async def delete_my_account(current_user: dict = Depends(get_current_firebase_user)):
    """Delete all user-owned Firestore data, then the Firebase Auth account.

    Firestore cleanup is retryable. Auth deletion is deliberately last so a
    failed cleanup never leaves an authenticated account without its data.
    """
    firebase_claims = current_user.get("firebase_user") or {}
    auth_time = firebase_claims.get("auth_time")
    if not isinstance(auth_time, (int, float)):
        raise HTTPException(status_code=401, detail="requires-recent-login")
    age_seconds = datetime.now(timezone.utc).timestamp() - auth_time
    if age_seconds > 300:
        raise HTTPException(status_code=401, detail="requires-recent-login")

    uid = current_user["id"]
    db = get_firestore_client()
    try:
        # Includes collection, integrations/anilist and xpHistory recursively.
        db.recursive_delete(db.collection("users").document(uid))
        db.recursive_delete(db.collection("userStats").document(uid))
        db.recursive_delete(db.collection("streaks").document(uid))
        db.recursive_delete(db.collection("userQuizResults").document(uid))

        for collection_name in ("collections", "viewingHistory"):
            owned_docs = db.collection(collection_name).where("userId", "==", uid).stream()
            for document in owned_docs:
                db.recursive_delete(document.reference)
    except Exception as exc:
        # Do not delete Auth when any Firestore cleanup step failed.
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Account data cleanup failed; retry the request.",
        ) from exc

    try:
        initialize_firebase()
        firebase_auth.delete_user(uid)
    except firebase_auth.UserNotFoundError:
        # A retry after a successful Auth deletion is idempotent.
        pass
    except Exception as exc:
        # All user data is already deleted; a valid ID token can retry Auth.
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="User data deleted but Firebase Auth deletion failed; retry the request.",
        ) from exc

    return {"deleted": True}
