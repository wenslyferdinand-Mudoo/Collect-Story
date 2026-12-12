"""
Collect Story - YouTube Endpoints
Proxy for YouTube Data API v3.
API key is kept server-side — never returned to the client.
"""

from typing import Optional

from fastapi import APIRouter, HTTPException, Query, status

from app.core.security import get_current_firebase_user
from app.services.youtube_service import youtube_service
from fastapi import Depends

router = APIRouter()


@router.get("/trailer")
async def get_trailer(
    title: str = Query(..., min_length=2, max_length=200, description="Movie/series/anime title"),
    language: str = Query(default="fr", enum=["fr", "en", "ja"], description="Preferred language for results"),
    max_results: int = Query(default=5, ge=1, le=10),
    current_user: Optional[dict] = Depends(get_current_firebase_user),
):
    """
    Search YouTube for trailers by title.
    Returns rich data: videoId, title, thumbnail (default/medium/high/maxres),
    channelTitle, publishedAt, youtubeUrl, embedUrl, duration, viewCount, likeCount.

    Architecture: Flutter → FastAPI → YouTube API v3 (key server-side only)
    """
    try:
        results = await youtube_service.search_trailers(
            title=title,
            language=language,
            max_results=max_results,
        )
        return {
            "query": title,
            "language": language,
            "total": len(results),
            "results": results,
        }
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"YouTube service unavailable: {str(e)}",
        )


@router.get("/video/{video_id}")
async def get_video_details(
    video_id: str,
    current_user: Optional[dict] = Depends(get_current_user_optional),
):
    """
    Get full details for a single YouTube video.
    Returns: duration, viewCount, likeCount.
    """
    try:
        results = await youtube_service.get_video_details([video_id])
        if not results:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Video {video_id} not found",
            )
        return results[0] if results else {}
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"YouTube service unavailable: {str(e)}",
        )


@router.get("/content")
async def get_content_videos(
    title: str = Query(..., min_length=2, max_length=200, description="Movie/series/anime title"),
    category: str = Query(
        default="trailer",
        enum=["trailer", "interview", "making-of", "fan"],
        description="Video category",
    ),
    language: str = Query(default="fr", enum=["fr", "en", "ja"]),
    max_results: int = Query(default=5, ge=1, le=10),
    current_user: Optional[dict] = Depends(get_current_user_optional),
):
    """
    Search YouTube videos by content title and category.
    Categories: trailer | interview | making-of | fan
    """
    try:
        results = await youtube_service.search_by_category(
            title=title,
            category=category,
            language=language,
            max_results=max_results,
        )
        return {
            "query": title,
            "category": category,
            "language": language,
            "total": len(results),
            "results": results,
        }
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"YouTube service unavailable: {str(e)}",
        )


@router.get("/search")
async def search_youtube(
    q: str = Query(..., min_length=2, max_length=200, description="Search query"),
    max_results: int = Query(default=10, ge=1, le=20),
    current_user: Optional[dict] = Depends(get_current_user_optional),
):
    """
    Generic YouTube search (trailers, interviews, behind-the-scenes, etc).
    API key never leaves the server.
    """
    try:
        results = await youtube_service.search_trailers(
            title=q,
            language="fr",
            max_results=max_results,
        )
        return {
            "query": q,
            "total": len(results),
            "results": results,
        }
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"YouTube service unavailable: {str(e)}",
        )
