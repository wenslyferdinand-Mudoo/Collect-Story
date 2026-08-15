"""Shared pytest fixtures and configuration."""

import os
from pathlib import Path

import pytest
from dotenv import load_dotenv

# Load backend .env before any app module imports Pydantic Settings.
_backend_dir = Path(__file__).resolve().parent.parent
load_dotenv(_backend_dir / ".env")

# Disable Redis for unit tests so code falls back to in-memory implementations.
os.environ["REDIS_URL"] = ""

from app.core import redis_client  # noqa: E402


@pytest.fixture(autouse=True)
def reset_redis_singleton():
    """Ensure Redis singleton is reset between tests so the fallback path is used
    unless a test explicitly provides a mock client."""
    redis_client._redis_client = None
    yield
    redis_client._redis_client = None
