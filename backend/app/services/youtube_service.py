"""
Collect Story - YouTube Data API v3 Service
All YouTube API calls are made server-side — the API key is NEVER exposed to Flutter.

Architecture:
    Flutter App → FastAPI Backend → YouTube Data API v3 → JSON response → Flutter renders
"""

import logging
import re
import time
from collections import OrderedDict
from typing import Any, Dict, List, Optional

import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)

# In-memory cache: {cache_key: {"data": ..., "expires": timestamp}}
_MAX_CACHE_ENTRIES = 256
_cache: OrderedDict[str, Dict[str, Any]] = OrderedDict()


class YouTubeUnavailable(RuntimeError):
    """A provider failure, distinct from a verified empty result."""


def _valid_video_id(value) -> bool:
    return isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{11}", value) is not None


def _safe_text(value) -> str:
    return value if isinstance(value, str) else ""


def _snippet_fields(snippet: dict) -> dict:
    thumbnails = snippet.get("thumbnails")
    thumbnails = thumbnails if isinstance(thumbnails, dict) else {}
    images = {}
    for size in ("default", "medium", "high", "maxres"):
        image = thumbnails.get(size)
        url = image.get("url") if isinstance(image, dict) else None
        images[size] = url if isinstance(url, str) and url.startswith("https://") else ""
    return {
        "title": _safe_text(snippet.get("title")),
        "description": _safe_text(snippet.get("description"))[:200],
        "channelTitle": _safe_text(snippet.get("channelTitle")),
        "publishedAt": _safe_text(snippet.get("publishedAt")),
        "thumbnails": images,
    }


def _count(value):
    return value if isinstance(value, str) and value.isascii() and value.isdigit() else None


class YouTubeService:
    """
    YouTube Data API v3 service.
    API key is injected from settings (server-side .env only).
    Quota: default 10,000 units/day. search.list = 100 units, videos.list = 1 unit.
    """

    SEARCH_ENDPOINT = "/search"
    VIDEOS_ENDPOINT = "/videos"

    def __init__(self) -> None:
        self._api_key = settings.YOUTUBE_API_KEY
        self._base_url = settings.YOUTUBE_API_BASE_URL
        self._cache_ttl = settings.CACHE_TTL_YOUTUBE

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    # Category keyword mapping: {category: {language: keyword}}
    _CATEGORY_KEYWORDS: Dict[str, Dict[str, str]] = {
        "trailer": {
            "fr": "bande-annonce officielle",
            "en": "official trailer",
            "ja": "予告編",
        },
        "interview": {
            "fr": "interview acteurs rencontre",
            "en": "cast interview",
            "ja": "インタビュー",
        },
        "making-of": {
            "fr": "making-of tournage coulisses",
            "en": "behind the scenes making of",
            "ja": "メイキング",
        },
        "fan": {
            "fr": "best moments scènes cultes fan edit",
            "en": "best moments fan edit tribute",
            "ja": "ファン編集",
        },
    }

    async def search_by_category(
        self,
        title: str,
        category: str = "trailer",
        language: str = "fr",
        max_results: int = 5,
    ) -> List[Dict[str, Any]]:
        """
        Search YouTube for a specific video category related to a content title.
        category: trailer | interview | making-of | fan
        Costs 100 + 1 quota units per call (search.list + videos.list).
        """
        cache_key = f"cat:{category}:{title}:{language}:{max_results}"
        cached = self._get_cache(cache_key)
        if cached is not None:
            return cached

        keywords = self._CATEGORY_KEYWORDS.get(category, self._CATEGORY_KEYWORDS["trailer"])
        keyword = keywords.get(language, keywords.get("en", "official trailer"))
        query = f"{title} {keyword}"

        search_results = await self._search(query, max_results)
        if not search_results:
            self._set_cache(cache_key, [])
            return []

        video_ids = [item["videoId"] for item in search_results]
        try:
            details = await self._get_video_details(video_ids)
        except YouTubeUnavailable:
            details = {}
        enriched = self._merge_search_and_details(search_results, details)

        # Tag each result with its category
        for item in enriched:
            item["category"] = category

        if all(item["detailsConfirmed"] for item in enriched):
            self._set_cache(cache_key, enriched)
        return enriched

    async def search_trailers(
        self,
        title: str,
        language: str = "fr",
        max_results: int = 5,
    ) -> List[Dict[str, Any]]:
        """
        Search YouTube for trailers related to a movie/series/anime title.
        Returns rich video objects: videoId, title, thumbnail, channel, published date.
        Costs 100 + 1 quota units (search + videos.list for duration).
        """
        cache_key = f"trailer:{title}:{language}:{max_results}"
        cached = self._get_cache(cache_key)
        if cached is not None:
            return cached

        query = self._build_query(title, language)
        search_results = await self._search(query, max_results)

        if not search_results:
            self._set_cache(cache_key, [])
            return []

        video_ids = [item["videoId"] for item in search_results]
        try:
            details = await self._get_video_details(video_ids)
        except YouTubeUnavailable:
            details = {}

        enriched = self._merge_search_and_details(search_results, details)
        if all(item["detailsConfirmed"] for item in enriched):
            self._set_cache(cache_key, enriched)
        return enriched

    async def get_video_details(
        self, video_ids: List[str]
    ) -> List[Dict[str, Any]]:
        """
        Get full details for a list of YouTube video IDs.
        Returns: videoId, title, thumbnail, channel, published date, duration, viewCount.
        Costs 1 quota unit per call.
        """
        if not video_ids:
            return []
        cache_key = f"details:{','.join(sorted(video_ids))}"
        cached = self._get_cache(cache_key)
        if cached is not None:
            return cached

        details = await self._get_video_details(video_ids)
        result = [details[vid] for vid in video_ids if vid in details]
        self._set_cache(cache_key, result)
        return result

    # ------------------------------------------------------------------
    # Private helpers
    # ------------------------------------------------------------------

    def _build_query(self, title: str, language: str) -> str:
        """Build the search query. French queries also search English."""
        trailer_keywords = {
            "fr": "bande-annonce officielle",
            "en": "official trailer",
            "ja": "予告編",
        }
        keyword = trailer_keywords.get(language, "official trailer")
        return f"{title} {keyword}"

    async def _search(
        self, query: str, max_results: int
    ) -> List[Dict[str, Any]]:
        """
        Call YouTube search.list API.
        Returns simplified list of {videoId, title, thumbnails, channelTitle, publishedAt}.
        """
        params = {
            "part": "snippet",
            "q": query,
            "key": self._api_key,
            "maxResults": max_results,
            "type": "video",
            "videoEmbeddable": "true",
            "relevanceLanguage": "fr",  # prefer French results first
            "safeSearch": "moderate",
        }

        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                response = await client.get(
                    f"{self._base_url}{self.SEARCH_ENDPOINT}",
                    params=params,
                )
                response.raise_for_status()
                data = response.json()
        except httpx.HTTPStatusError as e:
            logger.error(f"YouTube search.list HTTP error: {e.response.status_code}")
            raise YouTubeUnavailable("YouTube search unavailable") from None
        except Exception:
            logger.error("YouTube search.list unavailable")
            raise YouTubeUnavailable("YouTube search unavailable") from None

        if not isinstance(data, dict) or not isinstance(data.get("items"), list):
            raise YouTubeUnavailable("YouTube search response invalid")
        results = []
        seen = set()
        for item in data["items"]:
            if not isinstance(item, dict) or not isinstance(item.get("id"), dict):
                raise YouTubeUnavailable("YouTube search response invalid")
            video_id = item["id"].get("videoId")
            snippet = item.get("snippet")
            if not _valid_video_id(video_id) or not isinstance(snippet, dict):
                raise YouTubeUnavailable("YouTube search response invalid")
            if video_id not in seen:
                seen.add(video_id)
                results.append({"videoId": video_id, **_snippet_fields(snippet)})
        return results

    async def _get_video_details(
        self, video_ids: List[str]
    ) -> Dict[str, Dict[str, Any]]:
        """
        Call YouTube videos.list API to get duration and view count.
        Returns dict of {videoId: {duration, viewCount, likeCount}}.
        """
        if not video_ids:
            return {}

        params = {
            "part": "contentDetails,statistics,snippet",
            "id": ",".join(video_ids),
            "key": self._api_key,
        }

        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                response = await client.get(
                    f"{self._base_url}{self.VIDEOS_ENDPOINT}",
                    params=params,
                )
                response.raise_for_status()
                data = response.json()
        except httpx.HTTPStatusError as e:
            logger.error(f"YouTube videos.list HTTP error: {e.response.status_code}")
            raise YouTubeUnavailable("YouTube details unavailable") from None
        except Exception:
            logger.error("YouTube videos.list unavailable")
            raise YouTubeUnavailable("YouTube details unavailable") from None

        if not isinstance(data, dict) or not isinstance(data.get("items"), list):
            raise YouTubeUnavailable("YouTube details response invalid")
        requested = set(video_ids)
        details: Dict[str, Dict[str, Any]] = {}
        for item in data["items"]:
            if not isinstance(item, dict) or not _valid_video_id(item.get("id")) or item["id"] not in requested:
                raise YouTubeUnavailable("YouTube details response invalid")
            vid = item["id"]
            content_details = item.get("contentDetails")
            statistics = item.get("statistics")
            snippet = item.get("snippet")
            content_details = content_details if isinstance(content_details, dict) else {}
            statistics = statistics if isinstance(statistics, dict) else {}
            snippet = snippet if isinstance(snippet, dict) else {}
            iso = _safe_text(content_details.get("duration"))
            details[vid] = {
                "videoId": vid,
                **_snippet_fields(snippet),
                "youtubeUrl": f"https://www.youtube.com/watch?v={vid}",
                "embedUrl": f"https://www.youtube.com/embed/{vid}",
                "duration": self._parse_iso_duration(iso),
                "durationISO": iso,
                "viewCount": _count(statistics.get("viewCount")),
                "likeCount": _count(statistics.get("likeCount")),
                "detailsConfirmed": True,
            }
        return details

    def _merge_search_and_details(
        self,
        search_results: List[Dict[str, Any]],
        details: Dict[str, Dict[str, Any]],
    ) -> List[Dict[str, Any]]:
        """Merge search results with video details."""
        enriched = []
        for item in search_results:
            vid = item["videoId"]
            extra = details.get(vid, {})
            enriched.append({
                **item,
                "youtubeUrl": f"https://www.youtube.com/watch?v={vid}",
                "embedUrl": f"https://www.youtube.com/embed/{vid}",
                "duration": extra.get("duration", ""),
                "durationISO": extra.get("durationISO", ""),
                "viewCount": extra.get("viewCount"),
                "likeCount": extra.get("likeCount"),
                "detailsConfirmed": vid in details,
            })
        return enriched

    @staticmethod
    def _parse_iso_duration(iso: str) -> str:
        """Convert ISO 8601 duration (PT2M30S) to human-readable (2:30)."""
        if not iso or not iso.startswith("PT"):
            return ""
        match = re.fullmatch(r"PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?", iso)
        if not match or not any(match.groups()):
            return ""
        hours = int(match.group(1) or 0)
        minutes = int(match.group(2) or 0)
        seconds = int(match.group(3) or 0)
        if hours:
            return f"{hours}:{minutes:02d}:{seconds:02d}"
        return f"{minutes}:{seconds:02d}"

    # ------------------------------------------------------------------
    # Simple in-memory cache (replace with Redis in production)
    # ------------------------------------------------------------------

    def _get_cache(self, key: str) -> Optional[Any]:
        entry = _cache.get(key)
        if entry and entry["expires"] > time.monotonic():
            _cache.move_to_end(key)
            return entry["data"]
        if entry:
            del _cache[key]
        return None

    def _set_cache(self, key: str, data: Any) -> None:
        now = time.monotonic()
        for expired in [k for k, entry in _cache.items() if entry["expires"] <= now]:
            _cache.pop(expired, None)
        _cache[key] = {"data": data, "expires": now + self._cache_ttl}
        _cache.move_to_end(key)
        while len(_cache) > _MAX_CACHE_ENTRIES:
            _cache.popitem(last=False)


# Singleton instance
youtube_service = YouTubeService()
