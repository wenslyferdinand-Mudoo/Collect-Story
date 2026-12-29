"""
Collect Story - Content Endpoints
Proxy to TMDb and AniList APIs with caching
"""

from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.core.security import get_current_firebase_user
from app.core.firebase import get_db_service
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService

router = APIRouter()

# Initialize services
tmdb_service = TmdbService()
anilist_service = AniListService()


def _normalize_anilist_for_catalog(item: dict) -> dict:
    """Map an AniList-transformed media to the TMDB-like shape the app parses."""
    score = item.get("average_score")
    start = item.get("start_date") or {}
    year = start.get("year")
    media_type = item.get("type") or "anime"
    return {
        **item,
        "media_type": media_type,
        "overview": item.get("description"),
        "vote_average": (score / 10) if isinstance(score, (int, float)) else None,
        "backdrop_path": item.get("banner_image"),
        "release_date": f"{year}-01-01" if year else None,
    }


async def _catalog_fallback_results(media_type: str = "all") -> list:
    """Serve a fallback catalog while TMDb is unreachable.

    Sources: every Firestore contentCache document (stale entries are fine for
    browsing) plus AniList popular anime, which needs no API key.
    """
    results: list = []
    seen: set = set()

    try:
        db = get_db_service()
        for doc in db.db.collection("contentCache").stream():
            data = doc.to_dict() or {}
            content = data.get("content") or {}
            if not content:
                continue
            ctype = data.get("contentType") or "movie"
            if media_type != "all" and ctype != media_type:
                continue
            key = (ctype, content.get("id"))
            if key in seen:
                continue
            seen.add(key)
            content.setdefault("media_type", ctype)
            results.append(content)
    except Exception:
        pass

    if media_type in ("all", "anime"):
        try:
            anime = await anilist_service.get_popular_anime(1, 20)
            for item in anime:
                normalized = _normalize_anilist_for_catalog(item)
                key = ("anime", normalized.get("id"))
                if key in seen:
                    continue
                seen.add(key)
                results.append(normalized)
        except Exception:
            pass

    results.sort(key=lambda c: (c.get("popularity") or 0), reverse=True)
    return results


@router.get("/trending")
async def get_trending(
    media_type: str = Query(default="all", enum=["all", "movie", "tv"]),
    time_window: str = Query(default="week", enum=["day", "week"]),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get trending content from TMDb. A valid Firebase ID token is required.
    """
    try:
        data = await tmdb_service.get_trending(media_type, time_window, page)
        return {
            "results": data.get("results", []),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
            "total_results": data.get("total_results", 0),
        }
    except Exception:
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
    media_type: Optional[str] = Query(default=None, enum=["movie", "tv", "anime", "manga"]),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Search content across TMDb (movies/TV) and AniList (anime/manga).
    """
    results = []

    # Search TMDb for movies and TV
    if media_type in [None, "movie", "tv"]:
        try:
            tmdb_results = await tmdb_service.search(query, media_type, page)
            results.extend(tmdb_results.get("results", []))
        except Exception:
            pass  # Continue with other sources

    # Search AniList for anime and manga
    if media_type in [None, "anime", "manga"]:
        try:
            anilist_results = await anilist_service.search(query, media_type, page)
            results.extend(anilist_results)
        except Exception:
            pass

    return {
        "results": results,
        "query": query,
        "total": len(results),
    }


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
    media_type: str = Query(default="movie", enum=["movie", "tv"]),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get popular movies or TV series from TMDb."""
    try:
        data = await tmdb_service.get_popular(media_type, page)
        return {
            "results": data.get("results", []),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
        results = await _catalog_fallback_results(media_type)
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "fallback": True,
        }


@router.get("/top-rated")
async def get_top_rated_content(
    media_type: str = Query(default="movie", enum=["movie", "tv"]),
    page: int = Query(default=1, ge=1, le=500),
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get top-rated movies or TV series from TMDb."""
    try:
        data = await tmdb_service.get_top_rated(media_type, page)
        return {
            "results": data.get("results", []),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
        results = await _catalog_fallback_results(media_type)
        results.sort(
            key=lambda c: (c.get("vote_average") or 0), reverse=True
        )
        return {
            "results": results,
            "page": 1,
            "total_pages": 1,
            "fallback": True,
        }


@router.get("/discover")
async def discover_content(
    media_type: str = Query(..., enum=["movie", "tv"]),
    genre: Optional[str] = None,
    year: Optional[int] = None,
    sort_by: str = Query(default="popularity.desc", enum=[
        "popularity.desc", "popularity.asc",
        "vote_average.desc", "vote_average.asc",
        "release_date.desc", "release_date.asc"
    ]),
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
            "results": data.get("results", []),
            "page": data.get("page", 1),
            "total_pages": data.get("total_pages", 1),
        }
    except Exception:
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
