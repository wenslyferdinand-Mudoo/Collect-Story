"""
Collect Story - Collections Endpoints
User collection management
"""

from fastapi import APIRouter, Depends, HTTPException, status
from typing import List, Optional
from pydantic import BaseModel, Field

from app.core.security import get_current_firebase_user
from app.core.firebase import get_db_service
from app.services.authoritative_gamification import (
    award_verified_event,
    check_and_unlock_badges,
    MEMORY_TAG_XP,
    record_activity,
    REVIEW_XP,
)

router = APIRouter()


def _award_collection_metadata(
    user_id: str,
    item_id: str,
    notes: Optional[str],
    memory_tags,
    marker_data: dict,
    db,
):
    """Award one-time metadata bonuses from persisted collection state."""
    marker_updates = {}
    if notes and not marker_data.get("reviewXpAwarded", False):
        award_verified_event(
            user_id,
            "collection_review",
            item_id,
            REVIEW_XP,
            increment_field="totalReviews",
        )
        marker_updates["reviewXpAwarded"] = True
    has_memory_tag = bool(memory_tags)
    if has_memory_tag and not marker_data.get("memoryTagXpAwarded", False):
        award_verified_event(
            user_id,
            "collection_memory_tag",
            item_id,
            MEMORY_TAG_XP,
            increment_field="totalMemoryTags",
        )
        marker_updates["memoryTagXpAwarded"] = True
    if marker_updates:
        db.update_collection(user_id, item_id, marker_updates)
    return marker_updates


class CollectionItemCreate(BaseModel):
    content_id: str = Field(alias="contentId")
    content_type: str = Field(alias="contentType")  # movie, tv, anime, manga
    title: str
    poster_url: Optional[str] = Field(default=None, alias="posterPath")
    rating: Optional[int] = None
    memory_tags: Optional[List[str]] = Field(default=None, alias="memoryTag")
    notes: Optional[str] = Field(default=None, alias="review")

    class Config:
        allow_population_by_field_name = True


class CollectionItemUpdate(BaseModel):
    title: Optional[str] = None
    poster_url: Optional[str] = Field(default=None, alias="posterPath")
    rating: Optional[int] = None
    memory_tags: Optional[List[str]] = Field(default=None, alias="memoryTags")
    notes: Optional[str] = Field(default=None, alias="review")
    isFavorite: Optional[bool] = None
    watchlist: Optional[bool] = None
    isRewatched: Optional[bool] = None
    rewatchCount: Optional[int] = None
    watchedDate: Optional[str] = None
    memoryTag: Optional[str] = None
    review: Optional[str] = None

    class Config:
        allow_population_by_field_name = True


@router.get("/")
async def get_my_collections(current_user: dict = Depends(get_current_firebase_user)):
    """Get all user's collections"""
    db = get_db_service()
    collections = db.get_user_collections(current_user["id"])
    return {"collections": collections}


@router.post("/items")
async def add_to_collection(
    item: CollectionItemCreate,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Add an item to user's collection"""
    db = get_db_service()

    # Avoid creating duplicate collection entries for the same content.
    existing = db.get_user_collections(current_user["id"])
    for entry in existing:
        if (entry.get("contentId") == item.content_id and
                entry.get("contentType") == item.content_type):
            # A retry after a partial response must not award XP twice.
            # The stable Firestore item ID is the XP idempotency key.
            from app.core.config import settings
            event = award_verified_event(
                current_user["id"], "collection_item", str(entry["id"]),
                max(1, int(settings.XP_BASE_MULTIPLIER)),
                str(entry.get("contentType", item.content_type)),
            )
            metadata_markers = _award_collection_metadata(
                current_user["id"],
                str(entry["id"]),
                entry.get("notes"),
                entry.get("memoryTags"),
                entry,
                db,
            )
            record_activity(current_user["id"])
            badges = check_and_unlock_badges(current_user["id"])
            return {
                **entry,
                **metadata_markers,
                "gamification": event,
                "new_badges": badges,
            }

    collection_data = {
        "contentId": item.content_id,
        "contentType": item.content_type,
        "title": item.title,
        "posterUrl": item.poster_url or item.posterPath,
        "rating": item.rating,
        "memoryTags": item.memory_tags,
        "notes": item.notes,
        "addedAt": "__server_timestamp__"
    }

    result = db.create_collection(current_user["id"], collection_data)

    # XP and per-type counters are calculated and committed by the trusted
    # backend transaction. The client never submits an XP amount.
    from app.core.config import settings
    event = award_verified_event(
        current_user["id"], "collection_item", str(result["id"]),
        max(1, int(settings.XP_BASE_MULTIPLIER)), item.content_type,
    )
    metadata_markers = _award_collection_metadata(
        current_user["id"],
        str(result["id"]),
        item.notes,
        item.memory_tags,
        result,
        db,
    )
    record_activity(current_user["id"])
    badges = check_and_unlock_badges(current_user["id"])
    return {
        **result,
        **metadata_markers,
        "gamification": event,
        "new_badges": badges,
    }


@router.get("/items/{item_id}")
async def get_collection_item(
    item_id: str,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get a single collection item"""
    db = get_db_service()
    existing = db.get_collection_by_id(current_user["id"], item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )
    return existing


@router.put("/items/{item_id}")
async def update_collection_item(
    item_id: str,
    item: CollectionItemUpdate,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Update an item in the user's collection"""
    db = get_db_service()
    existing = db.get_collection_by_id(current_user["id"], item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )

    updates = item.dict(exclude_unset=True)
    if not updates:
        return existing

    # Normalize frontend fields that differ from the stored schema
    if "memoryTag" in updates and "memory_tags" not in updates:
        tag = updates.pop("memoryTag")
        updates["memoryTags"] = [tag] if tag else []
    if "review" in updates and "notes" not in updates:
        updates["notes"] = updates.pop("review")
    if "posterPath" in updates and "poster_url" not in updates:
        updates["posterUrl"] = updates.pop("posterPath")
    if "watchedDate" in updates:
        updates["watchedDate"] = updates["watchedDate"]

    result = db.update_collection(current_user["id"], item_id, updates)
    merged_data = {**existing, **updates}
    metadata_markers = _award_collection_metadata(
        current_user["id"],
        item_id,
        merged_data.get("notes"),
        merged_data.get("memoryTags"),
        merged_data,
        db,
    )
    record_activity(current_user["id"])
    badges = check_and_unlock_badges(current_user["id"])
    return {**result, **metadata_markers, "new_badges": badges}


@router.delete("/items/{item_id}")
async def remove_from_collection(
    item_id: str,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Remove item from collection"""
    db = get_db_service()
    existing = db.get_collection_by_id(current_user["id"], item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )
    return db.delete_collection(current_user["id"], item_id)


@router.get("/stats")
async def get_collection_stats(current_user: dict = Depends(get_current_firebase_user)):
    """Get collection statistics"""
    db = get_db_service()

    # Calculate stats
    collections = db.get_user_collections(current_user["id"])

    stats = {
        "total_items": len(collections),
        "by_type": {},
        "average_rating": 0,
        "favorite_genres": []
    }

    total_rating = 0
    rating_count = 0

    for item in collections:
        content_type = item.get("contentType", "unknown")
        stats["by_type"][content_type] = stats["by_type"].get(content_type, 0) + 1

        if item.get("rating"):
            total_rating += item["rating"]
            rating_count += 1

    if rating_count > 0:
        stats["average_rating"] = round(total_rating / rating_count, 1)

    return stats
