"""Conservative migration of legacy gamification fields to users/{uid}.

Default mode is a read-only dry run. Use --apply only after reviewing every
conflict report and taking a verified backup. Legacy documents are not deleted.
"""
import argparse
import json

from app.core.firebase import get_firestore_client
from app.services.authoritative_gamification import level_for_xp, level_title, xp_for_level


def _integer(value, default=0):
    return int(value) if isinstance(value, (int, float)) else default


def build_migration(user_data, legacy_stats, legacy_streak):
    candidates = {
        "users.totalXp": _integer(user_data.get("totalXp"), -1),
        "users.xp": _integer(user_data.get("xp"), -1),
        "userStats.totalXp": _integer(legacy_stats.get("totalXp"), -1),
    }
    valid = [value for value in candidates.values() if value >= 0]
    level_candidates = {
        "users.currentLevel": _integer(user_data.get("currentLevel"), -1),
        "users.level": _integer(user_data.get("level"), -1),
        "userStats.currentLevel": _integer(legacy_stats.get("currentLevel"), -1),
    }
    valid_levels = [value for value in level_candidates.values() if value >= 1]
    total_xp = max(valid, default=-1)  # Never sum potentially duplicated ledgers.
    if total_xp < 0:
        inferred_level = max(valid_levels, default=1)
        total_xp = xp_for_level(inferred_level) if inferred_level > 1 else 0
    level = level_for_xp(total_xp)
    candidates.update(level_candidates)
    conflicts = (
        len(set(valid)) > 1
        or len(set(valid_levels)) > 1
        or any(candidate != level for candidate in valid_levels)
    )
    result = {
        "totalXp": total_xp,
        "currentLevel": level,
        "levelTitle": level_title(level),
    }
    if "badges" not in user_data and isinstance(legacy_stats.get("badges"), list):
        result["badges"] = legacy_stats["badges"]
    if "currentStreak" not in user_data:
        result["currentStreak"] = _integer(legacy_streak.get("currentStreak"))
    if "longestStreak" not in user_data:
        result["longestStreak"] = _integer(legacy_streak.get("longestStreak"))
    last_activity = user_data.get("lastActivityDate") or legacy_streak.get("lastActivity")
    if last_activity is not None and "lastActivityDate" not in user_data:
        result["lastActivityDate"] = last_activity
    return result, conflicts, candidates


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--dry-run", action="store_true",
        help="Read and print proposed changes (default).",
    )
    mode.add_argument(
        "--apply", action="store_true",
        help="Write proposed canonical fields; never deletes legacy docs.",
    )
    args = parser.parse_args()

    db = get_firestore_client()
    users = db.collection("users").stream()
    report = []
    applied_count = 0
    for user_snapshot in users:
        uid = user_snapshot.id
        user_data = user_snapshot.to_dict() or {}
        stats_snapshot = db.collection("userStats").document(uid).get()
        streak_snapshot = db.collection("streaks").document(uid).get()
        legacy_stats = stats_snapshot.to_dict() if stats_snapshot.exists else {}
        legacy_streak = streak_snapshot.to_dict() if streak_snapshot.exists else {}
        proposed, conflict, candidates = build_migration(
            user_data, legacy_stats or {}, legacy_streak or {}
        )
        report.append({
            "uid": uid,
            "conflict": conflict,
            "candidates": candidates,
            "proposed": proposed,
        })
        if args.apply and not conflict:
            db.collection("users").document(uid).set(proposed, merge=True)
            applied_count += 1

    print(json.dumps({
        "mode": "apply" if args.apply else "dry-run",
        "users_scanned": len(report),
        "conflicts_requiring_review": sum(1 for item in report if item["conflict"]),
        "documents_applied": applied_count,
        "results": report,
    }, default=str, indent=2))


if __name__ == "__main__":
    main()
