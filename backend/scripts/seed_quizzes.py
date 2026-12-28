"""Seed Firestore ``quizzes`` collection from the Kotlin reference catalog.

Parses ``QuizCatalogData.kt`` (collect-story-android reference repo) and
upserts one Firestore document per quiz so the backend can score submissions
authoritatively (``/api/v1/quiz/*`` endpoints).

Usage:
    venv/Scripts/python scripts/seed_quizzes.py \
        --catalog "C:/path/to/QuizCatalogData.kt" [--dry-run]
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.core.firebase import get_firestore_client  # noqa: E402

# Known TMDB ids for catalog entries (enables "Lancer le Quiz" from media
# details). Entries without a confident TMDB mapping stay unset.
TMDB_ID_BY_CONTENT_ID = {
    "dune-part-two": 693134,
    "interstellar": 157336,
    "blade-runner-2049": 335984,
    "your-name": 372058,
    "inception": 27205,
    "the-last-of-us": 100088,
    "stranger-things": 66732,
    "attack-on-titan": 1429,
    "demon-slayer": 85937,
    "anatomie-dune-chute": 915935,
    "arcane": 94605,
}

_STR = r'"(?:[^"\\]|\\.)*"'


def _str_field(block: str, name: str) -> str | None:
    match = re.search(rf'{name}\s*=\s*({_STR})', block)
    if not match:
        return None
    raw = match.group(1)[1:-1]
    return raw.replace('\\"', '"').replace("\\'", "'")


def _int_field(block: str, name: str) -> int | None:
    match = re.search(rf'{name}\s*=\s*(\d+)', block)
    return int(match.group(1)) if match else None


def _unquote_all(text: str) -> list[str]:
    return [m[1:-1].replace('\\"', '"') for m in re.findall(_STR, text)]


def parse_catalog(source: str) -> list[dict]:
    """Extract quizzes from the Kotlin ``QuizCatalogData`` source."""
    quizzes = []
    # Quiz blocks start with 8-space indented `Quiz(`; QuizQuestion blocks are
    # nested deeper, so split on the exact marker.
    quiz_blocks = re.split(r'\n\s{8}Quiz\(\n', source)[1:]
    for block in quiz_blocks:
        quiz = {
            "id": _str_field(block, "id"),
            "title": _str_field(block, "title"),
            "description": _str_field(block, "description"),
            "content_id": _str_field(block, "contentId"),
            "content_type": _str_field(block, "contentType"),
            "category_label": _str_field(block, "categoryLabel"),
            "difficulty_level": _str_field(block, "difficultyLevel"),
            "estimated_minutes": _int_field(block, "estimatedMinutes"),
            "questions": [],
        }
        tmdb_id = TMDB_ID_BY_CONTENT_ID.get(quiz["content_id"] or "")
        if tmdb_id is not None:
            quiz["tmdb_id"] = tmdb_id

        for q_match in re.finditer(
            r'QuizQuestion\((.*?)\n\s{16}\)', block, re.DOTALL
        ):
            q = q_match.group(1)
            options_match = re.search(
                r'options\s*=\s*listOf\((.*?)\)\s*,?\s*\n\s*correctAnswerIndex',
                q,
                re.DOTALL,
            )
            options = _unquote_all(options_match.group(1)) if options_match else []
            quiz["questions"].append({
                "id": _str_field(q, "id"),
                "question": _str_field(q, "question"),
                "options": options,
                "correct_answer": _int_field(q, "correctAnswerIndex"),
                "type": _str_field(q, "type") or "single_choice",
                "difficulty": _str_field(q, "difficulty"),
                "explanation": _str_field(q, "explanation"),
            })
        quizzes.append(quiz)
    return quizzes


def validate(quizzes: list[dict]) -> list[str]:
    errors = []
    for quiz in quizzes:
        if not quiz["id"] or not quiz["title"]:
            errors.append(f"quiz missing id/title: {quiz}")
        if not quiz["questions"]:
            errors.append(f"{quiz['id']}: no questions")
        for i, q in enumerate(quiz["questions"]):
            if q["correct_answer"] is None or not (0 <= q["correct_answer"] < len(q["options"])):
                errors.append(f"{quiz['id']} q{i}: invalid correct_answer/options")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", required=True, help="Path to QuizCatalogData.kt")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    source = Path(args.catalog).read_text(encoding="utf-8")
    quizzes = parse_catalog(source)
    errors = validate(quizzes)
    for error in errors:
        print(f"ERROR: {error}")
    if errors:
        return 1

    print(f"Parsed {len(quizzes)} quizzes "
          f"({sum(len(q['questions']) for q in quizzes)} questions)")
    if args.dry_run:
        for quiz in quizzes:
            print(f"  {quiz['id']:<22} {quiz['content_type']:<6} "
                  f"{len(quiz['questions'])}q  tmdb={quiz.get('tmdb_id', '-')}")
        return 0

    collection = get_firestore_client().collection("quizzes")
    for quiz in quizzes:
        collection.document(quiz["id"]).set(quiz)
        print(f"upserted {quiz['id']} ({len(quiz['questions'])} questions)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
