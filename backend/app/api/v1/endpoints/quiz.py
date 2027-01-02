"""Quiz API. Correct answers are only read and scored on the server."""
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from starlette.concurrency import run_in_threadpool
from pydantic import BaseModel, Field, StrictInt

from app.core.security import get_current_firebase_user
from app.core.firebase import get_firestore_client
from app.services.authoritative_gamification import complete_verified_quiz, QUIZ_XP_MAX

router = APIRouter()


class QuizQuestion(BaseModel):
    id: str
    question: str
    options: List[str]
    correct_answer: int
    type: str
    difficulty: str


class Quiz(BaseModel):
    id: str
    title: str
    description: Optional[str] = None
    content_id: str
    content_type: str
    questions: List[QuizQuestion]
    total_questions: int
    time_limit: Optional[int] = None


class QuizSubmission(BaseModel):
    answers: List[StrictInt] = Field(..., min_length=1, max_length=100)
    time_taken: int = Field(default=0, ge=0, le=86400)


def _page(collection, limit: int, cursor: Optional[str]):
    query = collection.order_by("__name__")
    if cursor is not None:
        if cursor in (".", "..") or "/" in cursor or any(ord(ch) < 32 for ch in cursor):
            raise HTTPException(status_code=400, detail="Invalid quiz cursor")
        anchor = collection.document(cursor).get(timeout=2, retry=None)
        if not anchor.exists:
            raise HTTPException(status_code=400, detail="Invalid quiz cursor")
        query = query.start_after(anchor)
    docs = list(query.limit(limit + 1).stream(timeout=5, retry=None))
    has_more = len(docs) > limit
    page = docs[:limit]
    return page, has_more, page[-1].id if has_more else None


def _text(value):
    return value if isinstance(value, str) else None


def _count(value, maximum=None):
    if type(value) is not int or value < 0 or (maximum is not None and value > maximum):
        return None
    return value


def _catalog_page(uid, limit, cursor):
    docs, has_more, next_cursor = _page(get_firestore_client().collection("quizzes"), limit, cursor)
    quizzes = []
    for doc in docs:
        data = doc.to_dict() or {}
        questions = data.get("questions")
        count = len(questions) if isinstance(questions, list) else None
        quizzes.append({
            "id": doc.id,
            "title": _text(data.get("title")),
            "description": _text(data.get("description")),
            "content_id": _text(data.get("content_id")),
            "content_type": _text(data.get("content_type")),
            "total_questions": count,
            "available": (
                count is not None and 1 <= count <= 100
                and bool(_text(data.get("content_id"))) and bool(_text(data.get("content_type")))
            ),
            "max_xp": QUIZ_XP_MAX,
            "category_label": _text(data.get("category_label")),
            "difficulty_level": _text(data.get("difficulty_level")),
            "estimated_minutes": _count(data.get("estimated_minutes")),
            "tmdb_id": _count(data.get("tmdb_id")),
        })
    return {"userId": uid, "quizzes": quizzes, "has_more": has_more, "next_cursor": next_cursor}


def _history_page(uid, limit, cursor):
    collection = get_firestore_client().collection("userQuizResults").document(uid).collection("results")
    docs, has_more, next_cursor = _page(collection, limit, cursor)
    attempts = []
    for doc in docs:
        data = doc.to_dict() or {}
        confirmed_identity = data.get("quizId", doc.id) == doc.id
        attempts.append({
            "quiz_id": doc.id,
            "score": _count(data.get("score"), 100) if confirmed_identity else None,
            "correct_answers": _count(data.get("correctAnswers"), 100) if confirmed_identity else None,
            "total_questions": _count(data.get("totalQuestions"), 100) if confirmed_identity else None,
            "xp_earned": _count(data.get("xpEarned")) if confirmed_identity else None,
            "max_combo": _count(data.get("maxCombo"), 100) if confirmed_identity else None,
            "completed_at": data.get("completedAt") if confirmed_identity else None,
        })
    return {"userId": uid, "attempts": attempts, "has_more": has_more, "next_cursor": next_cursor}


@router.get("/available")
async def get_available_quizzes(
    limit: int = Query(default=50, ge=1, le=100),
    cursor: Optional[str] = Query(default=None, min_length=1, max_length=128),
    current_user: dict = Depends(get_current_firebase_user),
):
    return await run_in_threadpool(_catalog_page, current_user["id"], limit, cursor)


@router.get("/history")
async def get_quiz_history(
    limit: int = Query(default=50, ge=1, le=100),
    cursor: Optional[str] = Query(default=None, min_length=1, max_length=128),
    current_user: dict = Depends(get_current_firebase_user),
):
    return await run_in_threadpool(_history_page, current_user["id"], limit, cursor)


@router.get("/{quiz_id}")
async def get_quiz(quiz_id: str, current_user: dict = Depends(get_current_firebase_user)):
    snapshot = get_firestore_client().collection("quizzes").document(quiz_id).get()
    if not snapshot.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz not found")
    data = snapshot.to_dict() or {}
    raw_questions = data.get("questions")
    if not isinstance(raw_questions, list) or not 1 <= len(raw_questions) <= 100:
        raise HTTPException(status_code=422, detail="Quiz is unavailable")
    questions = []
    for question in raw_questions:
        if not isinstance(question, dict):
            raise HTTPException(status_code=422, detail="Quiz is unavailable")
        options = question.get("options")
        answer = question.get("correct_answer")
        if (not isinstance(question.get("question"), str)
                or not question["question"].strip()
                or not isinstance(options, list) or not options
                or not all(isinstance(option, str) and option.strip() for option in options)
                or type(answer) is not int or not 0 <= answer < len(options)):
            raise HTTPException(status_code=422, detail="Quiz is unavailable")
        questions.append({
            key: question[key] for key in ("id", "question", "options", "type", "difficulty")
            if key == "options" or isinstance(question.get(key), str)
        })
    return {
        "userId": current_user["id"],
        "id": snapshot.id,
        "title": data.get("title"),
        "description": data.get("description"),
        "content_id": data.get("content_id"),
        "content_type": data.get("content_type"),
        "category_label": data.get("category_label"),
        "difficulty_level": data.get("difficulty_level"),
        "estimated_minutes": data.get("estimated_minutes"),
        "questions": questions,
        "total_questions": len(questions),
        "time_limit": data.get("time_limit"),
    }


@router.post("/generate")
async def generate_quiz(
    content_id: str,
    content_type: str,
    num_questions: int = 10,
    current_user: dict = Depends(get_current_firebase_user),
):
    raise HTTPException(
        status_code=status.HTTP_501_NOT_IMPLEMENTED,
        detail="Quiz generation is not implemented; no unverified quiz can award XP.",
    )


@router.post("/{quiz_id}/submit")
async def submit_quiz(
    quiz_id: str,
    submission: QuizSubmission,
    current_user: dict = Depends(get_current_firebase_user),
):
    try:
        result = complete_verified_quiz(current_user["id"], quiz_id, submission.answers)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    if result is None:
        raise HTTPException(status_code=404, detail="Quiz not found")
    return {**result, "userId": current_user["id"], "time_taken": submission.time_taken}
