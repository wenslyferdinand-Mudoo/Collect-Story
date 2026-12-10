"""
Collect Story - Gamification Endpoints
Read and mutate authoritative gamification data through the backend.
"""

from datetime import datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status

from app.core.security import get_current_user
from app.core.firebase import get_db_service, get_firestore_client
from app.services.gamification_service import GamificationService

router = APIRouter()
gamification_service = GamificationService()


def _level_progress(total_xp: int, current_level: int) -> tuple[int, float]:
    current_threshold = 0 if current_level <= 1 else round(100 * current_level * 1.5)
    next_threshold = round(100 * (current_level + 1) * 1.5)
    span = max(1, next_threshold - current_threshold)
    progress = max(0.0, min(1.0, (total_xp - current_threshold) / span))
    return next_threshold, progress


@router.post("/award-xp", status_code=status.HTTP_410_GONE)
async def award_xp_is_disabled(current_user: dict = Depends(get_current_user)):
    """Client-supplied XP amounts are not an authorized business event."""
    raise HTTPException(
        status_code=status.HTTP_410_GONE,
        detail="Direct XP awards are disabled. XP is calculated from verified backend events.",
    )


@router.post("/record-activity")
async def record_activity(current_user: dict = Depends(get_current_user)):
    """Record at most one daily streak transition for the authenticated user."""
    from google.cloud import firestore as gcf

    uid = current_user["id"]
    client = get_firestore_client()
    user_ref = client.collection("users").document(uid)
    legacy_ref = client.collection("streaks").document(uid)
    legacy_stats_ref = client.collection("userStats").document(uid)

    @gcf.transactional
    def _txn(transaction):
        user_snapshot = user_ref.get(transaction=transaction)
        legacy_snapshot = legacy_ref.get(transaction=transaction)
        legacy_stats_snapshot = legacy_stats_ref.get(transaction=transaction)
        user = user_snapshot.to_dict() or {}
        legacy = legacy_snapshot.to_dict() or {}
        legacy_stats = legacy_stats_snapshot.to_dict() or {}

        previous_streak = max(
            int(user.get("currentStreak") or 0),
            int(legacy.get("currentStreak") or 0),
        )
        previous_longest = max(
            int(user.get("longestStreak") or 0),
            int(legacy.get("longestStreak") or 0),
        )
        last = user.get("lastActivityDate") or legacy.get("lastActivity")
        last_dt: Optional[datetime] = None
        if hasattr(last, "to_datetime"):
            last_dt = last.to_datetime()
        elif isinstance(last, datetime):
            last_dt = last
        elif isinstance(last, str):
            try:
                last_dt = datetime.fromisoformat(last.replace("Z", "+00:00"))
            except ValueError:
                last_dt = None

        now = datetime.now(timezone.utc)
        if last_dt is not None:
            if last_dt.tzinfo is None:
                last_dt = last_dt.replace(tzinfo=timezone.utc)
            day_difference = (now.date() - last_dt.astimezone(timezone.utc).date()).days
        else:
            day_difference = None

        if day_difference == 0:
            new_streak = previous_streak
            longest_streak = previous_longest
            counted_today = True
        else:
            new_streak = previous_streak + 1 if day_difference == 1 else 1
            longest_streak = max(previous_longest, new_streak)
            counted_today = False

        badges = list(user.get("badges") or [])
        known_badges = {
            badge.get("id") for badge in badges if isinstance(badge, dict)
        }
        for legacy_badge in legacy_stats.get("badges") or []:
            if (
                isinstance(legacy_badge, dict)
                and legacy_badge.get("id") not in known_badges
            ):
                badges.append(legacy_badge)
                known_badges.add(legacy_badge.get("id"))

        eligible_badges = []
        if new_streak >= 7:
            eligible_badges.append("streak_7")
        if new_streak >= 30:
            eligible_badges.append("consistency_master")
        if new_streak >= 365:
            eligible_badges.append("streak_365")

        badge_catalog = {
            badge["id"]: badge for badge in gamification_service.get_all_badges()
        }
        for badge_id in eligible_badges:
            badge = badge_catalog.get(badge_id)
            if badge and badge_id not in known_badges:
                badges.append(
                    {
                        "id": badge["id"],
                        "name": badge["name"],
                        "description": badge["description"],
                        "iconPath": badge["iconPath"],
                        "rarity": badge["rarity"],
                        "xpBonus": badge["xpBonus"],
                        "isUnlocked": True,
                        "unlockedAt": gcf.SERVER_TIMESTAMP,
                    }
                )
                known_badges.add(badge_id)

        updates = {
            "currentStreak": new_streak,
            "longestStreak": longest_streak,
            "lastActivityDate": gcf.SERVER_TIMESTAMP,
            "updatedAt": gcf.SERVER_TIMESTAMP,
        }
        if badges:
            updates["badges"] = badges

        transaction.set(user_ref, updates, merge=True)
        return {
            "previous_streak": previous_streak,
            "new_streak": new_streak,
            "longest_streak": longest_streak,
            "counted_today": counted_today,
        }

    return _txn(client.transaction())


@router.get("/stats")
async def get_my_gamification_stats(current_user: dict = Depends(get_current_user)):
    """Read canonical user stats, falling back to legacy data during migration."""
    db = get_db_service()
    user = db.get_user_doc(current_user["id"]) or {}
    legacy = db.get_user_stats(current_user["id"]) or {}

    total_xp = max(
        int(user.get("totalXp") or 0),
        int(legacy.get("totalXp") or 0),
    )
    current_level = 1
    while round(100 * (current_level + 1) * 1.5) <= total_xp:
        current_level += 1
    next_level_xp, progress = _level_progress(total_xp, current_level)
    badges = list(user.get("badges") or [])
    known_badges = {item.get("id") for item in badges if isinstance(item, dict)}
    for legacy_badge in legacy.get("badges") or []:
        if isinstance(legacy_badge, dict) and legacy_badge.get("id") not in known_badges:
            badges.append(legacy_badge)
            known_badges.add(legacy_badge.get("id"))

    return {
        "total_xp": total_xp,
        "current_level": current_level,
        "next_level_xp": next_level_xp,
        "level_progress": progress,
        "badges": badges,
        "achievements": user.get("achievements", legacy.get("achievements", [])),
    }


@router.get("/streak")
async def get_my_streak(current_user: dict = Depends(get_current_user)):
    """Read canonical streak data, with a legacy fallback during migration."""
    db = get_db_service()
    user = db.get_user_doc(current_user["id"]) or {}
    legacy = db.get_user_streak(current_user["id"]) or {}
    return {
        "userId": current_user["id"],
        "currentStreak": max(
            int(user.get("currentStreak") or 0),
            int(legacy.get("currentStreak") or 0),
        ),
        "longestStreak": max(
            int(user.get("longestStreak") or 0),
            int(legacy.get("longestStreak") or 0),
        ),
        "lastActivityDate": user.get("lastActivityDate", legacy.get("lastActivity")),
    }


@router.get("/leaderboard")
async def get_leaderboard(limit: int = 100, current_user: dict = Depends(get_current_user)):
    """Get global leaderboard."""
    return {"leaderboard": [], "my_rank": None}


@router.get("/badges")
async def get_available_badges(current_user: dict = Depends(get_current_user)):
    """Get all available badges."""
    return {"badges": gamification_service.get_all_badges()}


@router.get("/badges/my")
async def get_my_badges(current_user: dict = Depends(get_current_user)):
    """Read earned badges from the canonical user document."""
    db = get_db_service()
    user = db.get_user_doc(current_user["id"]) or {}
    legacy = db.get_user_stats(current_user["id"]) or {}
    badges = list(user.get("badges") or [])
    known_badges = {item.get("id") for item in badges if isinstance(item, dict)}
    for legacy_badge in legacy.get("badges") or []:
        if isinstance(legacy_badge, dict) and legacy_badge.get("id") not in known_badges:
            badges.append(legacy_badge)
            known_badges.add(legacy_badge.get("id"))
    return {"badges": badges}


@router.post("/quiz/complete", status_code=status.HTTP_501_NOT_IMPLEMENTED)
async def complete_quiz_is_disabled(current_user: dict = Depends(get_current_user)):
    """Quiz scoring is not yet backed by a verifiable server-side attempt."""
    raise HTTPException(
        status_code=status.HTTP_501_NOT_IMPLEMENTED,
        detail="Quiz rewards are disabled until quiz attempts are stored and scored server-side.",
    )
