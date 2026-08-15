"""
Collect Story - Users Endpoints
User management and profile operations
"""

from fastapi import APIRouter, Depends, HTTPException, status
from typing import Optional

from app.core.security import get_current_user
from app.core.firebase import firestore, get_db_service

router = APIRouter()


@router.get("/me")
async def get_my_profile(current_user: dict = Depends(get_current_user)):
    """Get current user's profile"""
    db = get_db_service()
    user_data = db.get_user_doc(current_user["id"])
    
    if not user_data:
        # Create user doc if it doesn't exist
        user_data = db.create_user_doc(current_user["id"], {
            "id": current_user["id"],
            "email": current_user.get("email"),
            "createdAt": firestore.SERVER_TIMESTAMP
        })
    
    return user_data


@router.patch("/me")
async def update_my_profile(
    display_name: Optional[str] = None,
    preferences: Optional[dict] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update current user's profile"""
    db = get_db_service()
    
    update_data = {}
    if display_name is not None:
        update_data["displayName"] = display_name
    if preferences is not None:
        update_data["preferences"] = preferences
    
    db.update_user_doc(current_user["id"], update_data)
    
    return {"message": "Profile updated successfully"}


@router.get("/{user_id}")
async def get_user_profile(user_id: str, current_user: dict = Depends(get_current_user)):
    """Get public profile of another user"""
    db = get_db_service()
    user_data = db.get_user_doc(user_id)
    
    if not user_data:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )
    
    # Return only public fields
    return {
        "id": user_data.get("id"),
        "displayName": user_data.get("displayName"),
        "photoUrl": user_data.get("photoUrl"),
        "stats": user_data.get("publicStats", {}),
    }
