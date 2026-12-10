"""
Collect Story - Collections Endpoints
User collection management with provider-verified content.
"""

from hashlib import sha256
from typing import List, Literal, Optional

import httpx
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field

from app.core.security import get_current_user
from app.core.firebase import get_db_service
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService

router = APIRouter()
tmdb_service = TmdbService()
anilist_service = AniListService()


class CollectionItemCreate(BaseModel):
    content_id: int = Field(..., gt=0)
    content_type: Literal["movie", "tv", "series", "anime", "manga"]
    # Client metadata is accepted for compatibility but canonical metadata is
    # always reloaded from TMDb or AniList before persistence.
    title: Optional[str] = None
    poster_url: Optional[str] = None
    posterPath: Optional[str] = None
    rating: Optional[int] = Field(default=None, ge=0, le=10)
    memory_tags: List[str] = Field(default_factory=list, max_length=10)
    notes: Optional[str] = Field(default=None, max_length=5000)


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


async def _verify_content(content_id: int, content_type: str) -> dict:
    """Fetch canonical content details; never award XP for client-invented IDs."""
    try:
        if content_type == "movie":
            details = await tmdb_service.get_movie_details(content_id)
            title = details.get("title")
            poster = TmdbService.get_image_url(details.get("poster_path"))
        elif content_type in {"tv", "series"}:
            details = await tmdb_service.get_tv_details(content_id)
            title = details.get("name")
            poster = TmdbService.get_image_url(details.get("poster_path"))
        elif content_type == "anime":
            details = await anilist_service.get_anime_details(content_id)
            title = details.get("title")
            poster = details.get("poster_path")
        else:
            details = await anilist_service.get_manga_details(content_id)
            title = details.get("title")
            poster = details.get("poster_path")
    except ValueError as error:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Content not found in its trusted provider",
        ) from error
    except httpx.HTTPStatusError as error:
        if error.response.status_code == 404:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Content not found in its trusted provider",
            ) from error
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Content provider is temporarily unavailable",
        ) from error
    except Exception as error:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Content could not be verified right now",
        ) from error

    if not title:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="Provider returned content without a canonical title",
        )
    return {"title": title, "posterUrl": poster}


@router.get("/")
async def get_my_collections(current_user: dict = Depends(get_current_user)):
    """Get all user's collections."""
    db = get_db_service()
    collections = db.get_user_collections(current_user["id"])
    return {"collections": collections}


@router.post("/items")
async def add_to_collection(
    item: CollectionItemCreate,
    current_user: dict = Depends(get_current_user),
):
    """Add a provider-verified item and award its progression exactly once."""
    db = get_db_service()
    content_id = str(item.content_id)
    verified = await _verify_content(item.content_id, item.content_type)

    from app.services.gamification_service import add_xp_for_collection

    existing = db.get_user_collections(current_user["id"])
    for entry in existing:
        if (
            entry.get("contentId") == content_id
            and entry.get("contentType") == item.content_type
        ):
            entry_id = entry.get("id")
            if not entry_id:
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail="Existing collection item has no document ID",
                )
            await add_xp_for_collection(
                current_user["id"],
                entry_id,
                item.content_type,
                has_review=bool(
                    isinstance(entry.get("notes"), str)
                    and entry.get("notes", "").strip()
                ),
                has_memory_tag=bool(entry.get("memoryTags")),
            )
            return entry

    collection_data = {
        "contentId": content_id,
        "contentType": item.content_type,
        "title": verified["title"],
        "posterUrl": verified["posterUrl"],
        "rating": item.rating,
        "memoryTags": [tag.strip() for tag in item.memory_tags if tag.strip()],
        "notes": item.notes.strip() if item.notes else None,
        "addedAt": "__server_timestamp__",
    }

    deterministic_id = sha256(
        f"{current_user['id']}:{item.content_type}:{content_id}".encode("utf-8")
    ).hexdigest()
    result = db.create_collection(
        current_user["id"],
        collection_data,
        document_id=deterministic_id,
    )
    await add_xp_for_collection(
        current_user["id"],
        result["id"],
        item.content_type,
        has_review=bool(collection_data["notes"]),
        has_memory_tag=bool(collection_data["memoryTags"]),
    )
    return result


@router.get("/items/{item_id}")
async def get_collection_item(item_id: str, current_user: dict = Depends(get_current_user)):
    """Get a single collection item."""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found",
        )
    return existing


@router.put("/items/{item_id}")
async def update_collection_item(
    item_id: str,
    item: CollectionItemUpdate,
    current_user: dict = Depends(get_current_user),
):
    """Update an item in the user's collection."""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found",
        )

    updates = item.dict(exclude_unset=True)
    if not updates:
        return existing

    if "memoryTag" in updates and "memory_tags" not in updates:
        tag = updates.pop("memoryTag")
        updates["memoryTags"] = [tag] if tag else []
    if "review" in updates and "notes" not in updates:
        updates["notes"] = updates.pop("review")
    if "posterPath" in updates and "poster_url" not in updates:
        updates["posterUrl"] = updates.pop("posterPath")

    result = db.update_collection(item_id, updates)
    return result


@router.delete("/items/{item_id}")
async def remove_from_collection(item_id: str, current_user: dict = Depends(get_current_user)):
    """Remove item from collection."""
    db = get_db_service()
    existing = db.get_collection_by_id(item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found",
        )
    return db.delete_collection(item_id)


@router.get("/stats")
async def get_collection_stats(current_user: dict = Depends(get_current_user)):
    """Get collection statistics."""
    db = get_db_service()
    collections = db.get_user_collections(current_user["id"])

    stats = {
        "total_items": len(collections),
        "by_type": {},
        "average_rating": 0,
        "favorite_genres": [],
    }

    total_rating = 0
    rating_count = 0
    for collection_item in collections:
        content_type = collection_item.get("contentType", "unknown")
        stats["by_type"][content_type] = stats["by_type"].get(content_type, 0) + 1
        if collection_item.get("rating") is not None:
            total_rating += collection_item["rating"]
            rating_count += 1

    if rating_count:
        stats["average_rating"] = round(total_rating / rating_count, 1)

    return stats
