"""Explicit responses for the shared account-control API."""

from typing import Literal

from pydantic import BaseModel


class AuthIdentityResponse(BaseModel):
    """Identity fields returned by auth/me; no session or provider tokens."""

    id: str
    email: str | None
    auth_provider: str | None


class MessageResponse(BaseModel):
    """Confirmation message returned by an acknowledged account action."""

    message: str


class AccountDeletionResponse(BaseModel):
    """Deletion is acknowledged only after the server completes the action."""

    deleted: Literal[True]
