"""Quiz API. Correct answers are only read and scored on the server."""
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field

from app.core.security import get_current_firebase_user
from app.core.firebase import get_firestore_client
from app.services.authoritative_gamification import complete_verified_quiz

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
    answers: List[int] = Field(..., min_length=1, max_length=100)
    time_taken: int = Field(default=0, ge=0, le=86400)


@router.get("/available")
async def get_available_quizzes(current_user: dict = Depends(get_current_firebase_user)):
    docs = get_firestore_client().collection("quizzes").stream()
    quizzes = []
    for doc in docs:
        data = doc.to_dict() or {}
        quizzes.append({
            "id": doc.id,
            "title": data.get("title"),
            "description": data.get("description"),
            "content_id": data.get("content_id"),
            "content_type": data.get("content_type"),
            "total_questions": len(data.get("questions", [])),
        })
    return {"quizzes": quizzes}


@router.get("/{quiz_id}")
async def get_quiz(quiz_id: str, current_user: dict = Depends(get_current_firebase_user)):
    snapshot = get_firestore_client().collection("quizzes").document(quiz_id).get()
    if not snapshot.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz not found")
    data = snapshot.to_dict() or {}
    questions = []
    for question in data.get("questions", []):
        if isinstance(question, dict):
            questions.append({
                key: value
                for key, value in question.items()
                if key != "correct_answer"
            })
    return {
        "id": snapshot.id,
        "title": data.get("title"),
        "description": data.get("description"),
        "content_id": data.get("content_id"),
        "content_type": data.get("content_type"),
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
    return {**result, "time_taken": submission.time_taken}
