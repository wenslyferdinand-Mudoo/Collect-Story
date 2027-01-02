"""
Collect Story - Search Endpoints
Advanced search with filtering
"""

from fastapi import APIRouter, Depends, HTTPException, Query
from typing import Optional, Literal

from app.core.security import get_current_firebase_user
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService
from app.services.catalog_search import apply_search_filters, collect_search

router = APIRouter()
tmdb_service = TmdbService()
anilist_service = AniListService()


@router.get("/")
async def search_all(
    q: str = Query(..., min_length=2, max_length=100, description="Search query"),
    type: Optional[Literal["movie", "tv", "anime", "manga", "all"]] = Query(None),
    genre: Optional[str] = None,
    year: Optional[int] = Query(None, ge=1, le=9999),
    min_rating: Optional[float] = Query(None, ge=0, le=10),
    page: int = Query(1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Search across all content sources.
    Searches TMDb for movies/TV and AniList for anime/manga.
    """
    if len(q.strip()) < 2:
        raise HTTPException(status_code=422, detail="Search query too short")
    payload = await collect_search(tmdb_service, anilist_service, q, type, page)
    filtered = apply_search_filters(payload["results"], genre, year, min_rating)
    return {**payload, "results": filtered, "total": len(filtered), "page": page}


@router.get("/suggestions")
async def get_search_suggestions(
    q: str = Query(..., min_length=1, max_length=50),
    limit: int = Query(10, ge=1, le=20),
    type: Optional[Literal["movie", "tv", "anime", "manga", "all"]] = Query(None),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get search suggestions (autocomplete) from TMDb and AniList."""
    payload = await collect_search(tmdb_service, anilist_service, q, type, 1)
    suggestions = []
    seen = set()
    for item in payload["results"]:
        title = item["title"].strip()
        folded = title.casefold()
        if folded not in seen:
            seen.add(folded)
            suggestions.append(title)
        if len(suggestions) >= limit:
            break
    return {
        "suggestions": suggestions,
        "partial": payload["partial"],
        "unavailable_sources": payload["unavailable_sources"],
        "incomplete_sources": payload["incomplete_sources"],
    }
