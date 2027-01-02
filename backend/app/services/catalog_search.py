"""Shared, explicit search contract for TMDb and AniList."""
import asyncio
from typing import Any, Optional

from fastapi import HTTPException


def catalog_items(payload: Any, source: str, requested_type: Optional[str]) -> tuple[list[dict], bool]:
    """Validate identity and type; distinguish intentional exclusion from damage."""
    if source == "tmdb":
        items = payload.get("results") if isinstance(payload, dict) else None
    else:
        items = payload
    if not isinstance(items, list):
        raise ValueError("Invalid provider result")
    valid = []
    malformed = False
    for item in items:
        if not isinstance(item, dict):
            malformed = True
            continue
        kind = item.get("media_type") or item.get("type") or requested_type
        if kind == "series":
            kind = "tv"
        # Explicitly excluded records are legitimate provider successes.
        if (source == "tmdb" and kind == "person") or item.get("adult") is True:
            continue
        allowed = {"movie", "tv"} if source == "tmdb" else {"anime", "manga"}
        title = item.get("title") or item.get("name")
        identity = item.get("id")
        if (not isinstance(kind, str) or kind not in allowed
                or (requested_type is not None and kind != requested_type)
                or type(identity) is not int or identity <= 0
                or not isinstance(title, str) or not title.strip()):
            malformed = True
            continue
        valid.append({**item, "title": title, "media_type": kind, "source": source})
    if malformed and not valid:
        raise ValueError("No verified catalogue records in malformed response")
    return valid, malformed


async def collect_search(tmdb, anilist, query: str, media_type: Optional[str], page: int) -> dict:
    """Return valid results and an explicit partial marker; never fake an empty success."""
    query = query.strip()
    if not query:
        raise HTTPException(status_code=422, detail="Empty search query")
    plans = []
    if media_type in (None, "all", "movie", "tv"):
        kind = None if media_type in (None, "all") else media_type
        plans.append(("tmdb", kind, tmdb))
    if media_type in (None, "all", "anime"):
        plans.append(("anilist", "anime", anilist))
    if media_type in (None, "all", "manga"):
        plans.append(("anilist", "manga", anilist))
    if not plans:
        raise HTTPException(status_code=422, detail="Unsupported content type")

    async def fetch(source, kind, service):
        response = await service.search(query, kind, page)
        return catalog_items(response, source, kind)

    responses = await asyncio.gather(
        *(fetch(source, kind, service) for source, kind, service in plans),
        return_exceptions=True,
    )
    failures = []
    incomplete = []
    results = {}
    for (source, kind, _), result in zip(plans, responses):
        if isinstance(result, BaseException):
            if isinstance(result, asyncio.CancelledError):
                raise result
            failures.append(f"{source}:{kind}" if kind else source)
            continue
        rows, malformed = result
        if malformed:
            incomplete.append(f"{source}:{kind}" if kind else source)
        for item in rows:
            results.setdefault((item["media_type"], item["id"]), item)
    if len(failures) == len(plans):
        raise HTTPException(status_code=503, detail="Catalogue search unavailable")
    return {
        "query": query,
        "results": list(results.values()),
        "total": len(results),
        "partial": bool(failures or incomplete),
        "unavailable_sources": failures,
        "incomplete_sources": incomplete,
    }


def _year(item: dict) -> Optional[int]:
    start = item.get("start_date")
    if isinstance(start, dict):
        value = start.get("year")
        return value if type(value) is int else None
    raw = item.get("release_date") or item.get("first_air_date")
    if isinstance(raw, str) and len(raw) >= 4 and raw[:4].isdigit():
        return int(raw[:4])
    return None


def _rating(item: dict) -> Optional[float]:
    raw = item.get("vote_average")
    maximum = 10
    if raw is None and item.get("source") == "anilist":
        raw = item.get("average_score")
        maximum = 100
    if type(raw) in (int, float) and 0 <= raw <= maximum:
        return raw * 10 / maximum
    return None


def _matches_genre(item: dict, requested: str) -> bool:
    requested = requested.strip().casefold()
    values = []
    for field in ("genres", "genre_ids"):
        genres = item.get(field)
        if not isinstance(genres, list):
            continue
        for genre in genres:
            if isinstance(genre, dict):
                values.extend((genre.get("id"), genre.get("name")))
            else:
                values.append(genre)
    return any(str(v).strip().casefold() == requested for v in values if v is not None)


def apply_search_filters(
    items: list[dict],
    genre: Optional[str],
    year: Optional[int],
    min_rating: Optional[float],
) -> list[dict]:
    """Only include records with evidence satisfying every requested filter."""
    result = []
    for item in items:
        if genre and not _matches_genre(item, genre):
            continue
        if year is not None and _year(item) != year:
            continue
        if min_rating is not None:
            rating = _rating(item)
            if rating is None or rating < min_rating:
                continue
        result.append(item)
    return result
