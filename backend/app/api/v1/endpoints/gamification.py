"""
Collect Story - Gamification Endpoints
XP, levels, badges, streaks, and leaderboards
"""

from datetime import datetime, timezone
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field

from app.core.security import get_current_user
from app.core.firebase import (
    get_db_service,
    calculate_level,
    xp_for_next_level,
    xp_progress_in_level,
    get_firestore_client,
)
from app.services.gamification_service import GamificationService

router = APIRouter()
gamification_service = GamificationService()


# ─────────────────────────────────────────────────────────────────────────
# Server-authoritative gamification (P5)
# ─────────────────────────────────────────────────────────────────────────
# These endpoints mutate `users/{uid}` directly so the **server** owns the
# XP / level / streak truth. The Flutter client should migrate from
# direct Firestore writes (lib/data/services/gamification_engine.dart) to
# calling these endpoints. Until that migration is complete, both code
# paths produce the same data shape (idempotent transactions).

# Mirror of the canonical XP curve used in Flutter
# (FirestoreUserService.xpForLevel) and the existing Firestore helpers.

_LEVEL_TITLES = [
    (1, "Beginner Watcher"),
    (5, "Cinema Explorer"),
    (10, "Movie Archivist"),
    (15, "Series Master"),
    (20, "Master Collector"),
    (25, "Cinema Legend"),
    (30, "Ultimate Collector"),
    (50, "Immortel du Cinéma"),
]


def _title_for_level(level: int) -> str:
    current = _LEVEL_TITLES[0][1]
    for threshold, title in _LEVEL_TITLES:
        if level >= threshold:
            current = title
    return current


def _level_for_xp(total_xp: int) -> int:
    level = 1
    # XP(n) = round(100 * n * 1.5)
    while round(100 * (level + 1) * 1.5) <= total_xp:
        level += 1
    return level


class AwardXpRequest(BaseModel):
    amount: int = Field(..., ge=1, le=10_000)
    source: Optional[str] = Field(default=None, max_length=64)


class AwardXpResponse(BaseModel):
    previous_xp: int
    new_xp: int
    previous_level: int
    new_level: int
    leveled_up: bool


@router.post("/award-xp", response_model=AwardXpResponse)
async def award_xp(
    body: AwardXpRequest,
    current_user: dict = Depends(get_current_user),
):
    """Atomically add XP to the current user and recompute level.

    Server-authoritative version of `FirestoreUserService.incrementXp`.
    Uses a Firestore transaction so concurrent calls don't lose updates.
    """
    from google.cloud import firestore as gcf  # lazy: only when endpoint hit

    uid = current_user["id"]
    client = get_firestore_client()
    ref = client.collection("users").document(uid)

    @gcf.transactional
    def _txn(tx):
        snap = ref.get(transaction=tx)
        data = snap.to_dict() or {}
        prev_xp = int(data.get("totalXp") or 0)
        prev_level = int(data.get("currentLevel") or 1)
        new_xp = prev_xp + body.amount
        new_level = _level_for_xp(new_xp)
        tx.set(
            ref,
            {
                "totalXp": new_xp,
                "currentLevel": new_level,
                "levelTitle": _title_for_level(new_level),
                "lastActivityDate": gcf.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        return AwardXpResponse(
            previous_xp=prev_xp,
            new_xp=new_xp,
            previous_level=prev_level,
            new_level=new_level,
            leveled_up=new_level > prev_level,
        )

    return _txn(client.transaction())


class RecordActivityResponse(BaseModel):
    previous_streak: int
    new_streak: int
    longest_streak: int
    counted_today: bool


@router.post("/record-activity", response_model=RecordActivityResponse)
async def record_activity(current_user: dict = Depends(get_current_user)):
    """Update the user's daily streak (server-authoritative).

    Rules mirror `FirestoreUserService.recordActivity`:
        same day  → no-op
        yesterday → streak += 1, longestStreak = max(...)
        older     → streak resets to 1
    """
    from google.cloud import firestore as gcf

    uid = current_user["id"]
    client = get_firestore_client()
    ref = client.collection("users").document(uid)

    @gcf.transactional
    def _txn(tx):
        snap = ref.get(transaction=tx)
        data = snap.to_dict() or {}
        prev_streak = int(data.get("currentStreak") or 0)
        prev_longest = int(data.get("longestStreak") or 0)
        last = data.get("lastActivityDate")
        last_dt: Optional[datetime] = None
        if hasattr(last, "to_datetime"):
            last_dt = last.to_datetime()
        elif isinstance(last, datetime):
            last_dt = last

        now = datetime.now(timezone.utc)
        today = now.date()
        if last_dt is not None:
            diff = (today - last_dt.date()).days
            if diff == 0:
                tx.set(
                    ref,
                    {"lastActivityDate": gcf.SERVER_TIMESTAMP},
                    merge=True,
                )
                return RecordActivityResponse(
                    previous_streak=prev_streak,
                    new_streak=prev_streak,
                    longest_streak=prev_longest,
                    counted_today=True,
                )
            new_streak = prev_streak + 1 if diff == 1 else 1
        else:
            new_streak = 1

        new_longest = max(prev_longest, new_streak)
        tx.set(
            ref,
            {
                "currentStreak": new_streak,
                "longestStreak": new_longest,
                "lastActivityDate": gcf.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        return RecordActivityResponse(
            previous_streak=prev_streak,
            new_streak=new_streak,
            longest_streak=new_longest,
            counted_today=False,
        )

    return _txn(client.transaction())


@router.get("/stats")
async def get_my_gamification_stats(current_user: dict = Depends(get_current_user)):
    """Get user's gamification stats"""
    db = get_db_service()
    stats = db.get_user_stats(current_user["id"])
    
    if not stats:
        # Initialize stats
        stats = {
            "userId": current_user["id"],
            "totalXp": 0,
            "currentLevel": 1,
            "createdAt": "__server_timestamp__"
        }
        db.update_user_stats(current_user["id"], stats)
    
    # Calculate progress
    total_xp = stats.get("totalXp", 0)
    current_level = stats.get("currentLevel", 1)
    next_level_xp = xp_for_next_level(current_level)
    progress = xp_progress_in_level(total_xp, current_level)
    
    return {
        "total_xp": total_xp,
        "current_level": current_level,
        "next_level_xp": next_level_xp,
        "level_progress": progress,
        "badges": stats.get("badges", []),
        "achievements": stats.get("achievements", [])
    }


@router.get("/streak")
async def get_my_streak(current_user: dict = Depends(get_current_user)):
    """Get user's current streak"""
    db = get_db_service()
    streak = db.get_user_streak(current_user["id"])
    
    if not streak:
        streak = {
            "userId": current_user["id"],
            "currentStreak": 0,
            "longestStreak": 0,
            "lastActivity": None
        }
    
    return streak


@router.get("/leaderboard")
async def get_leaderboard(limit: int = 100, current_user: dict = Depends(get_current_user)):
    """Get global leaderboard"""
    # This would query the leaderboard collection
    return {
        "leaderboard": [],
        "my_rank": None
    }


@router.get("/badges")
async def get_available_badges(current_user: dict = Depends(get_current_user)):
    """Get all available badges"""
    badges = gamification_service.get_all_badges()
    return {"badges": badges}


@router.get("/badges/my")
async def get_my_badges(current_user: dict = Depends(get_current_user)):
    """Get user's earned badges"""
    db = get_db_service()
    stats = db.get_user_stats(current_user["id"])
    return {"badges": stats.get("badges", [])}


@router.post("/quiz/complete")
async def complete_quiz(
    quiz_id: str,
    score: int,
    correct_answers: int,
    total_questions: int,
    current_user: dict = Depends(get_current_user)
):
    """Complete a quiz and award XP"""
    result = await gamification_service.complete_quiz(
        current_user["id"],
        quiz_id,
        score,
        correct_answers,
        total_questions
    )
    return result
