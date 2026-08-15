"""
Collect Story - Viewing History Endpoints
Tracks every time a user watches or reads a piece of content.
"""

from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field

from app.core.firebase import get_db_service
from app.core.security import get_current_user

router = APIRouter()


class ViewingHistoryEntry(BaseModel):
    contentId: str
    contentType: str
    title: str
    posterPath: Optional[str] = None
    viewingDate: Optional[str] = None  # ISO date or period label
    viewingContext: Optional[str] = None
    memoryTag: Optional[str] = None  # childhood / adolescence / adulthood
    emotionalReactions: List[str] = Field(default_factory=list)
    personalNote: Optional[str] = None
    score: Optional[int] = None  # 1-10 or 1-5 mapped by client
    impactScore: Optional[int] = None  # 0-100


class ViewingHistoryUpdate(BaseModel):
    viewingDate: Optional[str] = None
    viewingContext: Optional[str] = None
    memoryTag: Optional[str] = None
    emotionalReactions: Optional[List[str]] = None
    personalNote: Optional[str] = None
    score: Optional[int] = None
    impactScore: Optional[int] = None


@router.get("/")
async def get_viewing_history(
    content_id: Optional[str] = None,
    content_type: Optional[str] = None,
    limit: int = 100,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    return db.get_viewing_history(
        current_user["id"],
        content_id=content_id,
        content_type=content_type,
        limit=limit,
    )


@router.post("/")
async def add_viewing_history(
    entry: ViewingHistoryEntry,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    data = entry.dict()
    data["createdAt"] = datetime.utcnow().isoformat()
    result = db.create_viewing_history(current_user["id"], data)
    return result


@router.put("/{entry_id}")
async def update_viewing_history(
    entry_id: str,
    updates: ViewingHistoryUpdate,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    existing = db.db.collection("viewingHistory").document(entry_id).get().to_dict()
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Entry not found",
        )
    result = db.update_viewing_history(entry_id, updates.dict(exclude_unset=True))
    return result


@router.delete("/{entry_id}")
async def delete_viewing_history(
    entry_id: str,
    current_user: dict = Depends(get_current_user),
):
    db = get_db_service()
    existing = db.db.collection("viewingHistory").document(entry_id).get().to_dict()
    if not existing or existing.get("userId") != current_user["id"]:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Entry not found",
        )
    db.delete_viewing_history(entry_id)
    return {"message": "Entry deleted"}
