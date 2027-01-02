"""
Collect Story - Content Endpoints
Proxy to TMDb and AniList APIs with caching
"""

from datetime import date
from typing import Optional, Literal

from starlette.concurrency import run_in_threadpool

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.core.security import get_current_firebase_user
from app.core.firebase import get_db_service
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService
from app.services.catalog_search import collect_search

router = APIRouter()

# Initialize services
tmdb_service = TmdbService()
anilist_service = AniListService()


def _normalize_anilist_for_catalog(item: dict) -> dict:
    """Map AniList payloads without inventing missing date components."""
    score = item.get("average_score")
    start = item.get("start_date")
    released = None
    if isinstance(start, dict):
        year, month, day = (start.get(key) for key in ("year", "month", "day"))
        if all(type(value) is int for value in (year, month, day)):
            try:
                released = date(year, month, day).isoformat()
            except ValueError:
                pass
    media_type = item.get("type") or "anime"
    return {
        **item,
        "media_type": media_type,
        "overview": item.get("description"),
        "vote_average": (score / 10) if type(score) in (int, float) and 0 <= score <= 100 else None,
        "backdrop_path": item.get("banner_image"),
        "release_date": released,
    }


def _catalog_rows(data) -> list:
    if not isinstance(data, dict) or not isinstance(data.get("results"), list):
        raise ValueError("Invalid catalogue page")
    return data["results"]


def _cache_fallback_rows(media_type: str) -> list:
    """Bound Firestore reads before streaming any document."""
    db = get_db_service()
    query = db.db.collection("contentCache")
    if media_type != "all":
        query = query.where("contentType", "==", media_type)
    result = []
    for doc in query.limit(100).stream():
        data = doc.to_dict() or {}
        item = data.get("content")
        kind = data.get("contentType")
        if not isinstance(item, dict) or kind not in ("movie", "tv", "anime", "manga"):
            continue
        if media_type != "all" and media_type != kind:
            continue
        result.append({**item, "media_type": kind})
    return result


def _catalog_number(item: dict, key: str):
    value = item.get(key)
    return value if type(value) in (int, float) else 0


async def _catalog_fallback_results(media_type: str = "all") -> list:
    """Explicit browsing fallback, never a live ranking or unlimited scan."""
    results = []
    try:
        results.extend(await run_in_threadpool(_cache_fallback_rows, media_type))
    except Exception:
        pass

    if media_type in ("all", "anime"):
        try:
            anime = await anilist_service.get_popular_anime(1, 20)
            for item in anime[:20]:
                if isinstance(item, dict):
                    results.append(_normalize_anilist_for_catalog(item))
        except Exception:
            pass

    valid = {}
    for item in results:
        title = item.get("title") or item.get("name")
        kind = item.get("media_type")
        identity = item.get("id")
        if (not isinstance(title, str) or not title.strip()
                or kind not in ("movie", "tv", "anime", "manga")
                or type(identity) is not int or identity <= 0
                or item.get("adult") is True
                or (media_type != "all" and kind != media_type)):
            continue
        valid.setdefault((kind, identity), item)
    if not valid:
        raise HTTPException(status_code=503, detail="Catalogue unavailable")
    return sorted(
        valid.values(), key=lambda item: _catalog_number(item, "popularity"), reverse=True,
    )[:50]


@router.get("/trending")
async def get_trending(
    media_type: Literal["all", "movie", "tv"] = Query(default="all"),
    time_window: Literal["day", "week"] = Query(default="week"),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get trending content from TMDb. A valid Firebase ID token is required.
    """
    try:
        data = await tmdb_service.get_trending(media_type, time_window, page)
        return {
            "results": _catalog_rows(data),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
            "total_results": data.get("total_results", 0),
        }
    except Exception:
        if page != 1:
            raise HTTPException(status_code=503, detail="Catalogue page unavailable") from None
        results = await _catalog_fallback_results(media_type)
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "total_results": len(results),
            "fallback": True,
        }


@router.get("/search")
async def search_content(
    query: str = Query(..., min_length=2, max_length=100),
    media_type: Optional[Literal["movie", "tv", "anime", "manga"]] = Query(default=None),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Search content across TMDb (movies/TV) and AniList (anime/manga).
    """
    if len(query.strip()) < 2:
        raise HTTPException(status_code=422, detail="Search query too short")
    return await collect_search(tmdb_service, anilist_service, query, media_type, page)


@router.get("/movie/genres")
async def get_movie_genres(
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get TMDb movie genres."""
    try:
        return await tmdb_service.get_genres("movie")
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch movie genres: {str(e)}"
        )


@router.get("/tv/genres")
async def get_tv_genres(
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get TMDb TV genres."""
    try:
        return await tmdb_service.get_genres("tv")
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch TV genres: {str(e)}"
        )


@router.get("/movie/{movie_id}/watch-providers")
async def get_movie_watch_providers(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get streaming providers for a movie."""
    try:
        return await tmdb_service.get_watch_providers(movie_id, "movie")
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch watch providers: {str(e)}"
        )


@router.get("/tv/{series_id}/watch-providers")
async def get_tv_watch_providers(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get streaming providers for a TV series."""
    try:
        return await tmdb_service.get_watch_providers(series_id, "tv")
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch watch providers: {str(e)}"
        )


@router.get("/movie/{movie_id}")
async def get_movie_details(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a movie from TMDb.
    """
    try:
        # Check cache first
        db = get_db_service()
        cached = db.get_cached_content(str(movie_id), "movie")

        if cached:
            return cached

        # Fetch from TMDb
        data = await tmdb_service.get_movie_details(movie_id)

        # Cache result
        db.cache_content(str(movie_id), "movie", data)

        return data
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Movie not found: {str(e)}"
        )


@router.get("/tv/{series_id}")
async def get_tv_details(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a TV series from TMDb.
    """
    try:
        db = get_db_service()
        cached = db.get_cached_content(str(series_id), "tv")

        if cached:
            return cached

        data = await tmdb_service.get_tv_details(series_id)
        db.cache_content(str(series_id), "tv", data)

        return data
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"TV series not found: {str(e)}"
        )


@router.get("/anime/trending")
async def get_trending_anime(
    page: int = Query(default=1, ge=1, le=500),
    per_page: int = Query(default=20, ge=1, le=50),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get trending anime from AniList.
    """
    try:
        data = await anilist_service.get_trending_anime(page, per_page)
        return {
            "results": data,
            "page": page,
            "per_page": per_page,
        }
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch trending anime: {str(e)}"
        )


@router.get("/anime/popular")
async def get_popular_anime(
    page: int = Query(default=1, ge=1, le=500),
    per_page: int = Query(default=20, ge=1, le=50),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get popular anime from AniList.
    """
    try:
        data = await anilist_service.get_popular_anime(page, per_page)
        return {
            "results": data,
            "page": page,
            "per_page": per_page,
        }
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch popular anime: {str(e)}"
        )


@router.get("/anime/{anime_id}")
async def get_anime_details(
    anime_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about an anime from AniList.
    """
    try:
        db = get_db_service()
        cached = db.get_cached_content(str(anime_id), "anime")

        if cached:
            return cached

        data = await anilist_service.get_anime_details(anime_id)
        db.cache_content(str(anime_id), "anime", data)

        return data
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Anime not found: {str(e)}"
        )


@router.get("/manga/{manga_id}")
async def get_manga_details(
    manga_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a manga from AniList.
    """
    try:
        db = get_db_service()
        cached = db.get_cached_content(str(manga_id), "manga")

        if cached:
            return cached

        data = await anilist_service.get_manga_details(manga_id)
        db.cache_content(str(manga_id), "manga", data)

        return data
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Manga not found: {str(e)}"
        )


@router.get("/movie/{movie_id}/videos")
async def get_movie_videos(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get trailers and videos for a movie from TMDb."""
    try:
        data = await tmdb_service._make_request(f"movie/{movie_id}/videos")
        videos = [v for v in data.get("results", []) if v.get("site") == "YouTube"]
        return {"results": videos, "content_id": movie_id, "content_type": "movie"}
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch movie videos: {str(e)}"
        )


@router.get("/tv/{series_id}/videos")
async def get_tv_videos(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get trailers and videos for a TV series from TMDb."""
    try:
        data = await tmdb_service._make_request(f"tv/{series_id}/videos")
        videos = [v for v in data.get("results", []) if v.get("site") == "YouTube"]
        return {"results": videos, "content_id": series_id, "content_type": "tv"}
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Failed to fetch TV videos: {str(e)}"
        )


@router.get("/movie/{movie_id}/credits")
async def get_movie_credits(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get cast and crew for a movie from TMDb."""
    try:
        data = await tmdb_service._make_request(f"movie/{movie_id}/credits")
        cast = data.get("cast", [])[:15]
        return {"cast": cast, "content_id": movie_id}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/tv/{series_id}/credits")
async def get_tv_credits(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get cast and crew for a TV series from TMDb."""
    try:
        data = await tmdb_service._make_request(f"tv/{series_id}/credits")
        cast = data.get("cast", [])[:15]
        return {"cast": cast, "content_id": series_id}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/movie/{movie_id}/similar")
async def get_similar_movies(
    movie_id: int,
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get similar movies from TMDb."""
    try:
        data = await tmdb_service.get_similar(movie_id, "movie", page)
        return {"results": data.get("results", [])[:10]}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/tv/{series_id}/similar")
async def get_similar_tv(
    series_id: int,
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get similar TV series from TMDb."""
    try:
        data = await tmdb_service.get_similar(series_id, "tv", page)
        return {"results": data.get("results", [])[:10]}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/movie/{movie_id}/recommendations")
async def get_movie_recommendations(
    movie_id: int,
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get movie recommendations from TMDb."""
    try:
        data = await tmdb_service.get_recommendations(movie_id, "movie", page)
        return {"results": data.get("results", [])[:10]}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/tv/{series_id}/recommendations")
async def get_tv_recommendations(
    series_id: int,
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get TV series recommendations from TMDb."""
    try:
        data = await tmdb_service.get_recommendations(series_id, "tv", page)
        return {"results": data.get("results", [])[:10]}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/anime/{anime_id}/recommendations")
async def get_anime_recommendations(
    anime_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get anime recommendations from AniList."""
    try:
        data = await anilist_service.get_recommendations(anime_id, "anime")
        return {"results": data}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/manga/{manga_id}/recommendations")
async def get_manga_recommendations(
    manga_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get manga recommendations from AniList."""
    try:
        data = await anilist_service.get_recommendations(manga_id, "manga")
        return {"results": data}
    except Exception as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))


@router.get("/popular")
async def get_popular_content(
    media_type: Literal["movie", "tv"] = Query(default="movie"),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get popular movies or TV series from TMDb."""
    try:
        data = await tmdb_service.get_popular(media_type, page)
        return {
            "results": _catalog_rows(data),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
        if page != 1:
            raise HTTPException(status_code=503, detail="Catalogue page unavailable") from None
        results = await _catalog_fallback_results(media_type)
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "fallback": True,
        }


@router.get("/top-rated")
async def get_top_rated_content(
    media_type: Literal["movie", "tv"] = Query(default="movie"),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get top-rated movies or TV series from TMDb."""
    try:
        data = await tmdb_service.get_top_rated(media_type, page)
        return {
            "results": _catalog_rows(data),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
        if page != 1:
            raise HTTPException(status_code=503, detail="Catalogue page unavailable") from None
        results = await _catalog_fallback_results(media_type)
        results.sort(
            key=lambda c: _catalog_number(c, "vote_average"), reverse=True
        )
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "fallback": True,
        }


@router.get("/discover")
async def discover_content(
    media_type: Literal["movie", "tv"] = Query(...),
    genre: Optional[str] = None,
    year: Optional[int] = None,
    sort_by: Literal[
        "popularity.desc", "popularity.asc",
        "vote_average.desc", "vote_average.asc",
        "release_date.desc", "release_date.asc",
    ] = Query(default="popularity.desc"),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Discover content with filters from TMDb.
    """
    try:
        data = await tmdb_service.discover(
            media_type=media_type,
            genre=genre,
            year=year,
            sort_by=sort_by,
            page=page
        )
        return {
            "results": _catalog_rows(data),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
        if page != 1 or genre is not None or year is not None or sort_by != "popularity.desc":
            raise HTTPException(status_code=503, detail="Filtered catalogue unavailable") from None
        results = await _catalog_fallback_results(media_type)
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "fallback": True,
        }


# ====================
# Internal Endpoints (Firebase ID token required)
# ====================

@router.get("/internal/tmdb-proxy")
async def tmdb_proxy_endpoint(
    endpoint: str,
    params: Optional[str] = None,
    current_user: dict = Depends(get_current_firebase_user),
):
    """
    Internal endpoint for Flutter to proxy TMDb requests.
    Requires a valid Firebase ID token.
    """
    # This ensures TMDb API key is never exposed in Flutter
    try:
        data = await tmdb_service.proxy_request(endpoint, params)
        return data
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(e),
        )
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Proxy request failed: {str(e)}"
        )


@router.post("/internal/anilist-proxy")
async def anilist_proxy_endpoint(
    query: str,
    variables: Optional[dict] = None,
    current_user: dict = Depends(get_current_firebase_user),
):
    """
    Internal endpoint for Flutter to proxy AniList GraphQL requests.
    Requires a valid Firebase ID token.
    """
    # This ensures AniList rate limits are managed server-side
    try:
        data = await anilist_service._make_request(query, variables)
        return data
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"AniList proxy request failed: {str(e)}"
        )
