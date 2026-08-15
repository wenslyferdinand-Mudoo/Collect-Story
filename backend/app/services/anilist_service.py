"""
Collect Story - AniList Service
Server-side AniList GraphQL API integration
"""

import asyncio
import logging
from typing import Optional, Dict, Any, List

import httpx
from fastapi import HTTPException
from httpx import ConnectTimeout, NetworkError, ReadTimeout

from app.core.config import settings
from app.services.tmdb_service import CircuitBreakerState, SimpleCache

logger = logging.getLogger(__name__)


class AniListService:
    """AniList GraphQL API service"""
    
    def __init__(self):
        self.url = settings.ANILIST_GRAPHQL_URL
        self.client_id = settings.ANILIST_CLIENT_ID
        self.client_secret = settings.ANILIST_CLIENT_SECRET
        self.client = httpx.AsyncClient(timeout=15.0)
        self.circuit_breaker = CircuitBreakerState()
        self.cache = SimpleCache(ttl=300)

    async def close(self):
        """Close the persistent HTTP client."""
        await self.client.aclose()

    async def _make_request(self, query: str, variables: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        """Make GraphQL request to AniList with circuit breaker and retry logic."""
        if not self.circuit_breaker.should_allow_request():
            raise HTTPException(
                status_code=503,
                detail="AniList service temporarily unavailable (circuit breaker open)",
            )

        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
        }

        payload = {
            "query": query,
            "variables": variables or {}
        }

        last_exception: Optional[Exception] = None
        for attempt in range(3):
            try:
                response = await self.client.post(
                    self.url, headers=headers, json=payload, timeout=15.0
                )
                response.raise_for_status()
                self.circuit_breaker.record_success()
                return response.json()
            except (ConnectTimeout, ReadTimeout, NetworkError) as e:
                last_exception = e
                logger.warning(
                    "AniList request failed (attempt %s/3): %s",
                    attempt + 1,
                    e,
                )
                await asyncio.sleep(1 * (2 ** attempt))
            except httpx.HTTPStatusError as e:
                self.circuit_breaker.record_failure()
                raise HTTPException(
                    status_code=e.response.status_code,
                    detail=f"AniList API error: {e.response.text}",
                )

        self.circuit_breaker.record_failure()
        raise HTTPException(
            status_code=504,
            detail=f"AniList request timed out after retries: {last_exception}",
        )
    
    async def search(self, query: str, media_type: Optional[str] = None, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Search anime/manga on AniList"""
        # Determine type
        type_filter = "ANIME" if media_type in [None, "anime"] else "MANGA"
        
        graphql_query = """
        query ($search: String, $type: MediaType, $page: Int, $perPage: Int) {
            Page(page: $page, perPage: $perPage) {
                media(search: $search, type: $type, sort: SEARCH_MATCH) {
                    id
                    title {
                        romaji
                        english
                        native
                    }
                    type
                    format
                    status
                    episodes
                    chapters
                    volumes
                    coverImage {
                        large
                        medium
                    }
                    bannerImage
                    averageScore
                    genres
                    description
                    season
                    seasonYear
                    startDate {
                        year
                        month
                        day
                    }
                }
            }
        }
        """
        
        variables = {
            "search": query,
            "type": type_filter,
            "page": page,
            "perPage": per_page
        }
        
        result = await self._make_request(graphql_query, variables)
        media_list = result.get("data", {}).get("Page", {}).get("media", [])
        
        # Transform to standard format
        return [self._transform_media(m) for m in media_list]
    
    async def get_anime_details(self, anime_id: int) -> Dict[str, Any]:
        """Get detailed anime information"""
        query = """
        query ($id: Int) {
            Media(id: $id, type: ANIME) {
                id
                title {
                    romaji
                    english
                    native
                }
                type
                format
                status
                description
                episodes
                duration
                chapters
                volumes
                countryOfOrigin
                isLicensed
                source
                hashtag
                trailer {
                    id
                    site
                }
                updatedAt
                coverImage {
                    large
                    medium
                }
                bannerImage
                genres
                synonyms
                averageScore
                meanScore
                popularity
                trending
                favourites
                tags {
                    name
                    rank
                }
                studios {
                    nodes {
                        name
                    }
                }
                startDate {
                    year
                    month
                    day
                }
                endDate {
                    year
                    month
                    day
                }
                nextAiringEpisode {
                    episode
                    timeUntilAiring
                }
            }
        }
        """
        
        result = await self._make_request(query, {"id": anime_id})
        media = result.get("data", {}).get("Media")
        
        if not media:
            raise ValueError(f"Anime with ID {anime_id} not found")
        
        return self._transform_media(media)
    
    async def get_manga_details(self, manga_id: int) -> Dict[str, Any]:
        """Get detailed manga information"""
        query = """
        query ($id: Int) {
            Media(id: $id, type: MANGA) {
                id
                title {
                    romaji
                    english
                    native
                }
                type
                format
                status
                description
                chapters
                volumes
                countryOfOrigin
                source
                updatedAt
                coverImage {
                    large
                    medium
                }
                bannerImage
                genres
                synonyms
                averageScore
                meanScore
                popularity
                favourites
                tags {
                    name
                    rank
                }
                startDate {
                    year
                    month
                    day
                }
                endDate {
                    year
                    month
                    day
                }
            }
        }
        """
        
        result = await self._make_request(query, {"id": manga_id})
        media = result.get("data", {}).get("Media")
        
        if not media:
            raise ValueError(f"Manga with ID {manga_id} not found")
        
        return self._transform_media(media)
    
    async def get_trending_anime(self, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Get trending anime"""
        query = """
        query ($page: Int, $perPage: Int) {
            Page(page: $page, perPage: $perPage) {
                media(type: ANIME, sort: TRENDING_DESC) {
                    id
                    title {
                        romaji
                        english
                    }
                    coverImage {
                        large
                    }
                    averageScore
                    trending
                }
            }
        }
        """
        
        result = await self._make_request(query, {"page": page, "perPage": per_page})
        media_list = result.get("data", {}).get("Page", {}).get("media", [])
        return [self._transform_media(m) for m in media_list]
    
    async def get_popular_anime(self, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Get popular anime"""
        query = """
        query ($page: Int, $perPage: Int) {
            Page(page: $page, perPage: $perPage) {
                media(type: ANIME, sort: POPULARITY_DESC) {
                    id
                    title {
                        romaji
                        english
                    }
                    coverImage {
                        large
                    }
                    averageScore
                    popularity
                }
            }
        }
        """
        
        result = await self._make_request(query, {"page": page, "perPage": per_page})
        media_list = result.get("data", {}).get("Page", {}).get("media", [])
        return [self._transform_media(m) for m in media_list]

    async def get_recommendations(self, media_id: int, media_type: str = "anime") -> List[Dict[str, Any]]:
        """Get recommendations for an anime/manga from AniList."""
        type_filter = "ANIME" if media_type in [None, "anime"] else "MANGA"
        query = """
        query ($id: Int, $type: MediaType) {
            Media(id: $id, type: $type) {
                recommendations(sort: RATING_DESC) {
                    nodes {
                        mediaRecommendation {
                            id
                            title {
                                romaji
                                english
                                native
                            }
                            type
                            coverImage {
                                large
                                medium
                            }
                            averageScore
                            genres
                            description
                        }
                    }
                }
            }
        }
        """

        result = await self._make_request(query, {"id": media_id, "type": type_filter})
        media = result.get("data", {}).get("Media")
        if not media:
            return []

        nodes = media.get("recommendations", {}).get("nodes", [])
        recommendations = []
        for node in nodes:
            rec = node.get("mediaRecommendation")
            if rec:
                recommendations.append(self._transform_media(rec))
        return recommendations[:10]

    def _transform_media(self, media: Dict[str, Any]) -> Dict[str, Any]:
        """Transform AniList media to standard format"""
        title = media.get("title", {})
        cover = media.get("coverImage", {})
        
        return {
            "id": media.get("id"),
            "title": title.get("english") or title.get("romaji") or title.get("native"),
            "original_title": title.get("native"),
            "type": media.get("type", "").lower(),
            "format": media.get("format"),
            "status": media.get("status"),
            "description": media.get("description"),
            "poster_path": cover.get("large") or cover.get("medium"),
            "banner_image": media.get("bannerImage"),
            "genres": media.get("genres", []),
            "average_score": media.get("averageScore"),
            "popularity": media.get("popularity"),
            "episodes": media.get("episodes"),
            "chapters": media.get("chapters"),
            "volumes": media.get("volumes"),
            "start_date": media.get("startDate"),
            "end_date": media.get("endDate"),
            "source": "anilist",
        }
