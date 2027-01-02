"""
Collect Story - AniList Service
Server-side AniList GraphQL API integration
"""

import httpx
from typing import Optional, Dict, Any, List

from app.core.config import settings


class AniListContentNotFound(ValueError):
    """A structurally valid provider response explicitly contains no media."""


class AniListService:
    """AniList GraphQL API service"""

    def __init__(self):
        self.url = settings.ANILIST_GRAPHQL_URL
        self.client_id = settings.ANILIST_CLIENT_ID
        self.client_secret = settings.ANILIST_CLIENT_SECRET

    async def _make_request(self, query: str, variables: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        """Make GraphQL request to AniList"""
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
        }

        payload = {
            "query": query,
            "variables": variables or {}
        }

        async with httpx.AsyncClient() as client:
            response = await client.post(self.url, headers=headers, json=payload)
            response.raise_for_status()
            data = response.json()
            if not isinstance(data, dict) or data.get("errors"):
                raise RuntimeError("AniList response unavailable")
            return data

    async def search(
        self,
        query: str,
        media_type: Optional[str] = None,
        page: int = 1,
        per_page: int = 20,
    ) -> List[Dict[str, Any]]:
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
        media_list = self._page_media(result)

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
        media = result["data"].get("Media") if isinstance(result.get("data"), dict) else None

        if media is None and isinstance(result.get("data"), dict) and "Media" in result["data"]:
            raise AniListContentNotFound("Anime not found")
        if not isinstance(media, dict) or not media:
            raise RuntimeError("AniList response unavailable")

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
        media = result["data"].get("Media") if isinstance(result.get("data"), dict) else None

        if media is None and isinstance(result.get("data"), dict) and "Media" in result["data"]:
            raise AniListContentNotFound("Manga not found")
        if not isinstance(media, dict) or not media:
            raise RuntimeError("AniList response unavailable")

        return self._transform_media(media)

    @staticmethod
    def _page_media(result: dict) -> list:
        data = result.get("data") if isinstance(result, dict) else None
        page = data.get("Page") if isinstance(data, dict) else None
        media = page.get("media") if isinstance(page, dict) else None
        if not isinstance(media, list):
            raise RuntimeError("AniList catalogue page unavailable")
        return media

    async def get_trending_anime(self, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Get trending anime"""
        query = """
        query ($page: Int, $perPage: Int) {
            Page(page: $page, perPage: $perPage) {
                media(type: ANIME, sort: TRENDING_DESC) {
                    id
                    type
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
        media_list = self._page_media(result)
        return [self._transform_media(m) for m in media_list]

    async def get_popular_anime(self, page: int = 1, per_page: int = 20) -> List[Dict[str, Any]]:
        """Get popular anime"""
        query = """
        query ($page: Int, $perPage: Int) {
            Page(page: $page, perPage: $perPage) {
                media(type: ANIME, sort: POPULARITY_DESC) {
                    id
                    type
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
        media_list = self._page_media(result)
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
        media = result["data"].get("Media") if isinstance(result.get("data"), dict) else None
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
