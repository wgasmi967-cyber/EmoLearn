"""
app/rag/retriever.py
─────────────────────
Retrieval module for the RAG pipeline.

The retriever is backend-agnostic: it embeds the query string and delegates
the actual similarity search to the injected vector store manager.
"""


from typing import List, Tuple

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

        retrieved_chunks = self.vector_store_manager.search_with_scores(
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

    def group_small_to_big(self, chunks: List[Document], parent_size: int = None) -> List[str]:
        """Group contiguous small chunks into larger parent contexts.

        Returns list of merged page_content strings for LLM consumption.
        """
        if parent_size is None:
            parent_size = settings.PARENT_CHUNK_SIZE

        logger.debug(f"group_small_to_big | input_chunk_count={len(chunks)} | parent_size={parent_size}")

        if not chunks:
            return []

        # Sort by chunk_index
        try:
            sorted_chunks = sorted(chunks, key=lambda c: int(c.metadata.get("chunk_index", 0)))
        except Exception:
            sorted_chunks = chunks

        parents: List[str] = []
        cur_group: List[str] = []
        for i, c in enumerate(sorted_chunks):
            cur_group.append(c.page_content)
            # If reached parent_size or last, flush
            if len(cur_group) >= parent_size or i == len(sorted_chunks) - 1:
                parents.append("\n\n---\n\n".join(cur_group))
                cur_group = []

        logger.debug(f"group_small_to_big -> parent_count={len(parents)}")

        return parents

    def get_chunks_cyclic(
        self,
        document_id: str,
        start_offset: int,
        count: int,
    ) -> List[Document]:
        """
        Get chunks cyclically wrapped for short documents.
        Used for question pool generation to always produce 30 questions.

        Args:
            document_id: Document identifier
            start_offset: Starting position in the chunk sequence
            count: Number of chunks to retrieve

        Returns:
            List of chunks (wrapping around if needed)
        """
        if count == 0:
            return []

        all_chunks = self.vector_store_manager.get_chunks_cyclic(document_id, start_offset, count)
        return all_chunks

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
