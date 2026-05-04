"""
app/utils/logger.py
────────────────────────────────────────────────────────────
Centralized logging configuration using Loguru.

Loguru is simpler and more powerful than Python's built-in logging.
It gives us:
  - Colored console output
  - Automatic log rotation
  - Structured log format with timestamps

Usage:
    from app.utils.logger import logger
    logger.info("Document uploaded: {doc_id}", doc_id="abc123")
    logger.error("Failed to parse PDF: {error}", error=str(e))
────────────────────────────────────────────────────────────
"""

import sys
from loguru import logger
from app.utils.config import settings

# Remove the default Loguru handler
logger.remove()

# Add a new handler with our custom format
logger.add(
    sys.stdout,
    level=settings.LOG_LEVEL,
    format=(
        "<green>{time:YYYY-MM-DD HH:mm:ss}</green> | "
        "<level>{level: <8}</level> | "
        "<cyan>{name}</cyan>:<cyan>{function}</cyan>:<cyan>{line}</cyan> | "
        "<level>{message}</level>"
    ),
    colorize=True,
)

# Also write logs to a rotating file (max 10MB, keep last 7 days)
logger.add(
    "logs/rag_quiz_service.log",
    level="DEBUG",
    rotation="10 MB",
    retention="7 days",
    format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | {name}:{function}:{line} | {message}",
)

# Export the configured logger
__all__ = ["logger"]