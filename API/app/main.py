"""
app/main.py
────────────────────────────────────────────────────────────
FastAPI application entry point.

This file:
1. Creates the FastAPI app instance
2. Registers all routers (API routes)
3. Sets up startup/shutdown events
4. Configures CORS for mobile app access
5. Adds global exception handling

HOW TO RUN:
  uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload

API DOCS:
  Swagger UI: http://localhost:8000/docs
  ReDoc:      http://localhost:8000/redoc
────────────────────────────────────────────────────────────
"""

import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

# import routes to register them with the app
from app.api.routes import router
# refactor settings and logger to utils for cleaner imports
from app.affect.affect_router import router as affect_router
from app.api.auth_routes import router as auth_router
from app.api.gamification_routes import router as gamification_router
from app.api.learning_progress_routes import router as learning_progress_router
from app.api.notifications import router as notifications_router
from app.api.emotion_routes import router as emotion_router
from app.api.home_routes import router as home_router
from app.api.profile_routes import router as profile_router
from app.chat.routes import router as chat_router
from app.utils.config import settings
from app.utils.logger import logger
from app.rag.embeddings import get_embedding_model
from app.rag.vector_store import VectorStoreManager, get_vector_store_manager_with_fallback
from app.services.redis_client import close_redis, get_redis


# ── Lifespan Events ───────────────────────────────────────────────────────────

@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    Lifespan context manager — runs code at startup and shutdown.

    STARTUP:
    - Create required directories
    - Pre-load the embedding model (so the first request isn't slow)
    - Log configuration summary

    SHUTDOWN:
    - Clean up resources
    """
    # ── STARTUP ───────────────────────────────────────────────────────────────
    logger.info("=" * 60)
    logger.info("RAG Quiz Generation Service — Starting up")
    logger.info("=" * 60)
    logger.info(f"LLM Model:        {settings.LLM_MODEL_NAME}")
    logger.info(f"Embedding Model:  {settings.EMBEDDING_MODEL_NAME}")
    logger.info(f"Vector Store:     Qdrant primary, FAISS fallback enabled | {settings.QDRANT_URL}")
    logger.info(f"Top-K Retrieval:  {settings.RETRIEVER_TOP_K}")
    logger.info(f"Max Retries:      {settings.MAX_RETRY_ATTEMPTS}")

    # Create required directories
    os.makedirs(settings.UPLOAD_DIR, exist_ok=True)
    os.makedirs("logs", exist_ok=True)
    logger.info(f"Directories ready: uploads={settings.UPLOAD_DIR}")

    # Pre-load the embedding model at startup
    # This ensures the first document upload request is fast
    logger.info("Pre-loading embedding model...")
    
    get_embedding_model()
    logger.info("Embedding model ready")

    # NOTE: We do NOT pre-load the LLM here because it requires ~14GB RAM
    # It will be loaded lazily on the first quiz generation request
    logger.info("LLM will be loaded on first quiz generation request (lazy loading)")

    # Initialize the vector store once at startup.
    # Qdrant is preferred; FAISS is used as a local fallback if Qdrant is unavailable.
    logger.info("Initializing vector store backend...")
    vector_store_manager = get_vector_store_manager_with_fallback()
    logger.info(
        "Vector store initialized | backend={} | client_id={}",
        vector_store_manager.backend_name,
        id(vector_store_manager),
    )
    app.state.vector_store_manager = vector_store_manager
    app.state.vector_store_backend = vector_store_manager.backend_name

    logger.info("Initializing Redis backend...")
    redis_client = await get_redis()
    await redis_client.initialize()
    app.state.redis_client = redis_client

    logger.info("Service ready — listening for requests")
    logger.info("=" * 60)

    yield  # Server is running — handle requests

    # ── SHUTDOWN ──────────────────────────────────────────────────────────────
    logger.info("RAG Quiz Generation Service — Shutting down")
    
    # Close the active vector store connection/state
    try:
        if hasattr(app.state, 'vector_store_manager'):
            app.state.vector_store_manager.close()
            logger.info("VectorStoreManager closed successfully")
    except Exception as e:
        logger.error(f"Error closing VectorStoreManager: {e}")

    try:
        await close_redis()
        logger.info("Redis client closed successfully")
    except Exception as e:
        logger.error(f"Error closing Redis client: {e}")


# ── FastAPI App Instance ───────────────────────────────────────────────────────

app = FastAPI(
    title="EmoLearn : Emotion-Aware Gamified Learning companion",
    description=(
        "A production-ready RAG-based quiz generation system. "
        "Upload course PDFs and generate intelligent quizzes using  "
        "Retrieval-Augmented Generation with HuggingFace LLMs."
    ),
    version="1.0.0",
    docs_url="/docs",      # Swagger UI
    redoc_url="/redoc",    # ReDoc UI
    lifespan=lifespan,
)


# ── CORS Middleware ────────────────────────────────────────────────────────────
# Required for the Flutter mobile app to communicate with this backend
# In production, replace "*" with your actual mobile app domain/IP

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],          # In production: ["https://yourdomain.com"]
    allow_credentials=True,
    allow_methods=["*"],           # Allow GET, POST, PUT, DELETE, etc.
    allow_headers=["*"],           # Allow all headers including Authorization
)


# ── Global Exception Handler ──────────────────────────────────────────────────

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    """
    Catches any unhandled exception and returns a clean JSON error response.
    Prevents raw Python tracebacks from leaking to the client.
    """
    logger.error(f"Unhandled exception on {request.method} {request.url}: {exc}")
    return JSONResponse(
        status_code=500,
        content={
            "error": "Internal server error",
            "detail": str(exc),
            "path": str(request.url),
        }
    )


# ── Dependency Injection Functions ────────────────────────────────────────────

def get_vector_store_manager() -> VectorStoreManager:
    """
    Dependency injection function to provide the shared VectorStoreManager.
    
    This function retrieves the singleton VectorStoreManager instance
    initialized during app startup in the lifespan context manager.
    
    Usage in routes:
        @router.post("/some-endpoint")
        async def some_endpoint(
            vector_store_manager: VectorStoreManager = Depends(get_vector_store_manager)
        ):
            # Use the same vector_store_manager across all requests
            ...
    """
    return app.state.vector_store_manager


# ── Register Routers ───────────────────────────────────────────────────────────

# All routes are defined in app/api/routes.py
# They are registered here with no prefix (routes use full paths)
app.include_router(router)
app.include_router(affect_router)
app.include_router(auth_router)
app.include_router(gamification_router)
app.include_router(learning_progress_router)
app.include_router(notifications_router)
app.include_router(emotion_router)
app.include_router(home_router)
app.include_router(profile_router)
app.include_router(chat_router)


# ── Root Endpoint ──────────────────────────────────────────────────────────────

@app.get("/", tags=["System"])
async def root():
    """Root endpoint — confirms the service is running."""
    return {
        "service": "RAG Quiz Generation Service",
        "version": "1.0.0",
        "status": "running",
        "vector_store_backend": getattr(app.state, "vector_store_backend", "unknown"),
        "docs": "/docs",
        "health": "/health",
    }
