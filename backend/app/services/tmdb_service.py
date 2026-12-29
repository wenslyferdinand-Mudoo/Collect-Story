"""
Collect Story - TMDb Service
Server-side TMDb API integration with caching
"""

import httpx
from typing import Optional, Dict, Any
from app.core.config import settings


class TmdbService:
    """TMDb API service - all API calls made server-side"""

    def __init__(self):
        self.base_url = settings.TMDB_BASE_URL
        self.api_key = settings.TMDB_API_KEY
        self.read_token = settings.TMDB_READ_ACCESS_TOKEN
        self.headers = {
            "Accept": "application/json",
        }
        # Use Bearer token if available, otherwise API key
        if self.read_token:
            self.headers["Authorization"] = f"Bearer {self.read_token}"

    async def _make_request(self, endpoint: str, params: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        """Make request to TMDb API"""
        url = f"{self.base_url}/{endpoint}"

        # Add API key to params if not using Bearer token
        if not self.read_token and params is not None:
            params["api_key"] = self.api_key
        elif not self.read_token:
            params = {"api_key": self.api_key}

        async with httpx.AsyncClient() as client:
            response = await client.get(url, headers=self.headers, params=params)
            try:
                response.raise_for_status()
            except httpx.HTTPStatusError as e:
                raise httpx.HTTPStatusError(
                    f"TMDb HTTP {response.status_code} for {endpoint}",
                    request=e.request,
                    response=e.response,
                ) from None
            return response.json()

    async def get_trending(self, media_type: str = "all", time_window: str = "week", page: int = 1) -> Dict[str, Any]:
        """Get trending movies/TV shows"""
        return await self._make_request(
            f"trending/{media_type}/{time_window}",
            params={"page": page}
        )

    async def search(self, query: str, media_type: Optional[str] = None, page: int = 1) -> Dict[str, Any]:
        """Search for movies or TV shows"""
        if media_type == "movie":
            return await self._make_request(
                "search/movie",
                params={"query": query, "page": page, "include_adult": "false"}
            )
        elif media_type == "tv":
            return await self._make_request(
                "search/tv",
                params={"query": query, "page": page, "include_adult": "false"}
            )
        else:
            # Search both
            return await self._make_request(
                "search/multi",
                params={"query": query, "page": page, "include_adult": "false"}
            )

    async def get_movie_details(self, movie_id: int, append_to_response: Optional[str] = None) -> Dict[str, Any]:
        """Get movie details"""
        params = {}
        if append_to_response:
            params["append_to_response"] = append_to_response
        return await self._make_request(f"movie/{movie_id}", params)

    async def get_tv_details(self, series_id: int, append_to_response: Optional[str] = None) -> Dict[str, Any]:
        """Get TV series details"""
        params = {}
        if append_to_response:
            params["append_to_response"] = append_to_response
        return await self._make_request(f"tv/{series_id}", params)

    async def get_season_details(self, series_id: int, season_number: int) -> Dict[str, Any]:
        """Get TV season details"""
        return await self._make_request(f"tv/{series_id}/season/{season_number}")

    async def get_episode_details(self, series_id: int, season_number: int, episode_number: int) -> Dict[str, Any]:
        """Get TV episode details"""
        return await self._make_request(f"tv/{series_id}/season/{season_number}/episode/{episode_number}")

    async def discover(
        self,
        media_type: str = "movie",
        genre: Optional[str] = None,
        year: Optional[int] = None,
        sort_by: str = "popularity.desc",
        page: int = 1
    ) -> Dict[str, Any]:
        """Discover content with filters"""
        params = {
            "sort_by": sort_by,
            "page": page,
            "include_adult": "false"
        }

        if genre:
            params["with_genres"] = genre

        if year:
            if media_type == "movie":
                params["primary_release_year"] = year
            else:
                params["first_air_date_year"] = year

        endpoint = f"discover/{media_type}"
        return await self._make_request(endpoint, params)

    async def get_genres(self, media_type: str = "movie") -> Dict[str, Any]:
        """Get list of genres"""
        return await self._make_request(f"genre/{media_type}/list")

    async def get_watch_providers(
        self, media_id: int, media_type: str = "movie"
    ) -> Dict[str, Any]:
        """Get available streaming providers for a movie or TV series."""
        if media_type not in {"movie", "tv"}:
            raise ValueError("media_type must be 'movie' or 'tv'")
        return await self._make_request(
            f"{media_type}/{media_id}/watch/providers"
        )

    async def get_popular(self, media_type: str = "movie", page: int = 1) -> Dict[str, Any]:
        """Get popular content"""
        return await self._make_request(f"{media_type}/popular", params={"page": page})

    async def get_top_rated(self, media_type: str = "movie", page: int = 1) -> Dict[str, Any]:
        """Get top rated content"""
        return await self._make_request(f"{media_type}/top_rated", params={"page": page})

    async def get_similar(self, media_id: int, media_type: str = "movie", page: int = 1) -> Dict[str, Any]:
        """Get similar content"""
        return await self._make_request(f"{media_type}/{media_id}/similar", params={"page": page})

    async def get_recommendations(self, media_id: int, media_type: str = "movie", page: int = 1) -> Dict[str, Any]:
        """Get recommendations"""
        return await self._make_request(f"{media_type}/{media_id}/recommendations", params={"page": page})

    async def proxy_request(self, endpoint: str, params: Optional[str] = None) -> Dict[str, Any]:
        """Proxy a request to TMDb (for internal use only)"""
        import re

        # Security: Prevent path traversal and SSRF via endpoint parameter
        clean_endpoint = endpoint.strip().lstrip("/")
        if not clean_endpoint or ".." in clean_endpoint or "://" in clean_endpoint:
            raise ValueError("Invalid TMDb proxy endpoint")
        if not re.match(r"^[a-zA-Z0-9_\-\/]+$", clean_endpoint):
            raise ValueError("Invalid TMDb proxy endpoint format")

        parsed_params = {}
        if params:
            # Parse query string to dict
            from urllib.parse import parse_qs
            parsed = parse_qs(params)
            parsed_params = {k: v[0] for k, v in parsed.items()}

        return await self._make_request(clean_endpoint, parsed_params)

    @staticmethod
    def get_image_url(path: Optional[str], size: str = "original") -> Optional[str]:
        """Get full image URL from poster/backdrop path"""
        if not path:
            return None
        base_url = settings.TMDB_IMAGE_BASE_URL
        return f"{base_url}/{size}{path}"
