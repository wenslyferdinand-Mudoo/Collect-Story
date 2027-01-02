"""
Collect Story - Viewing History Endpoints
Tracks every time a user watches or reads a piece of content.
"""

from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, Query, Response
from pydantic import BaseModel, Field, field_validator

from app.core.firebase import get_db_service
from app.core.security import get_current_user

router = APIRouter()


def _validate_emotional_reactions(value):
    if value is None:
        return value
    if len(value) > 12:
        raise ValueError("at most 12 emotional reactions are allowed")
    if any(not isinstance(item, str) or not 1 <= len(item.strip()) <= 50 for item in value):
        raise ValueError("each emotional reaction must contain 1 to 50 characters")
    if len(set(value)) != len(value):
        raise ValueError("emotional reactions must be unique")
    return [item.strip() for item in value]


class ViewingHistoryEntry(BaseModel):
    clientRequestId: Optional[str] = Field(
        default=None, pattern=r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
    )
    contentId: str = Field(min_length=1, max_length=128)
    contentType: str = Field(min_length=1, max_length=20)
    title: str = Field(min_length=1, max_length=200)
    posterPath: Optional[str] = Field(default=None, max_length=2048)
    viewingDate: Optional[str] = Field(default=None, max_length=64)  # ISO date or period label
    viewingContext: Optional[str] = Field(default=None, max_length=100)
    emotionalReactions: List[str] = Field(default_factory=list, max_length=12)
    personalNote: Optional[str] = Field(default=None, max_length=500)
    score: Optional[int] = Field(default=None, ge=1, le=10)
    impactScore: Optional[int] = Field(default=None, ge=0, le=100)

    @field_validator("emotionalReactions")
    @classmethod
    def validate_reactions(cls, value):
        return _validate_emotional_reactions(value)


class ViewingHistoryUpdate(BaseModel):
    viewingDate: Optional[str] = Field(default=None, max_length=64)
    viewingContext: Optional[str] = Field(default=None, max_length=100)
    emotionalReactions: Optional[List[str]] = Field(default=None, max_length=12)
    personalNote: Optional[str] = Field(default=None, max_length=500)
    score: Optional[int] = Field(default=None, ge=1, le=10)
    impactScore: Optional[int] = Field(default=None, ge=0, le=100)

    @field_validator("emotionalReactions")
    @classmethod
    def validate_reactions(cls, value):
        return _validate_emotional_reactions(value)


@router.get("/")
def get_viewing_history(
    response: Response,
    content_id: Optional[str] = Query(default=None, min_length=1, max_length=128),
    content_type: Optional[str] = Query(default=None, min_length=1, max_length=20),
    limit: int = Query(default=100, ge=1, le=100),
    start_after: Optional[str] = Query(default=None, min_length=1, max_length=128),
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    page = db.get_viewing_history(
        current_user["id"],
        content_id=content_id,
        content_type=content_type,
        limit=limit,
        start_after=start_after,
    )
    # Preserve the legacy JSON array, convey pagination separately.
    response.headers["X-History-Has-More"] = "true" if page["has_more"] else "false"
    if page["next_cursor"] is not None:
        response.headers["X-History-Next-Cursor"] = page["next_cursor"]
    return page["entries"]


@router.post("/")
def add_viewing_history(
    entry: ViewingHistoryEntry,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    data = entry.model_dump(exclude={"clientRequestId"})
    data["createdAt"] = datetime.utcnow().isoformat()
    result = db.create_viewing_history(current_user["id"], data, client_request_id=entry.clientRequestId)
    return result


@router.put("/{entry_id}")
def update_viewing_history(
    entry_id: str,
    updates: ViewingHistoryUpdate,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    return db.update_viewing_history(
        current_user["id"], entry_id, updates.model_dump(exclude_unset=True),
    )


@router.delete("/{entry_id}")
def delete_viewing_history(
    entry_id: str,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    return db.delete_viewing_history(current_user["id"], entry_id)
