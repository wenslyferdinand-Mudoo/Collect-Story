"""
Structured logging configuration for Collect Story backend.

Pipeline:
  - In production: pure JSON lines (one per log event), suitable for
    ingestion by Loki / CloudWatch / Datadog.
  - In development: pretty colored console output for human readability.

Every log record automatically includes:
  - timestamp  (ISO-8601 UTC)
  - level
  - logger     (module name)
  - request_id (when the call happens inside a request — populated by
                 RequestIdMiddleware via contextvars)

Usage:
    from app.core.logging_config import configure_logging, get_logger
    configure_logging()
    log = get_logger(__name__)
    log.info("user.signed_in")
"""
from __future__ import annotations

import logging
import sys
from contextvars import ContextVar
from typing import Any, MutableMapping

import structlog

from app.core.config import settings

# ─────────────────────────────────────────────────────────────────────────────
# Request-scoped correlation id
# ─────────────────────────────────────────────────────────────────────────────

# Set by `RequestIdMiddleware` for the lifetime of a request, and cleared
# afterwards. Any log line emitted inside the request handler gets it
# attached automatically by `_inject_request_id`.
request_id_ctx: ContextVar[str | None] = ContextVar("request_id", default=None)


def _inject_request_id(
    _logger: logging.Logger,
    _name: str,
    event_dict: MutableMapping[str, Any],
) -> MutableMapping[str, Any]:
    rid = request_id_ctx.get()
    if rid is not None:
        event_dict.setdefault("request_id", rid)
    return event_dict


# ─────────────────────────────────────────────────────────────────────────────
# Public API
# ─────────────────────────────────────────────────────────────────────────────

class _ServerExceptionFilter(logging.Filter):
    """Keep lifecycle logs without serializing arbitrary exception data."""

    def filter(self, record: logging.LogRecord) -> bool:
        if record.exc_info or record.exc_text or record.stack_info:
            record.msg = "ASGI server exception"
            record.args = ()
            record.exc_info = None
            record.exc_text = None
            record.stack_info = None
        return True


def configure_logging() -> None:
    """Idempotent structlog + stdlib logging configuration.

    Called once from `main.py` before the app starts handling traffic.
    Calling it again is a no-op (the handlers are replaced atomically).
    """
    log_level = getattr(logging, settings.LOG_LEVEL.upper(), logging.INFO)

    # Reset stdlib root handlers so uvicorn / firebase / etc. all funnel
    # into the same renderer.
    root = logging.getLogger()
    root.handlers.clear()
    root.setLevel(log_level)

    handler = logging.StreamHandler(sys.stdout)
    handler.setLevel(log_level)
    root.addHandler(handler)

    # httpx logs full URLs (including provider keys/query parameters) even on
    # successful requests; our service-specific status events remain available.
    for name in ("httpx", "httpcore"):
        logging.getLogger(name).setLevel(logging.CRITICAL + 1)
    logging.getLogger("uvicorn.access").disabled = True
    server_logger = logging.getLogger("uvicorn.error")
    if not any(isinstance(f, _ServerExceptionFilter) for f in server_logger.filters):
        server_logger.addFilter(_ServerExceptionFilter())

    shared_processors = [
        structlog.contextvars.merge_contextvars,
        structlog.processors.add_log_level,
        structlog.processors.TimeStamper(fmt="iso", utc=True),
        _inject_request_id,
        structlog.processors.StackInfoRenderer(),
        structlog.processors.format_exc_info,
    ]

    if settings.is_production or settings.LOG_FORMAT.lower() == "json":
        renderer = structlog.processors.JSONRenderer()
    else:
        renderer = structlog.dev.ConsoleRenderer(colors=True)

    structlog.configure(
        processors=[*shared_processors, renderer],
        wrapper_class=structlog.make_filtering_bound_logger(log_level),
        logger_factory=structlog.PrintLoggerFactory(),
        cache_logger_on_first_use=True,
    )


def get_logger(name: str | None = None) -> structlog.stdlib.BoundLogger:
    """Return a structlog logger pre-bound with the caller's module name."""
    return structlog.get_logger(name)
