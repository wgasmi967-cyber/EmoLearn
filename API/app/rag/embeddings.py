"""
app/rag/embeddings.py
────────────────────────────────────────────────────────────
Embedding model module.

WHAT ARE EMBEDDINGS?
Embeddings convert text into dense numerical vectors.
Similar texts produce similar vectors (close in vector space).
This is how the retrieval system finds relevant chunks:
  - At index time: embed each chunk → store vector in FAISS
  - At query time: embed the query → find nearest vectors in FAISS

MODEL CHOICE:
sentence-transformers/all-MiniLM-L6-v2
  - Lightweight: 22M parameters, ~80MB
  - Fast: ~14k sentences/sec on CPU
  - Good quality: 384-dimensional embeddings
  - Perfect for semantic search in educational content

SINGLETON PATTERN:
We use a singleton to load the model only once.
Loading a HuggingFace model is expensive (seconds).
Reusing the same instance across requests is critical for performance.
────────────────────────────────────────────────────────────
"""

from langchain_huggingface import HuggingFaceEmbeddings
from app.utils.config import settings
from app.utils.logger import logger


# Module-level singleton — loaded once, reused for every request
_embedding_model: HuggingFaceEmbeddings | None = None


def get_embedding_model() -> HuggingFaceEmbeddings:
    """
    Returns the embedding model instance.
    Loads it on first call, then reuses the cached instance.

    This is the SINGLETON PATTERN:
    - First call: load model from HuggingFace (slow, ~2-5 seconds)
    - Subsequent calls: return existing instance (instant)

    Returns:
        HuggingFaceEmbeddings: configured embedding model
    """
    global _embedding_model

    if _embedding_model is None:
        logger.info(f"Loading embedding model: {settings.EMBEDDING_MODEL_NAME}")

        _embedding_model = HuggingFaceEmbeddings(
            model_name=settings.EMBEDDING_MODEL_NAME,
            model_kwargs={
                # Use CPU by default; change to "cuda" if GPU is available
                "device": "cpu"
            },
            encode_kwargs={
                # Normalize embeddings to unit length
                # Required for cosine similarity to work correctly
                "normalize_embeddings": True
            },
        )

        logger.info(f"Embedding model loaded successfully: {settings.EMBEDDING_MODEL_NAME}")

    return _embedding_model