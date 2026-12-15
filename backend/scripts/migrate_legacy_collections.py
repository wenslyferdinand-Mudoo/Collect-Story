"""Migrate legacy root collections/{id} documents to users/{uid}/collection/{id}.

Safe by default: --dry-run is the default. --delete-legacy requires --apply and
removes a root document only after its canonical destination is confirmed.
"""
import argparse
from datetime import datetime
from typing import Any

from app.core.firebase import get_firestore_client


def canonical_item(
    user_id: str,
    legacy_id: str,
    data: dict[str, Any],
    document_create_time: datetime | None = None,
) -> tuple[str, dict[str, Any]]:
    content_type = str(data.get("contentType") or "").strip()
    content_id = str(data.get("contentId") or "").strip()
    if not user_id or not content_type or not content_id:
        raise ValueError(f"legacy document {legacy_id} lacks owner/content identity")
    item_id = f"{content_type}_{content_id}"
    memory_tags = data.get("memoryTags") or []
    memory_tag = data.get("memoryTag")
    if not memory_tag and isinstance(memory_tags, list) and memory_tags:
        memory_tag = memory_tags[0]

    # Older client payloads serialized FieldValue.serverTimestamp() as this
    # literal string. Never copy it into Firestore as a string value.
    added_at = data.get("addedAt")
    created_at = data.get("createdAt")
    has_server_timestamp_placeholder = (
        added_at == "__server_timestamp__"
        or created_at == "__server_timestamp__"
    )
    if added_at == "__server_timestamp__" or added_at is None:
        added_at = created_at
    if has_server_timestamp_placeholder and not isinstance(added_at, datetime):
        added_at = document_create_time
    if has_server_timestamp_placeholder and not isinstance(added_at, datetime):
        raise ValueError(
            f"legacy document {legacy_id} has no real timestamp to replace "
            "the __server_timestamp__ placeholder"
        )
    item = {
        "id": item_id,
        "userId": user_id,
        "contentId": content_id,
        "contentType": content_type,
        "title": data.get("title") or (data.get("content") or {}).get("title") or "",
        "posterPath": data.get("posterPath") or data.get("posterUrl"),
        "watchedDate": data.get("watchedDate"),
        "memoryTag": memory_tag,
        "rating": str(data["rating"]) if data.get("rating") is not None else None,
        "recommendations": data.get("recommendations") or [],
        "review": data.get("review") or data.get("notes"),
        "isFavorite": bool(data.get("isFavorite", False)),
        "watchlist": bool(data.get("watchlist", False)),
        "isRewatched": bool(data.get("isRewatched", False)),
        "rewatchCount": int(data.get("rewatchCount", 0) or 0),
        "addedAt": added_at,
        "updatedAt": data.get("updatedAt"),
    }
    return item_id, item


def matches_canonical(existing: dict[str, Any], expected: dict[str, Any]) -> bool:
    """Only treat an existing destination as migrated when payloads agree."""
    return all(existing.get(key) == value for key, value in expected.items())


def migrate(apply: bool = False, delete_legacy: bool = False) -> dict[str, int]:
    if delete_legacy and not apply:
        raise ValueError("--delete-legacy requires --apply")
    db = get_firestore_client()
    stats = {"scanned": 0, "ready": 0, "migrated": 0, "already_present": 0, "deleted": 0, "conflicts": 0}
    for legacy in db.collection("collections").stream():
        stats["scanned"] += 1
        data = legacy.to_dict() or {}
        user_id = str(data.get("userId") or "")
        try:
            item_id, item = canonical_item(
                user_id,
                legacy.id,
                data,
                document_create_time=legacy.create_time,
            )
        except (TypeError, ValueError):
            stats["conflicts"] += 1
            continue
        destination = db.collection("users").document(user_id).collection("collection").document(item_id)
        current = destination.get()
        if current.exists:
            existing = current.to_dict() or {}
            if not matches_canonical(existing, item):
                # Preserve both copies when any canonical field diverges; an
                # operator must reconcile the conflict before legacy deletion.
                stats["conflicts"] += 1
                continue
            stats["already_present"] += 1
        else:
            stats["ready"] += 1
            if apply:
                destination.create(item)
                stats["migrated"] += 1
        if apply and delete_legacy:
            # Re-read the destination before deleting the legacy source.
            verified = destination.get().to_dict() or {}
            if matches_canonical(verified, item):
                legacy.reference.delete()
                stats["deleted"] += 1
            else:
                stats["conflicts"] += 1
    return stats


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true", help="write canonical documents")
    parser.add_argument("--delete-legacy", action="store_true", help="delete root documents after verifying migration")
    args = parser.parse_args()
    print(migrate(apply=args.apply, delete_legacy=args.delete_legacy))


if __name__ == "__main__":
    main()
