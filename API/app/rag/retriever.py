"""
app/rag/retriever.py
────────────────────────────────────────────────────────────
Retrieval module.

WHAT DOES THE RETRIEVER DO?
Given a text query, the retriever:
1. Embeds the query using the same embedding model used for indexing
2. Searches the FAISS vector store for the most similar chunks
3. Returns the top-k chunks as context for the LLM

WHY DOES RETRIEVAL QUALITY MATTER?
The LLM can only generate good quiz questions if it receives
relevant document context. Poor retrieval = poor questions.

RETRIEVAL STRATEGY:
We use "similarity search" — find chunks whose embedding vectors
are closest to the query vector in cosine distance.

The query we use is not a user question — it's constructed
from the topic and difficulty to retrieve educationally relevant chunks.
────────────────────────────────────────────────────────────
"""

from typing import List
from langchain_core.documents import Document
from app.rag.vector_store import VectorStoreManager
from app.utils.config import settings
from app.utils.logger import logger


class DocumentRetriever:
    """
    Retrieves relevant document chunks from the vector store
    based on a semantic query.
    """

    def __init__(self):
        self.vector_store_manager = VectorStoreManager()

    def retrieve(
        self,
        document_id: str,
        query: str,
        top_k: int = None,
    ) -> List[Document]:
        """
        Retrieve the most semantically relevant chunks for a query.

        HOW IT WORKS:
        1. Load the FAISS index for this document from disk
        2. Embed the query using the same embedding model
        3. Compute cosine similarity between query vector and all chunk vectors
        4. Return the top_k most similar chunks

        Args:
            document_id: Which document's index to search in
            query:       The search query (topic + difficulty description)
            top_k:       Number of chunks to return (defaults to settings value)

        Returns:
            List of Document objects containing the most relevant text chunks

        Raises:
            FileNotFoundError: if document has not been indexed yet
        """
        if top_k is None:
            top_k = settings.RETRIEVER_TOP_K

        logger.info(
            f"Retrieving chunks | document_id={document_id} | "
            f"top_k={top_k} | query='{query[:80]}...'"
        )

        # Load the vector store for this specific document
        vector_store = self.vector_store_manager.load_store(document_id)

        # Perform similarity search
        # This embeds the query and finds the nearest chunk vectors
        retrieved_chunks = vector_store.similarity_search(
            query=query,
            k=top_k,
        )

        logger.info(
            f"Retrieved {len(retrieved_chunks)} chunks for document_id={document_id}"
        )

        # Log a preview of retrieved content for debugging
        for i, chunk in enumerate(retrieved_chunks):
            logger.debug(
                f"Chunk {i+1}/{len(retrieved_chunks)} | "
                f"index={chunk.metadata.get('chunk_index')} | "
                f"preview='{chunk.page_content[:100]}...'"
            )

        return retrieved_chunks

    def build_retrieval_query(self, difficulty: str, num_questions: int) -> str:
        """
        Build a retrieval query optimized for educational content.

        Instead of asking the LLM's exact prompt, we craft a query
        that retrieves chunks with testable knowledge — definitions,
        concepts, facts, processes.

        Args:
            difficulty:    easy | medium | hard
            num_questions: how many questions will be generated

        Returns:
            A query string optimized for educational chunk retrieval
        """
        difficulty_hints = {
            "easy":   "basic definitions, key terms, simple facts, introductory concepts",
            "medium": "explanations, processes, comparisons, cause and effect relationships",
            "hard":   "advanced concepts, analysis, synthesis, edge cases, complex mechanisms",
        }

        hint = difficulty_hints.get(difficulty, difficulty_hints["medium"])

        query = (
            f"educational content for quiz generation: {hint}. "
            f"Topics suitable for {num_questions} questions at {difficulty} level."
        )

        logger.debug(f"Built retrieval query: '{query}'")
        return query