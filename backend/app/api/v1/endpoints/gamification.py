"""
Collect Story - Gamification Endpoints
XP, levels, badges, streaks, and leaderboards
"""

from fastapi import APIRouter, Depends, HTTPException, status
from typing import List

from app.core.security import get_current_user
from app.core.firebase import get_db_service, calculate_level, xp_for_next_level, xp_progress_in_level
from app.services.gamification_service import GamificationService

router = APIRouter()
gamification_service = GamificationService()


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
