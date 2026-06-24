"""
Collect Story - Search Endpoints
Advanced search with filtering
"""

from fastapi import APIRouter, Depends, Query
from typing import Optional, List

from app.core.security import get_current_user_optional
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService

router = APIRouter()
tmdb_service = TmdbService()
anilist_service = AniListService()


@router.get("/")
async def search_all(
    q: str = Query(..., min_length=2, description="Search query"),
    type: Optional[str] = Query(None, enum=["movie", "tv", "anime", "manga", "all"]),
    genre: Optional[str] = None,
    year: Optional[int] = None,
    min_rating: Optional[float] = Query(None, ge=0, le=10),
    page: int = Query(1, ge=1),
    current_user: Optional[dict] = Depends(get_current_user_optional)
):
    """
    Search across all content sources.
    Searches TMDb for movies/TV and AniList for anime/manga.
    """
    results = []
    
    # Search TMDb
    if type in [None, "all", "movie", "tv"]:
        tmdb_type = None if type in [None, "all"] else type
        try:
            tmdb_results = await tmdb_service.search(q, tmdb_type, page)
            for item in tmdb_results.get("results", []):
                item["source"] = "tmdb"
                results.append(item)
        except Exception:
            pass
    
    # Search AniList
    if type in [None, "all", "anime", "manga"]:
        anilist_type = None if type in [None, "all"] else type
        try:
            anilist_results = await anilist_service.search(q, anilist_type, page)
            for item in anilist_results:
                item["source"] = "anilist"
                results.append(item)
        except Exception:
            pass
    
    return {
        "query": q,
        "results": results,
        "total": len(results),
        "page": page
    }


@router.get("/suggestions")
async def get_search_suggestions(
    q: str = Query(..., min_length=1, max_length=50),
    limit: int = Query(10, ge=1, le=20),
    current_user: Optional[dict] = Depends(get_current_user_optional)
):
    """Get search suggestions (autocomplete) from TMDb and AniList."""
    suggestions = []
    seen = set()

    try:
        tmdb_results = await tmdb_service.search(q, None, 1)
        for item in tmdb_results.get("results", []):
            title = item.get("title") or item.get("name") or item.get("original_title") or item.get("original_name")
            if title and title.lower() not in seen:
                seen.add(title.lower())
                suggestions.append(title)
    except Exception:
        pass

    try:
        anilist_results = await anilist_service.search(q, None, 1)
        for item in anilist_results:
            title = item.get("title", {}).get("romaji") or item.get("title", {}).get("english")
            if title and title.lower() not in seen:
                seen.add(title.lower())
                suggestions.append(title)
    except Exception:
        pass

    return {"suggestions": suggestions[:limit]}
