"""
Collect Story - Content Endpoints
Proxy to TMDb and AniList APIs with caching
"""

from datetime import date
import hashlib
import json
import re
from typing import Optional, Literal

import httpx

from starlette.concurrency import run_in_threadpool

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.core.security import get_current_firebase_user
from app.core.config import settings
from app.core.firebase import get_db_service
from app.services.tmdb_service import TmdbService
from app.services.anilist_service import AniListService, AniListContentNotFound
from app.services.catalog_search import collect_search

router = APIRouter()

# Initialize services
tmdb_service = TmdbService()
anilist_service = AniListService()


def _provider_error(exc: Exception) -> HTTPException:
    """Do not serialize provider URLs, secrets or arbitrary exception text."""
    if isinstance(exc, AniListContentNotFound) or (
        isinstance(exc, httpx.HTTPStatusError) and exc.response.status_code == 404
    ):
        return HTTPException(status_code=404, detail="Content not found")
    return HTTPException(status_code=503, detail="Content provider unavailable")


def _valid_details(data, content_id: int, content_type: str) -> bool:
    if not isinstance(data, dict) or type(data.get("id")) is not int or data["id"] != content_id:
        return False
    title = data.get("name") if content_type == "tv" else data.get("title")
    if not isinstance(title, str) or not title.strip():
        return False
    if data.get("adult") is True:
        return False
    if content_type in ("anime", "manga"):
        return data.get("type") == content_type
    declared_type = data.get("media_type")
    return declared_type is None or declared_type == content_type


async def _load_details(content_id: int, content_type: str, fetch):
    # The cache optimizes catalog reads, it has no authority to deny access to
    # a verified provider result. Both cache I/O operations are synchronous SDK.
    store = None
    try:
        store = await run_in_threadpool(get_db_service)
        cached = await run_in_threadpool(store.get_cached_content, str(content_id), content_type)
        if _valid_details(cached, content_id, content_type):
            return cached
    except Exception:
        pass

    try:
        data = await fetch(content_id)
    except Exception as exc:
        raise _provider_error(exc) from None
    if not _valid_details(data, content_id, content_type):
        raise HTTPException(status_code=503, detail="Content provider response invalid")
    if store is not None:
        try:
            await run_in_threadpool(store.cache_content, str(content_id), content_type, data)
        except Exception:
            pass
    return data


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
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/tv/genres")
async def get_tv_genres(
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get TMDb TV genres."""
    try:
        return await tmdb_service.get_genres("tv")
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/movie/{movie_id}/watch-providers")
async def get_movie_watch_providers(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get streaming providers for a movie."""
    try:
        return await tmdb_service.get_watch_providers(movie_id, "movie")
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/tv/{series_id}/watch-providers")
async def get_tv_watch_providers(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Get streaming providers for a TV series."""
    try:
        return await tmdb_service.get_watch_providers(series_id, "tv")
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/movie/{movie_id}")
async def get_movie_details(
    movie_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a movie from TMDb.
    """
    return await _load_details(movie_id, "movie", tmdb_service.get_movie_details)


@router.get("/tv/{series_id}")
async def get_tv_details(
    series_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a TV series from TMDb.
    """
    return await _load_details(series_id, "tv", tmdb_service.get_tv_details)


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/anime/{anime_id}")
async def get_anime_details(
    anime_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about an anime from AniList.
    """
    return await _load_details(anime_id, "anime", anilist_service.get_anime_details)


@router.get("/manga/{manga_id}")
async def get_manga_details(
    manga_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """
    Get detailed information about a manga from AniList.
    """
    return await _load_details(manga_id, "manga", anilist_service.get_manga_details)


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/anime/{anime_id}/recommendations")
async def get_anime_recommendations(
    anime_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get anime recommendations from AniList."""
    try:
        data = await anilist_service.get_recommendations(anime_id, "anime")
        return {"results": data}
    except Exception as exc:
        raise _provider_error(exc) from None


@router.get("/manga/{manga_id}/recommendations")
async def get_manga_recommendations(
    manga_id: int,
    current_user: dict = Depends(get_current_firebase_user)
):
    """Get manga recommendations from AniList."""
    try:
        data = await anilist_service.get_recommendations(manga_id, "manga")
        return {"results": data}
    except Exception as exc:
        raise _provider_error(exc) from None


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
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid proxy request") from None
    except Exception as exc:
        raise _provider_error(exc) from None


def _approved_anilist_variables(variables: Optional[dict]) -> dict:
    if variables is None:
        return {}
    if not isinstance(variables, dict) or len(variables) > 12:
        raise ValueError("Invalid variables")
    if len(json.dumps(variables, ensure_ascii=False).encode("utf-8")) > 2048:
        raise ValueError("Invalid variables")
    for key, value in variables.items():
        if key in {"id", "mediaId"}:
            valid = type(value) is int and 1 <= value <= 2147483647
        elif key == "page":
            valid = type(value) is int and 1 <= value <= 500
        elif key in {"perPage", "limit"}:
            valid = type(value) is int and 1 <= value <= 50
        elif key in {"search", "query"}:
            valid = isinstance(value, str) and 2 <= len(value.strip()) <= 100
        elif key in {"year", "seasonYear"}:
            valid = type(value) is int and 1870 <= value <= 2100
        elif key == "type":
            valid = value in ("ANIME", "MANGA")
        elif key == "season":
            valid = value in ("WINTER", "SPRING", "SUMMER", "FALL")
        elif key == "isAdult":
            valid = value is False
        else:
            valid = False
        if not valid:
            raise ValueError("Invalid variables")
    return variables


@router.post("/internal/anilist-proxy")
async def anilist_proxy_endpoint(
    query: str,
    variables: Optional[dict] = None,
    current_user: dict = Depends(get_current_firebase_user),
):
    """Legacy compatibility only: owner-approved exact GraphQL read documents."""
    approved = {
        value.strip() for value in settings.ANILIST_PROXY_QUERY_HASHES.split(",")
        if re.fullmatch(r"[a-f0-9]{64}", value.strip())
    }
    if (not approved or len(query.encode("utf-8")) > 4096
            or hashlib.sha256(query.encode("utf-8")).hexdigest() not in approved
            or not re.match(r"^\s*query(?:\s|\()", query)):
        raise HTTPException(status_code=403, detail="Legacy query not approved; use catalog endpoints")
    try:
        safe_variables = _approved_anilist_variables(variables)
    except (ValueError, TypeError):
        raise HTTPException(status_code=400, detail="Invalid proxy variables") from None
    try:
        return await anilist_service._make_request(query, safe_variables)
    except Exception as exc:
        raise _provider_error(exc) from None
