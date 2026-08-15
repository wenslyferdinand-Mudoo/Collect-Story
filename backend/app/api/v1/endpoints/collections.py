"""
Collect Story - Collections Endpoints
User collection management
"""

import logging

from fastapi import APIRouter, Depends, HTTPException, Query, status
from typing import List, Optional
from pydantic import BaseModel

from app.core.security import get_current_user
from app.core.firebase import firestore, get_db_service

router = APIRouter()
logger = logging.getLogger(__name__)


class CollectionItemCreate(BaseModel):
    content_id: str
    content_type: str  # movie, tv, anime, manga
    title: str
    poster_url: Optional[str] = None
    posterPath: Optional[str] = None
    rating: Optional[int] = None
    memory_tags: Optional[List[str]] = []
    notes: Optional[str] = None


class CollectionItemUpdate(BaseModel):
    title: Optional[str] = None
    poster_url: Optional[str] = None
    posterPath: Optional[str] = None
    rating: Optional[int] = None
    memory_tags: Optional[List[str]] = None
    notes: Optional[str] = None
    isFavorite: Optional[bool] = None
    watchlist: Optional[bool] = None
    isRewatched: Optional[bool] = None
    rewatchCount: Optional[int] = None
    watchedDate: Optional[str] = None
    memoryTag: Optional[str] = None
    review: Optional[str] = None


@router.get("/")
async def get_my_collections(
    limit: int = Query(50, ge=1, le=200),
    cursor: Optional[str] = Query(None),
    current_user: dict = Depends(get_current_user),
):
    """Get a page of the user's collection, ordered by most recently added.

    Pass `cursor` (the `next_cursor` from a previous response) to fetch the
    following page. `has_more=false` and `next_cursor=null` mean the client
    has reached the end of the collection.
    """
    db = get_db_service()
    items, next_cursor, has_more = db.get_user_collections_page(
        current_user["id"], limit=limit, cursor=cursor,
    )
    return {
        "collections": items,
        "next_cursor": next_cursor,
        "has_more": has_more,
    }


@router.post("/items")
async def add_to_collection(
    item: CollectionItemCreate,
    current_user: dict = Depends(get_current_user)
):
    """Add an item to user's collection"""
    db = get_db_service()

    # Avoid creating duplicate collection entries for the same content.
    # Uses the full (unpaginated) collection so the check stays correct
    # regardless of collection size.
    existing = db.get_all_user_collections(current_user["id"])
    for entry in existing:
        if (entry.get("contentId") == item.content_id and
                entry.get("contentType") == item.content_type):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Item already exists in collection",
            )

    collection_data = {
        "contentId": item.content_id,
        "contentType": item.content_type,
        "title": item.title,
        "posterUrl": item.poster_url or item.posterPath,
        "rating": item.rating,
        "memoryTags": item.memory_tags,
        "notes": item.notes,
        "addedAt": firestore.SERVER_TIMESTAMP
    }

    result = db.create_collection(current_user["id"], collection_data)

    # Add XP for adding to collection
    from app.services.gamification_service import add_xp_for_collection
    await add_xp_for_collection(current_user["id"], item.content_type)

    return result


@router.get("/items/{item_id}")
async def get_collection_item(item_id: str, current_user: dict = Depends(get_current_user)):
    """Get a single collection item"""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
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
    current_user: dict = Depends(get_current_user)
):
    """Update an item in the user's collection"""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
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

    result = db.update_collection(item_id, updates)
    return result


@router.delete("/items/{item_id}")
async def remove_from_collection(item_id: str, current_user: dict = Depends(get_current_user)):
    """Remove item from collection"""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )
    return db.delete_collection(item_id)


@router.get("/stats")
async def get_collection_stats(current_user: dict = Depends(get_current_user)):
    """Get collection statistics"""
    db = get_db_service()
    collections = db.get_all_user_collections(current_user["id"])
    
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
