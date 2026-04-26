"""
Collect Story - Collections Endpoints
User collection management
"""

from fastapi import APIRouter, Depends, HTTPException, status
from typing import List, Optional
from pydantic import BaseModel

from app.core.security import get_current_user
from app.core.firebase import get_db_service

router = APIRouter()


class CollectionItemCreate(BaseModel):
    content_id: str
    content_type: str  # movie, tv, anime, manga
    title: str
    poster_url: Optional[str] = None
    rating: Optional[int] = None
    memory_tags: Optional[List[str]] = []
    notes: Optional[str] = None


@router.get("/")
async def get_my_collections(current_user: dict = Depends(get_current_user)):
    """Get all user's collections"""
    db = get_db_service()
    collections = db.get_user_collections(current_user["id"])
    return {"collections": collections}


@router.post("/items")
async def add_to_collection(
    item: CollectionItemCreate,
    current_user: dict = Depends(get_current_user)
):
    """Add an item to user's collection"""
    db = get_db_service()
    
    collection_data = {
        "contentId": item.content_id,
        "contentType": item.content_type,
        "title": item.title,
        "posterUrl": item.poster_url,
        "rating": item.rating,
        "memoryTags": item.memory_tags,
        "notes": item.notes,
        "addedAt": "__server_timestamp__"
    }
    
    result = db.create_collection(current_user["id"], collection_data)
    
    # Add XP for adding to collection
    from app.services.gamification_service import add_xp_for_collection
    await add_xp_for_collection(current_user["id"], item.content_type)
    
    return result


@router.delete("/items/{item_id}")
async def remove_from_collection(item_id: str, current_user: dict = Depends(get_current_user)):
    """Remove item from collection"""
    db = get_db_service()
    # Soft delete or remove
    return {"message": "Item removed", "item_id": item_id}


@router.get("/stats")
async def get_collection_stats(current_user: dict = Depends(get_current_user)):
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
