"""
app/utils/config.py
────────────────────────────────────────────────────────────
Central configuration module.

All environment variables are loaded here using pydantic-settings.
This gives us:
  - Type validation on every config value
  - A single source of truth for all settings
  - Easy testing by overriding env vars

Usage:
    from app.utils.config import settings
    print(settings.LLM_MODEL_NAME)
────────────────────────────────────────────────────────────
"""

from pydantic_settings import BaseSettings
from functools import lru_cache


class Settings(BaseSettings):
    """
    Application settings loaded from environment variables or .env file.
    Each field maps directly to an environment variable of the same name.
    """

    # ── LLM Configuration ──────────────────────────────────────────────
    LLM_MODEL_NAME:       str   = "mistralai/Mistral-7B-Instruct-v0.2"
    EMBEDDING_MODEL_NAME: str   = "sentence-transformers/all-MiniLM-L6-v2"
    LLM_API_KEY:          str   = ""
    LLM_API_BASE_URL:     str   = ""
    HUGGINGFACE_TOKEN:    str   = ""
    LLM_MAX_NEW_TOKENS:   int   = 2048
    LLM_TEMPERATURE:      float = 0.3
    HF_INFERENCE_ENDPOINT: str  = ""   # Backward-compatible fallback

    # ── Qdrant Vector Database ─────────────────────────────────────────
    # Set these in .env after creating your Qdrant Cloud cluster:
    #   QDRANT_URL=https://your-cluster.qdrant.io
    #   QDRANT_API_KEY=your_api_key
    QDRANT_URL:             str = ""     # Qdrant Cloud cluster URL
    QDRANT_API_KEY:         str = ""     # Qdrant Cloud API key
    QDRANT_COLLECTION_NAME: str = "course_documents"  # single collection for all docs

    # ── Redis Cache ────────────────────────────────────────────────────
    # Set this in .env to enable Redis caching for knowledge state and question registry
    #   REDIS_URL=redis://localhost:6379 for local Redis
    #   REDIS_URL=rediss://user:pass@host:port for Redis Cloud with TLS
    # Leave empty to use in-memory fallback (development only)
    REDIS_URL: str = ""
    # If true, fail fast when Redis is unavailable (recommended in production)
    REQUIRE_REDIS: bool = False

    # ── File Storage ───────────────────────────────────────────────────
    UPLOAD_DIR: str = "./uploads"

    # ── RAG Configuration ──────────────────────────────────────────────
    RETRIEVER_TOP_K: int = 5       # Number of chunks to retrieve per query
    PARENT_CHUNK_SIZE: int = 3     # Number of contiguous small chunks to group for LLM context
    # Minimum similarity score (cosine/ip) required to accept retrieval results
    # Default suggested value: 0.45
    RETRIEVER_CONFIDENCE_THRESHOLD: float = 0.45
    CHUNK_SIZE:      int = 600     # Target tokens per chunk
    CHUNK_OVERLAP:   int = 100     # Overlap tokens between adjacent chunks

    # ── Agent Configuration ────────────────────────────────────────────
    MAX_RETRY_ATTEMPTS: int = 3    # LLM retries if JSON output is invalid

    # ── Logging ────────────────────────────────────────────────────────
    LOG_LEVEL: str = "INFO"

    # ── Firebase Auth / Identity Toolkit ──────────────────────────────
    # Needed for password verification and password-reset flows.
    FIREBASE_WEB_API_KEY: str = ""

    class Config:
        env_file          = ".env"
        env_file_encoding = "utf-8"
        extra             = "ignore"


@lru_cache()
def get_settings() -> Settings:
    """
    Returns a cached Settings instance.
    Using lru_cache ensures we only read the .env file once.
    """
    return Settings()


# Global settings object — import this everywhere
settings = get_settings()
