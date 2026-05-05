"""
app/rag/retriever.py
─────────────────────
Retrieval module for the RAG pipeline.

The retriever is backend-agnostic: it embeds the query string and delegates
the actual similarity search to the injected vector store manager.
"""

from typing import List

from langchain.schema import Document

from app.rag.embeddings import get_embedding_model
from app.rag.vector_store import VectorStoreManager
from app.utils.config import settings
from app.utils.logger import logger


class DocumentRetriever:
    """Retrieves relevant document chunks based on a semantic query string."""

    def __init__(self, vector_store_manager: VectorStoreManager):
        self.vector_store_manager = vector_store_manager

    def retrieve(
        self,
        document_id: str,
        query: str,
        top_k: int = None,
    ) -> List[Document]:
        """Retrieve semantically similar chunks."""
        if top_k is None:
            top_k = settings.RETRIEVER_TOP_K

        logger.info(
            f"Retrieving chunks | document_id={document_id} | "
            f"top_k={top_k} | query='{query[:80]}...'"
        )

        embedding_model = get_embedding_model()
        query_vector = embedding_model.embed_query(query)

        retrieved_chunks = self.vector_store_manager.search(
            document_id=document_id,
            query_vector=query_vector,
            top_k=top_k,
        )

        logger.info(f"Retrieved {len(retrieved_chunks)} chunks | document_id={document_id}")

        for i, chunk in enumerate(retrieved_chunks):
            logger.debug(
                f"Chunk {i+1}/{len(retrieved_chunks)} | "
                f"index={chunk.metadata.get('chunk_index')} | "
                f"score={chunk.metadata.get('score', 0):.4f} | "
                f"preview='{chunk.page_content[:100]}...'"
            )

        return retrieved_chunks

    def get_chunks_by_index_range(
        self,
        document_id: str,
        start: int,
        end: int,
    ) -> List[Document]:
        """Get chunks by index range (sequential, not semantic). Used for pool generation."""
        return self.vector_store_manager.get_chunks_by_index_range(document_id, start, end)

    def build_retrieval_query(self, difficulty: str, num_questions: int) -> str:
        """
        Build a retrieval query optimized for educational content.
        """
        difficulty_hints = {
            "easy": "basic definitions, key terms, simple facts, introductory concepts",
            "medium": "explanations, processes, comparisons, cause and effect relationships",
            "hard": "advanced concepts, analysis, synthesis, edge cases, complex mechanisms",
        }

        hint = difficulty_hints.get(difficulty, difficulty_hints["medium"])
        query = (
            f"educational content for quiz generation: {hint}. "
            f"Topics suitable for {num_questions} questions at {difficulty} level."
        )

        logger.debug(f"Built retrieval query: '{query}'")
        return query
