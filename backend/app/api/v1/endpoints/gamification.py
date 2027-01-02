"""Firebase-authenticated, server-authoritative gamification endpoints."""
from typing import List
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from app.core.security import get_current_firebase_user
from app.core.firebase import get_firestore_client
from app.services.gamification_service import GamificationService
from app.services.authoritative_gamification import (
    badge_progress,
    evaluate_badges_after_commit,
    complete_verified_quiz,
    get_xp_history,
    record_activity as record_user_activity,
    xp_for_level,
    level_for_xp,
    profile_counter,
    profile_badges,
)

router = APIRouter()
gamification_service = GamificationService()


class QuizCompletionRequest(BaseModel):
    answers: List[int] = Field(..., min_length=1, max_length=100)


def _read_profile(uid: str) -> dict:
    snapshot = get_firestore_client().collection("users").document(uid).get()
    if not snapshot.exists:
        raise HTTPException(status_code=404, detail="Profile not found")
    return snapshot.to_dict() or {}


@router.get("/stats")
async def get_my_gamification_stats(current_user: dict = Depends(get_current_firebase_user)):
    uid = current_user["id"]
    stats = await run_in_threadpool(_read_profile, uid)
    total_xp = profile_counter(stats, "totalXp")
    current_level = profile_counter(stats, "currentLevel", level_for_xp(total_xp), minimum=1)
    next_level_xp = xp_for_level(current_level + 1)
    current_level_xp = 0 if current_level <= 1 else xp_for_level(current_level)
    return {
        "userId": uid,
        "total_xp": total_xp,
        "current_level": current_level,
        "level_title": stats.get("levelTitle", "Beginner Watcher"),
        "next_level_xp": next_level_xp,
        "level_progress": max(
            0.0,
            min(1.0, (total_xp - current_level_xp) / max(1, next_level_xp - current_level_xp)),
        ),
        "badges": profile_badges(stats),
        "badge_progress": badge_progress(stats),
        "current_streak": profile_counter(stats, "currentStreak", 0),
        "longest_streak": profile_counter(stats, "longestStreak", 0),
    }


@router.get("/streak")
async def get_my_streak(current_user: dict = Depends(get_current_firebase_user)):
    data = await run_in_threadpool(_read_profile, current_user["id"])
    current = profile_counter(data, "currentStreak", 0)
    longest = profile_counter(data, "longestStreak", 0)
    last_activity = data.get("lastActivityDate")
    return {
        "userId": current_user["id"],
        "current_streak": current,
        "longest_streak": longest,
        "last_activity_date": last_activity,
        "currentStreak": current,
        "longestStreak": longest,
        "lastActivity": last_activity,
    }


@router.post("/record-activity")
async def record_activity(current_user: dict = Depends(get_current_firebase_user)):
    streak = await run_in_threadpool(record_user_activity, current_user["id"])
    badges, badge_status = await run_in_threadpool(evaluate_badges_after_commit, current_user["id"])
    return {
        **streak,
        "userId": current_user["id"],
        "previous_streak": streak["previousStreak"],
        "new_streak": streak["currentStreak"],
        "current_streak": streak["currentStreak"],
        "longest_streak": streak["longestStreak"],
        "counted_today": streak["countedToday"],
        "next_activity_check_at": streak["nextActivityCheckAt"],
        "new_badges": badges,
        "badge_status": badge_status,
    }


@router.get("/xp-history")
async def read_xp_history(
    limit: int = Query(default=50, ge=1, le=100),
    current_user: dict = Depends(get_current_firebase_user),
):
    return {"userId": current_user["id"], "events": await run_in_threadpool(get_xp_history, current_user["id"], limit)}


@router.get("/leaderboard")
async def get_leaderboard(
    limit: int = Query(default=100, ge=1, le=100),
    current_user: dict = Depends(get_current_firebase_user),
):
    return {"leaderboard": [], "my_rank": None}


@router.get("/badges")
async def get_available_badges(current_user: dict = Depends(get_current_firebase_user)):
    return {"badges": gamification_service.get_all_badges()}


@router.get("/badges/my")
async def get_my_badges(current_user: dict = Depends(get_current_firebase_user)):
    data = await run_in_threadpool(_read_profile, current_user["id"])
    return {"userId": current_user["id"], "badges": profile_badges(data)}


@router.post("/quiz/complete")
async def complete_quiz(
    body: QuizCompletionRequest,
    quiz_id: str = Query(..., min_length=1, max_length=128),
    current_user: dict = Depends(get_current_firebase_user),
):
    try:
        result = await run_in_threadpool(complete_verified_quiz, current_user["id"], quiz_id, body.answers)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    if result is None:
        raise HTTPException(status_code=404, detail="Quiz not found")
    return {**result, "userId": current_user["id"]}
