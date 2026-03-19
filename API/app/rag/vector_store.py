"""
app/rag/vector_store.py
────────────────────────────────────────────────────────────
Vector database management module.

WHAT IS A VECTOR STORE?
A vector store is a specialized database that stores embeddings
(numerical vectors) and supports fast similarity search.

Given a query vector, it finds the N most similar stored vectors
in milliseconds — even across millions of entries.

HOW FAISS WORKS:
FAISS (Facebook AI Similarity Search) stores all vectors in memory
and uses approximate nearest neighbor algorithms for fast search.
We persist the index to disk so it survives server restarts.

STORAGE STRUCTURE:
  vector_stores/
  └── {document_id}/
        ├── index.faiss   ← the actual FAISS index
        └── index.pkl     ← metadata (document content, etc.)

ONE INDEX PER DOCUMENT:
Each uploaded document gets its own FAISS index.
This allows us to filter retrieval by document_id,
so quiz generation only uses the relevant course material.
────────────────────────────────────────────────────────────
"""

import os
from typing import List
from langchain_community.vectorstores import FAISS
from langchain_core.documents import Document

from app.rag.embeddings import get_embedding_model
from app.utils.config import settings
from app.utils.logger import logger


class VectorStoreManager:
    """
    Manages FAISS vector stores for all uploaded documents.
    Each document has its own isolated vector store on disk.
    """

    def __init__(self):
        """Ensure the vector store directory exists on startup."""
        os.makedirs(settings.VECTOR_STORE_PATH, exist_ok=True)
        logger.debug(f"VectorStoreManager initialized | path={settings.VECTOR_STORE_PATH}")

    def _get_store_path(self, document_id: str) -> str:
        """
        Returns the disk path for a given document's vector store.

        Args:
            document_id: Unique document identifier

        Returns:
            Full path to the document's vector store directory
        """
        return os.path.join(settings.VECTOR_STORE_PATH, document_id)

    def store_exists(self, document_id: str) -> bool:
        """
        Check if a vector store already exists for a document.
        Used to avoid re-indexing the same document twice.

        Args:
            document_id: Unique document identifier

        Returns:
            True if index exists on disk, False otherwise
        """
        store_path = self._get_store_path(document_id)
        # FAISS saves two files: index.faiss and index.pkl
        return (
            os.path.exists(os.path.join(store_path, "index.faiss")) and
            os.path.exists(os.path.join(store_path, "index.pkl"))
        )

    def create_store(self, documents: List[Document], document_id: str) -> FAISS:
        """
        Create a new FAISS vector store from a list of document chunks.

        Process:
        1. Take the list of Document chunks
        2. Generate embeddings for each chunk using the embedding model
        3. Build a FAISS index from those embeddings
        4. Persist the index to disk for reuse

        Args:
            documents:   List of chunked LangChain Document objects
            document_id: ID used to name the storage directory

        Returns:
            The created FAISS vector store instance
        """
        logger.info(f"Creating vector store for document_id={document_id} | {len(documents)} chunks")

        embedding_model = get_embedding_model()

        # FAISS.from_documents():
        # 1. Calls embedding_model.embed_documents() on all chunks
        # 2. Builds the FAISS index from the resulting vectors
        vector_store = FAISS.from_documents(
            documents=documents,
            embedding=embedding_model,
        )

        # Persist to disk so we don't re-embed on every server restart
        store_path = self._get_store_path(document_id)
        os.makedirs(store_path, exist_ok=True)
        vector_store.save_local(store_path)

        logger.info(f"Vector store persisted to disk | path={store_path}")
        return vector_store

    def load_store(self, document_id: str) -> FAISS:
        """
        Load an existing FAISS vector store from disk.

        This is called on every quiz generation request.
        Loading from disk is fast (~100ms) vs re-embedding (~seconds).

        Args:
            document_id: ID of the document whose store to load

        Returns:
            Loaded FAISS vector store

        Raises:
            FileNotFoundError: if no store exists for this document_id
        """
        store_path = self._get_store_path(document_id)

        if not self.store_exists(document_id):
            raise FileNotFoundError(
                f"No vector store found for document_id={document_id}. "
                f"Please upload the document first."
            )

        embedding_model = get_embedding_model()

        # allow_dangerous_deserialization=True is required by LangChain
        # when loading FAISS indexes that contain pickled Python objects
        vector_store = FAISS.load_local(
            folder_path=store_path,
            embeddings=embedding_model,
            allow_dangerous_deserialization=True,
        )

        logger.info(f"Vector store loaded from disk | document_id={document_id}")
        return vector_store