"""
app/rag/retriever.py
────────────────────────────────────────────────────────────
Retrieval module — Qdrant Cloud backend.

WHAT CHANGED FROM FAISS:
  Previously: retriever asked VectorStoreManager to load a FAISS index
              then called .similarity_search() on the LangChain wrapper
  Now:        retriever embeds the query itself, then calls
              VectorStoreManager.search() which does a filtered Qdrant search

The public interface is identical — rag_agent.py calls retrieve() exactly
as before and receives the same List[Document] response.
────────────────────────────────────────────────────────────
"""

from typing import List

from langchain.schema import Document

from app.rag.embeddings import get_embedding_model
from app.rag.vector_store import VectorStoreManager
from app.utils.config import settings
from app.utils.logger import logger


class DocumentRetriever:
    """
    Retrieves relevant document chunks from Qdrant Cloud
    based on a semantic query string.
    """

    def __init__(self, vector_store_manager: VectorStoreManager):
        """
        Initialize DocumentRetriever with injected VectorStoreManager.
        
        Args:
            vector_store_manager: Shared VectorStoreManager instance (injected via DI)
        """
        self.vector_store_manager = vector_store_manager

    def retrieve(
        self,
        document_id: str,
        query:       str,
        top_k:       int = None,
    ) -> List[Document]:
        """
        Retrieve the most semantically relevant chunks for a query.

        HOW IT WORKS:
          1. Embed the query string → 384-dim vector
          2. Send to Qdrant Cloud with document_id filter
          3. Qdrant returns top_k most similar chunks
          4. Wrap results as LangChain Documents

        Args:
            document_id: Which document to search within
            query:       Search query string (topic + difficulty description)
            top_k:       Number of chunks to return (defaults to RETRIEVER_TOP_K)

        Returns:
            List of Document objects with text and metadata

        Raises:
            FileNotFoundError: if document has not been indexed yet
        """
        if top_k is None:
            top_k = settings.RETRIEVER_TOP_K

        logger.info(
            f"Retrieving chunks | document_id={document_id} | "
            f"top_k={top_k} | query='{query[:80]}...'"
        )

        # ── Embed the query ───────────────────────────────────────────────────
        # Use the same embedding model used at indexing time so the vector
        # space is consistent. embed_query() returns a single List[float].
        embedding_model = get_embedding_model()
        query_vector    = embedding_model.embed_query(query)

        # ── Search Qdrant with document_id filter ─────────────────────────────
        retrieved_chunks = self.vector_store_manager.search(
            document_id=document_id,
            query_vector=query_vector,
            top_k=top_k,
        )

        logger.info(
            f"Retrieved {len(retrieved_chunks)} chunks | document_id={document_id}"
        )

        # ── Log chunk previews for debugging ─────────────────────────────────
        for i, chunk in enumerate(retrieved_chunks):
            logger.debug(
                f"Chunk {i+1}/{len(retrieved_chunks)} | "
                f"index={chunk.metadata.get('chunk_index')} | "
                f"score={chunk.metadata.get('score', 0):.4f} | "
                f"preview='{chunk.page_content[:100]}...'"
            )

        return retrieved_chunks

    def build_retrieval_query(self, difficulty: str, num_questions: int) -> str:
        """
        Build a retrieval query optimized for educational content.

        Constructs a query that retrieves chunks with testable knowledge
        appropriate for the requested difficulty level.

        Args:
            difficulty:    easy | medium | hard
            num_questions: how many questions will be generated

        Returns:
            Query string optimized for educational chunk retrieval
        """
        difficulty_hints = {
            "easy":   "basic definitions, key terms, simple facts, introductory concepts",
            "medium": "explanations, processes, comparisons, cause and effect relationships",
            "hard":   "advanced concepts, analysis, synthesis, edge cases, complex mechanisms",
        }

        hint  = difficulty_hints.get(difficulty, difficulty_hints["medium"])
        query = (
            f"educational content for quiz generation: {hint}. "
            f"Topics suitable for {num_questions} questions at {difficulty} level."
        )

        logger.debug(f"Built retrieval query: '{query}'")
        return query