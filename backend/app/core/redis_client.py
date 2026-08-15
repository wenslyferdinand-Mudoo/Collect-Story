"""
Collect Story - Redis Client
Singleton async Redis client with graceful fallback.
"""

from typing import Optional

import redis.asyncio as redis

from app.core.config import settings

_redis_client: Optional[redis.Redis] = None


def get_redis_client() -> Optional[redis.Redis]:
    """Get or create the async Redis client singleton.

    Returns None if no REDIS_URL is configured (should not happen in dev/prod
    but makes the helper safe for local unit tests without Redis).
    """
    global _redis_client
    if _redis_client is None and settings.REDIS_URL:
        _redis_client = redis.from_url(
            settings.REDIS_URL,
            decode_responses=True,
        )
    return _redis_client


async def close_redis_client() -> None:
    """Close the async Redis client if it was opened."""
    global _redis_client
    if _redis_client is not None:
        await _redis_client.close()
        _redis_client = None


async def redis_ping() -> bool:
    """Ping Redis and return True if it is reachable."""
    client = get_redis_client()
    if client is None:
        return False
    try:
        return await client.ping()
    except Exception:
        return False
