"""
Collect Story - Users Endpoints
User management and profile operations
"""

from datetime import datetime, timezone
import json
import math
import logging
from typing import Any, Dict, Optional
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError
from starlette.concurrency import run_in_threadpool

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from firebase_admin import auth as firebase_auth

from app.core.security import get_current_user, get_current_firebase_user
from app.core.account_deletion import begin_account_deletion, complete_account_deletion
from app.core.firebase import get_db_service, get_firestore_client, initialize_firebase
from app.schemas.account import AccountDeletionResponse, MessageResponse

router = APIRouter()
logger = logging.getLogger(__name__)


@router.get("/me")
async def get_my_profile(current_user: dict = Depends(get_current_user)):
    """Get current user's profile"""
    db = await run_in_threadpool(get_db_service)
    user_data = await run_in_threadpool(db.get_user_doc, current_user["id"])

    if not user_data:
        # Create user doc if it doesn't exist
        user_data = await run_in_threadpool(db.create_user_doc, current_user["id"], {
            "id": current_user["id"],
            "email": current_user.get("email"),
            "createdAt": "__server_timestamp__"
        })

    return user_data


@router.patch("/me", response_model=MessageResponse)
async def update_my_profile(
    request: Request,
    display_name: Optional[str] = Query(default=None, min_length=1, max_length=256),
    preferences: Optional[dict] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update only user-editable profile fields; authoritative state stays server-owned."""
    update_data: Dict[str, Any] = {}

    # A misspelled/misplaced preference must not be silently reported as saved.
    if (set(request.query_params) - {"display_name"}
            or len(request.query_params.getlist("display_name")) > 1):
        raise HTTPException(status_code=422, detail="Only display_name may be sent as a query parameter")

    if display_name is not None:
        normalized_name = " ".join(display_name.split())
        if not 2 <= len(normalized_name) <= 256:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="display_name must contain between 2 and 256 characters",
            )
        update_data["displayName"] = normalized_name

    if preferences is not None:
        if not isinstance(preferences, dict):
            raise HTTPException(status_code=422, detail="preferences must be an object")
        unknown_keys = set(preferences) - {"timezone"}
        if unknown_keys:
            raise HTTPException(
                status_code=422,
                detail="Unsupported profile preference(s)",
            )
        timezone_name = preferences.get("timezone")
        if not isinstance(timezone_name, str) or not 1 <= len(timezone_name) <= 64:
            raise HTTPException(status_code=422, detail="preferences.timezone must be a string of 1 to 64 characters")
        try:
            ZoneInfo(timezone_name)
        except (ZoneInfoNotFoundError, ValueError):
            raise HTTPException(status_code=422, detail="preferences.timezone must be a valid IANA timezone")
        if len(json.dumps(preferences, separators=(",", ":"), ensure_ascii=False).encode("utf-8")) > 4096:
            raise HTTPException(status_code=422, detail="preferences exceeds the 4096-byte limit")
        update_data["preferences"] = preferences

    if not update_data:
        raise HTTPException(status_code=422, detail="No editable profile fields supplied")
    db = await run_in_threadpool(get_db_service)
    await run_in_threadpool(db.update_user_doc, current_user["id"], update_data)

    return {"message": "Profile updated successfully"}


@router.get("/{user_id}")
async def get_user_profile(user_id: str, current_user: dict = Depends(get_current_user)):
    """Read the legacy profile view for the authenticated owner only.

    Firestore is owner-only and there is no server-verified public-profile
    consent contract. Deny before fetching to avoid account enumeration.
    """
    if user_id != current_user.get("id"):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")
    db = await run_in_threadpool(get_db_service)
    user_data = await run_in_threadpool(db.get_user_doc, user_id)

    if not user_data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )

    # Preserve the legacy owner view without returning account email or secrets.
    return {
        "id": user_data.get("id"),
        "displayName": user_data.get("displayName"),
        "photoUrl": user_data.get("photoUrl"),
        "stats": user_data.get("publicStats", {}),
    }


@router.delete("/me", response_model=AccountDeletionResponse)
def delete_my_account(current_user: dict = Depends(get_current_firebase_user)):
    """Delete all user-owned Firestore data, then the Firebase Auth account.

    Firestore cleanup is retryable. Auth deletion is deliberately last so a
    failed cleanup never leaves an authenticated account without its data.
    """
    firebase_claims = current_user.get("firebase_user") or {}
    auth_time = firebase_claims.get("auth_time")
    if type(auth_time) not in (int, float) or not math.isfinite(auth_time):
        raise HTTPException(status_code=401, detail="requires-recent-login")
    age_seconds = datetime.now(timezone.utc).timestamp() - auth_time
    if not 0 <= age_seconds <= 300:
        raise HTTPException(status_code=401, detail="requires-recent-login")

    uid = current_user["id"]
    db = get_firestore_client()
    try:
        # Establish the barrier before deleting anything, including the profile.
        begin_account_deletion(db, uid)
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

    try:
        complete_account_deletion(db, uid)
    except Exception:
        # Auth and content are gone. Keep the pending write lock fail closed;
        # flag reconciliation for the operator without exposing user details.
        logger.error("Account deletion lock finalization unavailable")
        raise HTTPException(status_code=503, detail="Account removed; cleanup confirmation pending.") from None
    return {"deleted": True}
