"""
Collect Story - Collections Endpoints
User collection management
"""

from fastapi import APIRouter, Depends, HTTPException, Query, status
from typing import Any, List, Optional, Literal
import logging
import httpx
from pydantic import BaseModel, Field, field_validator
from starlette.concurrency import run_in_threadpool

from app.core.security import get_current_firebase_user
from app.core.firebase import get_db_service
from app.api.v1.endpoints.content import tmdb_service, anilist_service
from app.services.authoritative_gamification import (
    award_verified_event,
    check_and_unlock_badges,
    record_activity,
    ProfileReconciliationConflict,

)

router = APIRouter()
logger = logging.getLogger(__name__)

# The live Flutter collection computes metrics from its own confirmed snapshot.
# This legacy aggregate endpoint must never read an unbounded collection or
# return the first N items disguised as a total. Large libraries can use the
# paginated collection endpoint until a dedicated aggregate design is approved.
COLLECTION_STATS_MAX_ITEMS = 2000


def _award_collection_progression(user_id: str, item_id: str, saved: dict) -> dict:
    """Apply the server contract to persisted watched items only.

    The transaction in award_verified_event re-checks the latest item, identity
    and metadata, including on retries or a concurrent state change.
    """
    if saved.get("watchlist") is not False or saved.get("deleted") is True:
        return {"gamification": None, "new_badges": []}

    event = award_verified_event(
        user_id, "collection_item", item_id, 0, require_watched_collection=True,
    )
    if event is None:
        return {"gamification": None, "new_badges": []}

    markers = {}
    for field, source, marker in (
        ("review", "collection_review", "reviewXpAwarded"),
        ("memoryTag", "collection_memory_tag", "memoryTagXpAwarded"),
    ):
        if saved.get(field):
            bonus = award_verified_event(
                user_id, source, item_id, 0, require_watched_collection=True,
            )
            if bonus is not None:
                markers[marker] = True

    record_activity(user_id)
    return {
        **markers,
        "gamification": event,
        "new_badges": check_and_unlock_badges(user_id),
    }


def _award_pending_rewatch(user_id: str, item_id: str, saved: dict) -> dict:
    """Reward only a backend-recorded eligible increment, not a client count."""
    index = saved.get("rewatchPendingIndex")
    if type(index) is not int or index < 1 or index > 10000:
        return {}
    event = award_verified_event(
        user_id, "collection_rewatch", f"{item_id}:{index}", 0,
        require_watched_collection=True, collection_item_id=item_id, rewatch_index=index,
    )
    return {f"rewatch{index}XpAwarded": True} if event is not None else {}


def _saved_item_progression(user_id: str, item_id: str, saved: dict) -> dict:
    """A confirmed collection mutation is distinct from its secondary rewards."""
    markers = {}
    progression = {"gamification": None, "new_badges": []}
    progression_status = "confirmed"
    try:
        markers = _award_pending_rewatch(user_id, item_id, saved)
        progression = _award_collection_progression(user_id, item_id, saved)
    except ProfileReconciliationConflict:
        progression_status = "reconciliation_required"
        logger.warning("collection_progression_reconciliation_required")
    except HTTPException as exc:
        if exc.status_code != 503:
            raise
        progression_status = "retry_pending"
        logger.warning("collection_progression_retry_pending")

    result = {**saved, **markers, **progression, "progression_status": progression_status}
    pending = saved.get("rewatchPendingIndex")
    if type(pending) is int and markers.get(f"rewatch{pending}XpAwarded") is True:
        # The reward transaction cleared this marker: do not return a stale
        # pending index in the mutation response.
        result.pop("rewatchPendingIndex", None)
    elif pending is not None and progression_status == "confirmed":
        # A stale eligibility snapshot is not proof the pending reward finished.
        result["progression_status"] = "retry_pending"
    return result


def _validate_tags(value):
    if value is None:
        return value
    if len(value) > 20:
        raise ValueError("at most 20 tags are allowed")
    if any(not isinstance(tag, str) or not 1 <= len(tag.strip()) <= 40 for tag in value):
        raise ValueError("each tag must contain 1 to 40 characters")
    return [tag.strip() for tag in value]


class CollectionItemCreate(BaseModel):
    content_id: str = Field(alias="contentId", min_length=1, max_length=128)
    content_type: Literal["movie", "tv", "anime", "manga", "comic"] = Field(alias="contentType")
    title: str = Field(min_length=1, max_length=200)
    poster_url: Optional[str] = Field(default=None, alias="posterPath", max_length=2048)
    rating: Optional[str] = Field(default=None, max_length=40)
    memory_tags: Optional[List[str]] = Field(default=None, alias="memoryTag", max_length=20)
    notes: Optional[str] = Field(default=None, alias="review", max_length=5000)
    isFavorite: bool = False
    watchlist: bool = False
    isRewatched: bool = False
    rewatchCount: int = Field(default=0, ge=0, le=10000)
    watchedDate: Optional[str] = Field(default=None, max_length=64)
    recommendations: List[str] = Field(default_factory=list, max_length=20)

    @field_validator("memory_tags", "recommendations")
    @classmethod
    def validate_tags(cls, value):
        return _validate_tags(value)

    @field_validator("memory_tags", mode="before")
    @classmethod
    def accept_canonical_memory_tag(cls, value):
        # Flutter serializes memoryTag as a single string. Keep the older
        # list-shaped input compatible and continue storing one canonical tag.
        if isinstance(value, str):
            return [value] if value.strip() else []
        return value

    class Config:
        allow_population_by_field_name = True
        populate_by_name = True


class CollectionItemUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    poster_url: Optional[str] = Field(default=None, max_length=2048)
    posterPath: Optional[str] = Field(default=None, max_length=2048)
    rating: Optional[str] = Field(default=None, max_length=40)
    memory_tags: Optional[List[str]] = Field(default=None, max_length=20)
    notes: Optional[str] = Field(default=None, max_length=5000)
    isFavorite: Optional[bool] = None
    watchlist: Optional[bool] = None
    isRewatched: Optional[bool] = None
    rewatchCount: Optional[int] = Field(default=None, ge=0, le=10000)
    watchedDate: Optional[str] = Field(default=None, max_length=64)
    memoryTag: Optional[str] = Field(default=None, max_length=40)
    review: Optional[str] = Field(default=None, max_length=5000)
    recommendations: Optional[List[str]] = Field(default=None, max_length=20)

    @field_validator("memory_tags", "recommendations")
    @classmethod
    def validate_tags(cls, value):
        return _validate_tags(value)

    class Config:
        allow_population_by_field_name = True


@router.get("/")
async def get_my_collections(
    limit: int = Query(default=50, ge=1, le=100),
    start_after: Optional[str] = Query(default=None, min_length=1, max_length=180),
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get a stable cursor page from the user's canonical collection."""
    db = await run_in_threadpool(get_db_service)
    try:
        return await run_in_threadpool(
            db.get_user_collections, current_user["id"], limit=limit, start_after=start_after,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


def _verified_catalog_entry(content, content_id: str) -> bool:
    return (isinstance(content, dict) and str(content.get("id")) == content_id
            and content.get("isCatalogFallback") is not True
            and content.get("is_catalog_fallback") is not True)


async def _verify_content_exists(content_type: str, content_id: str, db) -> dict:
    """Verify a canonical catalog ID with a trusted cache or provider."""
    if (not content_id.isascii() or not content_id.isdecimal()
            or content_id.startswith("0")):
        raise HTTPException(status_code=422, detail="Invalid contentId")
    try:
        numeric_id = int(content_id)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="Invalid contentId") from exc
    if not 1 <= numeric_id <= 2**63 - 1:
        raise HTTPException(status_code=422, detail="Invalid contentId")
    try:
        cached = await run_in_threadpool(db.get_cached_content, content_id, content_type)
    except Exception as exc:
        # A storage outage cannot be turned into an external API request
        # or a collection write. A malformed entry itself is a cache miss.
        raise HTTPException(status_code=503, detail="Content catalog verification unavailable") from exc
    if _verified_catalog_entry(cached, content_id):
        return cached
    try:
        if content_type == "movie":
            content = await tmdb_service.get_movie_details(numeric_id)
        elif content_type == "tv":
            content = await tmdb_service.get_tv_details(numeric_id)
        elif content_type == "anime":
            content = await anilist_service.get_anime_details(numeric_id)
        elif content_type == "manga":
            content = await anilist_service.get_manga_details(numeric_id)
        else:
            # Comics have no verified external provider integration yet.
            # Only accept an existing trusted catalog cache entry.
            raise HTTPException(status_code=422, detail="Comic is not present in the verified catalog cache")
        if not _verified_catalog_entry(content, content_id):
            raise HTTPException(status_code=422, detail="Content not found in the verified catalog")
        await run_in_threadpool(db.cache_content, content_id, content_type, content)
        return content
    except HTTPException:
        raise
    except ValueError as exc:
        raise HTTPException(status_code=422, detail="Content not found in the verified catalog") from exc
    except httpx.HTTPStatusError as exc:
        if exc.response.status_code == 404:
            raise HTTPException(status_code=422, detail="Content not found in the verified catalog") from exc
        raise HTTPException(status_code=503, detail="Content catalog verification unavailable") from exc
    except Exception as exc:
        raise HTTPException(status_code=503, detail="Content catalog verification unavailable") from exc


@router.post("/items")
async def add_to_collection(
    item: CollectionItemCreate,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Add an item to user's collection"""
    db = await run_in_threadpool(get_db_service)
    # Reject unknown IDs before any document, XP, counter, streak or badge write.
    await _verify_content_exists(item.content_type, item.content_id, db)
    item_id = f"{item.content_type}_{item.content_id}"
    existing = await run_in_threadpool(db.get_collection_by_id, current_user["id"], item_id)
    if existing:
        if existing.get("contentType") != item.content_type or existing.get("contentId") != item.content_id:
            raise HTTPException(status_code=409, detail="Collection identity conflict")
        # A retry may repair a missing reward, but never applies metadata or a
        # requested watch state that was not persisted. Use PUT to change state.
        return await run_in_threadpool(_saved_item_progression, current_user["id"], item_id, existing)

    collection_data = {
        "contentId": item.content_id,
        "contentType": item.content_type,
        "title": item.title,
        "posterPath": item.poster_url,
        "rating": item.rating,
        "memoryTag": (item.memory_tags or [None])[0],
        "review": item.notes,
        "isFavorite": item.isFavorite,
        "watchlist": item.watchlist,
        "isRewatched": item.isRewatched,
        "rewatchCount": item.rewatchCount,
        "watchedDate": item.watchedDate,
        "recommendations": item.recommendations,
        "addedAt": "__server_timestamp__"
    }

    result = await run_in_threadpool(db.create_collection, current_user["id"], collection_data)

    # The create helper can return a competing request's already-saved item.
    # Always use its actual state, not the incoming item's requested state.
    return await run_in_threadpool(_saved_item_progression, current_user["id"], item_id, result)


@router.get("/items/{item_id}")
async def get_collection_item(
    item_id: str,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get a single collection item"""
    db = await run_in_threadpool(get_db_service)
    existing = await run_in_threadpool(db.get_collection_by_id, current_user["id"], item_id)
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
    db = await run_in_threadpool(get_db_service)
    existing = await run_in_threadpool(db.get_collection_by_id, current_user["id"], item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )

    updates = item.model_dump(exclude_unset=True)
    if "watchlist" in updates and updates["watchlist"] is None:
        raise HTTPException(status_code=422, detail="watchlist must be a boolean")
    if "rewatchCount" in updates and updates["rewatchCount"] is None:
        raise HTTPException(status_code=422, detail="rewatchCount must be an integer")
    if not updates:
        return existing

    # Normalize the legacy and canonical names exactly once. Ambiguous
    # requests must not create two fields or silently choose different data.
    for legacy, canonical in (
        ("memory_tags", "memoryTag"),
        ("notes", "review"),
        ("poster_url", "posterPath"),
    ):
        if legacy not in updates:
            continue
        legacy_value = updates.pop(legacy)
        if legacy == "memory_tags":
            legacy_value = (legacy_value or [None])[0]
        if canonical in updates and updates[canonical] != legacy_value:
            raise HTTPException(status_code=422, detail=f"Conflicting {canonical} aliases")
        updates[canonical] = legacy_value

    try:
        result = await run_in_threadpool(db.update_collection, current_user["id"], item_id, updates)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    # The pending marker was written transactionally with the increment. A
    # retry can resume an interrupted award, but a watchlist never grants XP.
    return await run_in_threadpool(_saved_item_progression, current_user["id"], item_id, result)


@router.delete("/items/{item_id}")
async def remove_from_collection(
    item_id: str,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Remove item from collection"""
    db = await run_in_threadpool(get_db_service)
    existing = await run_in_threadpool(db.get_collection_by_id, current_user["id"], item_id)
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Item not found"
        )
    return await run_in_threadpool(db.delete_collection, current_user["id"], item_id)


@router.get("/stats")
async def get_collection_stats(current_user: dict = Depends(get_current_firebase_user)):
    """Get collection statistics"""
    return await run_in_threadpool(_calculate_collection_stats, current_user["id"])


def _calculate_collection_stats(uid: str):
    db = get_db_service()
    rows = db.get_collection_stat_rows(uid, limit=COLLECTION_STATS_MAX_ITEMS + 1)
    if len(rows) > COLLECTION_STATS_MAX_ITEMS:
        raise HTTPException(
            status_code=422,
            detail="Collection too large for complete statistics. Use paginated collection.",
        )

    stats: dict[str, Any] = {
        "total_items": len(rows),
        "by_type": {},
        "average_rating": None,
        "rating_count": 0,
        # Keep the legacy key but explicitly state that no genre aggregate
        # is available; no external catalog or user notes are read here.
        "favorite_genres": [],
        "favorite_genres_confirmed": False,
    }

    total_rating: float = 0.0
    recognized_types = {"movie", "tv", "anime", "manga", "comic"}
    for item in rows:
        content_type = item.get("contentType")
        if content_type == "series":
            content_type = "tv"
        if not isinstance(content_type, str) or content_type not in recognized_types:
            content_type = "unknown"
        stats["by_type"][content_type] = stats["by_type"].get(content_type, 0) + 1

        rating = item.get("rating")
        # Qualitative ratings and malformed historical values are not
        # numerical measurements. A bool is not a rating, and NaN/Inf
        # are excluded by the range check.
        if type(rating) in (int, float) and 0 <= rating <= 10:
            total_rating += rating
            stats["rating_count"] += 1

    if stats["rating_count"]:
        stats["average_rating"] = round(total_rating / stats["rating_count"], 1)
    return stats
