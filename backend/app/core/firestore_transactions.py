"""Bounded retries for transaction contention, including aborted reads."""
import random
import time

from fastapi import HTTPException
from google.api_core.exceptions import Aborted


def run_transaction(client, apply, attempts: int = 4):
    """Use a fresh transaction for an explicit ABORTED read or exhausted commit.

    The SDK retries ABORTED commits internally but a read can abort before it
    reaches commit. Only explicit contention is retried; unknown commit outcomes
    and other domain errors are not blindly replayed.
    """
    for attempt in range(attempts):
        try:
            return apply(client.transaction())
        except (Aborted, ValueError) as exc:
            if not isinstance(exc, Aborted) and not isinstance(exc.__cause__, Aborted):
                raise
            if attempt + 1 == attempts:
                raise HTTPException(
                    status_code=503,
                    detail="Concurrent operation temporarily unavailable; retry the request.",
                    headers={"Retry-After": "1"},
                ) from exc
            time.sleep(random.uniform(0.025, 0.075) * (attempt + 1))
    raise AssertionError("transaction attempts must be positive")
