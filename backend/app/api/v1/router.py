"""
Collect Story - API v1 Router
All v1 endpoints grouped by feature
"""

from fastapi import APIRouter

from app.api.v1.endpoints import (
    auth,
    users,
    collections,
    gamification,
    content,
    search,
    quiz,
    youtube,
    viewing_history,
)

api_router = APIRouter()

# Include all endpoint routers
api_router.include_router(auth.router, prefix="/auth", tags=["Authentication"])
api_router.include_router(users.router, prefix="/users", tags=["Users"])
api_router.include_router(collections.router, prefix="/collections", tags=["Collections"])
api_router.include_router(gamification.router, prefix="/gamification", tags=["Gamification"])
api_router.include_router(content.router, prefix="/content", tags=["Content"])
api_router.include_router(search.router, prefix="/search", tags=["Search"])
api_router.include_router(quiz.router, prefix="/quiz", tags=["Quiz"])
api_router.include_router(youtube.router, prefix="/youtube", tags=["YouTube"])
api_router.include_router(
    viewing_history.router,
    prefix="/viewing-history",
    tags=["Viewing History"],
)
