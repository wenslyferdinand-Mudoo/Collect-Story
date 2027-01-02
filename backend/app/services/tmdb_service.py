"""
Collect Story - TMDb Service
Server-side TMDb API integration with caching
"""

import httpx
import re
from urllib.parse import parse_qsl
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
        """Legacy catalog reads only; never forward caller-supplied credentials."""
        clean = endpoint.strip().lstrip("/")
        identifier = r"[1-9][0-9]{0,9}"
        media_suffix = (
            r"(?:videos|credits|similar|recommendations|watch/providers|images|"
            r"external_ids|translations|keywords|release_dates|content_ratings)"
        )
        allowed = (
            r"trending/(?:all|movie|tv|person)/(?:day|week)",
            r"search/(?:movie|tv|multi|person)",
            r"discover/(?:movie|tv)",
            r"genre/(?:movie|tv)/list",
            r"(?:movie|tv)/(?:popular|top_rated|upcoming|now_playing|airing_today|on_the_air)",
            rf"(?:movie|tv)/{identifier}(?:/{media_suffix})?",
            rf"tv/{identifier}/season/[0-9]{{1,4}}(?:/episode/{identifier})?",
            rf"person/{identifier}(?:/(?:movie_credits|tv_credits|combined_credits|images))?",
            r"configuration(?:/(?:countries|languages|primary_translations|timezones))?",
        )
        if len(clean) > 160 or not any(re.fullmatch(pattern, clean) for pattern in allowed):
            raise ValueError("Invalid TMDb proxy endpoint")

        parsed = {}
        if params:
            if len(params.encode("utf-8")) > 2048:
                raise ValueError("Invalid TMDb proxy parameters")
            pairs = parse_qsl(params, max_num_fields=20, strict_parsing=True, keep_blank_values=True)
            for key, value in pairs:
                if key in parsed or not value or any(ord(ch) < 32 or ord(ch) == 127 for ch in value):
                    raise ValueError("Invalid TMDb proxy parameters")
                if key == "page":
                    valid = re.fullmatch(r"[0-9]{1,3}", value) and 1 <= int(value) <= 500
                elif key == "query":
                    valid = 2 <= len(value.strip()) <= 100
                elif key == "language":
                    valid = re.fullmatch(r"[a-z]{2,3}(?:-[A-Z]{2})?", value)
                elif key in ("region", "watch_region"):
                    valid = re.fullmatch(r"[A-Z]{2}", value)
                elif key in ("year", "primary_release_year", "first_air_date_year"):
                    valid = re.fullmatch(r"[0-9]{4}", value) and 1870 <= int(value) <= 2100
                elif key in ("with_genres", "without_genres", "with_watch_providers"):
                    valid = len(value) <= 100 and re.fullmatch(r"[0-9]+(?:[,|][0-9]+)*", value)
                elif key == "sort_by":
                    valid = value in {
                        "popularity.asc", "popularity.desc", "vote_average.asc", "vote_average.desc",
                        "primary_release_date.asc", "primary_release_date.desc", "first_air_date.asc",
                        "first_air_date.desc", "vote_count.asc", "vote_count.desc",
                    }
                elif key == "include_adult":
                    valid = value == "false"
                elif key == "append_to_response":
                    parts = value.split(",")
                    valid = len(parts) <= 5 and len(set(parts)) == len(parts) and all(
                        re.fullmatch(media_suffix, part) for part in parts
                    )
                elif key == "with_original_language":
                    valid = re.fullmatch(r"[a-z]{2,3}", value)
                elif key == "include_image_language":
                    valid = len(value) <= 60 and re.fullmatch(r"(?:[a-z]{2,3}|null)(?:,(?:[a-z]{2,3}|null))*", value)
                else:
                    valid = False
                if not valid:
                    raise ValueError("Invalid TMDb proxy parameters")
                parsed[key] = value
        if clean.startswith(("search/", "discover/")):
            parsed["include_adult"] = "false"
        return await self._make_request(clean, parsed)

    @staticmethod
    def get_image_url(path: Optional[str], size: str = "original") -> Optional[str]:
        """Get full image URL from poster/backdrop path"""
        if not path:
            return None
        base_url = settings.TMDB_IMAGE_BASE_URL
        return f"{base_url}/{size}{path}"
