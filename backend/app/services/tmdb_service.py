"""
Collect Story - TMDb Service
Server-side TMDb API integration with caching, retry, timeout handling, circuit breaker
"""

import asyncio
import logging
import time
from typing import Optional, Dict, Any
from dataclasses import dataclass
from datetime import datetime, timedelta

import httpx
from httpx import ConnectTimeout, ReadTimeout, NetworkError
from fastapi import HTTPException

from app.core.config import settings

logger = logging.getLogger(__name__)

# ====================
# Circuit Breaker
# ====================

@dataclass
class CircuitBreakerState:
    """Circuit breaker state for a single endpoint"""
    failure_count: int = 0
    last_failure_time: Optional[float] = None
    state: str = "CLOSED"  # CLOSED, OPEN, HALF_OPEN

    def should_allow_request(self) -> bool:
        """Check if request should be allowed based on circuit state"""
        if self.state == "CLOSED":
            return True
        elif self.state == "OPEN":
            # Allow request if cooldown period (60s) has passed
            if self.last_failure_time and (time.time() - self.last_failure_time) > 60:
                self.state = "HALF_OPEN"
                return True
            return False
        elif self.state == "HALF_OPEN":
            return True
        return True

    def record_success(self):
        """Record successful request - reset circuit"""
        self.failure_count = 0
        self.state = "CLOSED"
        self.last_failure_time = None

    def record_failure(self):
        """Record failed request - potentially open circuit"""
        self.failure_count += 1
        self.last_failure_time = time.time()
        if self.failure_count >= 5:
            self.state = "OPEN"
            logger.warning(
                "Circuit breaker opened",
                extra={"failure_count": self.failure_count}
            )

# ====================
# In-Memory Cache
# ====================

@dataclass
class CacheEntry:
    """Cache entry with expiration"""
    data: Dict[str, Any]
    expires_at: float

class SimpleCache:
    """Thread-safe in-memory cache with TTL"""
    def __init__(self, ttl: int = 60):
        self.ttl = ttl
        self._cache: Dict[str, CacheEntry] = {}
        self._lock = asyncio.Lock()

    def _make_key(self, endpoint: str, params: Optional[Dict[str, Any]]) -> str:
        """Create cache key from endpoint and params"""
        if not params:
            return endpoint
        # Sort params for consistent key
        sorted_params = "&".join(f"{k}={v}" for k, v in sorted(params.items()))
        return f"{endpoint}?{sorted_params}"

    async def get(self, endpoint: str, params: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
        """Get cached value if not expired"""
        key = self._make_key(endpoint, params)
        async with self._lock:
            entry = self._cache.get(key)
            if entry and time.time() < entry.expires_at:
                return entry.data
            elif entry:
                # Expired, remove
                del self._cache[key]
        return None

    async def set(self, endpoint: str, params: Optional[Dict[str, Any]], data: Dict[str, Any]):
        """Set cached value with TTL"""
        key = self._make_key(endpoint, params)
        expires_at = time.time() + self.ttl
        async with self._lock:
            self._cache[key] = CacheEntry(data=data, expires_at=expires_at)

    async def clear(self):
        """Clear all cache entries"""
        async with self._lock:
            self._cache.clear()

# ====================
# TMDb Service
# ====================

class TmdbService:
    """TMDb API service - all API calls made server-side with retry logic, circuit breaker, and cache"""

    # Endpoints to cache
    CACHEABLE_ENDPOINTS = {"trending", "popular", "top_rated"}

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

        # Persistent httpx.AsyncClient with strict timeouts
        self._client: Optional[httpx.AsyncClient] = None
        self._client_lock = asyncio.Lock()

        # Circuit breaker per endpoint
        self._circuit_breakers: Dict[str, CircuitBreakerState] = {}

        # In-memory cache
        self._cache = SimpleCache(ttl=60)

        # Total request timeout cap
        self.MAX_TOTAL_REQUEST_TIME = 15.0  # seconds

    def _get_circuit_breaker(self, endpoint: str) -> CircuitBreakerState:
        """Get or create circuit breaker for endpoint"""
        if endpoint not in self._circuit_breakers:
            self._circuit_breakers[endpoint] = CircuitBreakerState()
        return self._circuit_breakers[endpoint]

    async def _get_client(self) -> httpx.AsyncClient:
        """Get or create the persistent httpx.AsyncClient with thread-safe lazy initialization"""
        if self._client is None:
            async with self._client_lock:
                # Double-check locking pattern
                if self._client is None:
                    self._client = httpx.AsyncClient(
                        timeout=httpx.Timeout(
                            connect=5.0,  # 5 seconds to establish connection
                            read=10.0,    # 10 seconds to read response
                            write=10.0,   # 10 seconds to write request
                            pool=5.0,     # 5 seconds to get connection from pool
                        ),
                        limits=httpx.Limits(max_keepalive_connections=20, max_connections=100),
                    )
        return self._client

    async def close(self):
        """Close the httpx client - call on FastAPI shutdown"""
        if self._client:
            await self._client.aclose()
            self._client = None
            logger.info("TmdbService: httpx client closed")
        await self._cache.clear()

    async def _make_request(
        self,
        endpoint: str,
        params: Optional[Dict[str, Any]] = None,
        retry_count: int = 0,
    ) -> Dict[str, Any]:
        """Make request to TMDb API with retry logic, circuit breaker, and cache"""
        url = f"{self.base_url}/{endpoint}"

        # Check cache first for cacheable endpoints
        if any(ep in endpoint for ep in self.CACHEABLE_ENDPOINTS):
            cached = await self._cache.get(endpoint, params)
            if cached:
                logger.info("TmdbService cache hit", extra={"endpoint": endpoint})
                return cached

        # Check circuit breaker
        cb = self._get_circuit_breaker(endpoint)
        if not cb.should_allow_request():
            logger.warning(
                "Circuit breaker OPEN - skipping request",
                extra={"endpoint": endpoint, "failure_count": cb.failure_count}
            )
            raise HTTPException(
                status_code=503,
                detail="TMDB temporarily unavailable (circuit breaker open)"
            )

        # Add API key to params if not using Bearer token
        if not self.read_token and params is not None:
            params["api_key"] = self.api_key
        elif not self.read_token:
            params = {"api_key": self.api_key}

        client = self._get_client()

        # Retry configuration
        max_retries = 3
        backoff_delays = [1.0, 2.0, 4.0]  # exponential backoff

        # Track total time
        start_time = time.monotonic()
        first_error_logged = False

        try:
            response = await client.get(url, headers=self.headers, params=params)
            response.raise_for_status()
            result = response.json()

            # Record success in circuit breaker
            cb.record_success()

            # Cache result for cacheable endpoints
            if any(ep in endpoint for ep in self.CACHEABLE_ENDPOINTS):
                await self._cache.set(endpoint, params, result)

            # Log successful recovery after retry
            if retry_count > 0:
                logger.info(
                    "TmdbService request succeeded after retry",
                    extra={"endpoint": endpoint, "retry_count": retry_count}
                )

            return result

        except ConnectTimeout as e:
            error_type = "ConnectTimeout"
            if not first_error_logged:
                logger.warning(
                    f"TmdbService {error_type}",
                    extra={"url": url, "params": params, "error": str(e)}
                )
                first_error_logged = True

            # Check total time cap
            if time.monotonic() - start_time > self.MAX_TOTAL_REQUEST_TIME:
                logger.error(
                    f"TmdbService total timeout exceeded",
                    extra={"endpoint": endpoint, "elapsed": time.monotonic() - start_time}
                )
                cb.record_failure()
                raise httpx.HTTPStatusError(
                    "TMDb API total timeout exceeded",
                    request=e.request,
                    response=e.response if hasattr(e, "response") else None,
                ) from e

            if retry_count < max_retries:
                delay = backoff_delays[min(retry_count, len(backoff_delays) - 1)]
                await asyncio.sleep(delay)
                return await self._make_request(endpoint, params, retry_count + 1)

            # Final failure
            logger.error(
                f"TmdbService {error_type} after all retries",
                extra={"endpoint": endpoint, "retry_count": retry_count}
            )
            cb.record_failure()
            raise httpx.HTTPStatusError(
                "TMDb API connection timeout after retries",
                request=e.request,
                response=e.response if hasattr(e, "response") else None,
            ) from e

        except ReadTimeout as e:
            error_type = "ReadTimeout"
            if not first_error_logged:
                logger.warning(
                    f"TmdbService {error_type}",
                    extra={"url": url, "params": params, "error": str(e)}
                )
                first_error_logged = True

            if time.monotonic() - start_time > self.MAX_TOTAL_REQUEST_TIME:
                logger.error(
                    f"TmdbService total timeout exceeded",
                    extra={"endpoint": endpoint, "elapsed": time.monotonic() - start_time}
                )
                cb.record_failure()
                raise httpx.HTTPStatusError(
                    "TMDb API total timeout exceeded",
                    request=e.request,
                    response=e.response if hasattr(e, "response") else None,
                ) from e

            if retry_count < max_retries:
                delay = backoff_delays[min(retry_count, len(backoff_delays) - 1)]
                await asyncio.sleep(delay)
                return await self._make_request(endpoint, params, retry_count + 1)

            logger.error(
                f"TmdbService {error_type} after all retries",
                extra={"endpoint": endpoint, "retry_count": retry_count}
            )
            cb.record_failure()
            raise httpx.HTTPStatusError(
                "TMDb API read timeout after retries",
                request=e.request,
                response=e.response if hasattr(e, "response") else None,
            ) from e

        except NetworkError as e:
            error_type = "NetworkError"
            if not first_error_logged:
                logger.warning(
                    f"TmdbService {error_type}",
                    extra={"url": url, "params": params, "error": str(e)}
                )
                first_error_logged = True

            if time.monotonic() - start_time > self.MAX_TOTAL_REQUEST_TIME:
                logger.error(
                    f"TmdbService total timeout exceeded",
                    extra={"endpoint": endpoint, "elapsed": time.monotonic() - start_time}
                )
                cb.record_failure()
                raise httpx.HTTPStatusError(
                    "TMDb API total timeout exceeded",
                    request=e.request,
                    response=e.response if hasattr(e, "response") else None,
                ) from e

            if retry_count < max_retries:
                delay = backoff_delays[min(retry_count, len(backoff_delays) - 1)]
                await asyncio.sleep(delay)
                return await self._make_request(endpoint, params, retry_count + 1)

            logger.error(
                f"TmdbService {error_type} after all retries",
                extra={"endpoint": endpoint, "retry_count": retry_count}
            )
            cb.record_failure()
            raise httpx.HTTPStatusError(
                "TMDb API network error after retries",
                request=e.request,
                response=e.response if hasattr(e, "response") else None,
            ) from e

        except httpx.HTTPStatusError as e:
            # Non-2xx response from TMDb API - don't retry
            logger.error(
                "TmdbService HTTP error",
                extra={
                    "url": url,
                    "params": params,
                    "status_code": e.response.status_code,
                    "error": str(e),
                }
            )
            cb.record_failure()
            raise  # Re-raise for endpoint to handle

        except Exception as e:
            logger.error(
                "TmdbService unexpected error",
                extra={
                    "url": url,
                    "params": params,
                    "error": str(e),
                    "error_type": type(e).__name__,
                }
            )
            cb.record_failure()
            raise
    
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
        parsed_params = {}
        if params:
            # Parse query string to dict
            from urllib.parse import parse_qs
            parsed = parse_qs(params)
            parsed_params = {k: v[0] for k, v in parsed.items()}
        
        return await self._make_request(endpoint, parsed_params)
    
    @staticmethod
    def get_image_url(path: Optional[str], size: str = "original") -> Optional[str]:
        """Get full image URL from poster/backdrop path"""
        if not path:
            return None
        base_url = settings.TMDB_IMAGE_BASE_URL
        return f"{base_url}/{size}{path}"
