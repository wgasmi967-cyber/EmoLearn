"""
app/rag/vector_store.py
────────────────────────────────────────────────────────────
Vector database management module.

SINGLETON PATTERN:
  get_vector_store_manager_with_fallback() returns one shared
  VectorStoreManager instance across the entire app.

FALLBACK STRATEGY:
  Qdrant Cloud primary. FAISS fallback if Qdrant unavailable.

EMBEDDING DIMENSION:
  all-MiniLM-L6-v2 produces 384-dimensional vectors.
────────────────────────────────────────────────────────────
"""

from __future__ import annotations

from dataclasses import dataclass
from threading import RLock
from typing import Dict, List

import faiss
import numpy as np
from langchain.schema import Document
from qdrant_client import QdrantClient
from qdrant_client.models import (
    Distance,
    FieldCondition,
    Filter,
    MatchValue,
    PayloadSchemaType,
    PointStruct,
    VectorParams,
)

from app.rag.embeddings import get_embedding_model
from app.utils.config import settings
from app.utils.logger import logger


EMBEDDING_DIM = 384


@dataclass
class _FaissDocumentStore:
    index: faiss.Index
    documents: List[Document]


class VectorStoreManager:
    """
    Unified vector store with Qdrant primary and FAISS fallback.

    Single instance shared across app via get_vector_store_manager_with_fallback().
    """

    backend_name: str = "unknown"

    def __init__(self):
        self._client = None
        self._faiss_stores: Dict[str, _FaissDocumentStore] = {}
        self._faiss_lock = RLock()
        self._backend = None

        self._init_primary()

    def _init_primary(self) -> None:
        """Try Qdrant first, fallback to FAISS on failure."""
        if settings.QDRANT_URL and settings.QDRANT_API_KEY:
            try:
                self._client = QdrantClient(
                    url=settings.QDRANT_URL,
                    api_key=settings.QDRANT_API_KEY,
                    timeout=30.0,
                )
                self._ensure_collection()
                self.backend_name = "qdrant"
                self._backend = "qdrant"
                logger.info("Vector store backend: qdrant")
                return
            except Exception as exc:
                logger.warning("Qdrant unavailable, using FAISS fallback: {}", exc)

        self._backend = "faiss"
        self.backend_name = "faiss"
        logger.info("Vector store backend: faiss")

    def _ensure_collection(self) -> None:
        collection_name = settings.QDRANT_COLLECTION_NAME
        existing = [c.name for c in self._client.get_collections().collections]

        if collection_name not in existing:
            self._client.create_collection(
                collection_name=collection_name,
                vectors_config=VectorParams(
                    size=EMBEDDING_DIM,
                    distance=Distance.COSINE,
                ),
            )
            logger.info(
                "Qdrant collection created | name={} | dim={} | distance=cosine",
                collection_name,
                EMBEDDING_DIM,
            )

        self._client.create_payload_index(
            collection_name=collection_name,
            field_name="document_id",
            field_schema=PayloadSchemaType.KEYWORD,
        )
        logger.info("Payload index ensured on 'document_id' field")

    def close(self) -> None:
        try:
            if self._client:
                self._client.close()
            with self._faiss_lock:
                self._faiss_stores.clear()
            logger.info("Vector store closed")
        except Exception as exc:
            logger.error("Error closing vector store: {}", exc)

    def store_exists(self, document_id: str) -> bool:
        if self._backend == "qdrant" and self._client:
            result = self._client.count(
                collection_name=settings.QDRANT_COLLECTION_NAME,
                count_filter=Filter(
                    must=[
                        FieldCondition(
                            key="document_id",
                            match=MatchValue(value=document_id),
                        )
                    ]
                ),
                exact=True,
            )
            return result.count > 0
        else:
            with self._faiss_lock:
                exists = document_id in self._faiss_stores and len(self._faiss_stores[document_id].documents) > 0
            return exists

    def create_store(self, documents: List[Document], document_id: str) -> None:
        logger.info(
            "Indexing document | document_id={} | chunks={} | backend={}",
            document_id,
            len(documents),
            self._backend,
        )

        if not documents:
            return

        if self._backend == "qdrant" and self._client:
            self._create_store_qdrant(documents, document_id)
        else:
            self._create_store_faiss(documents, document_id)

    def _create_store_qdrant(self, documents: List[Document], document_id: str) -> None:
        embedding_model = get_embedding_model()
        texts = [doc.page_content for doc in documents]

        vectors = embedding_model.embed_documents(texts)

        import hashlib
        id_offset = int(hashlib.md5(document_id.encode()).hexdigest(), 16) % (10**9)

        points = [
            PointStruct(
                id=id_offset + i,
                vector=vectors[i],
                payload={
                    "document_id": document_id,
                    "filename": doc.metadata.get("filename", ""),
                    "chunk_index": doc.metadata.get("chunk_index", i),
                    "text": doc.page_content,
                },
            )
            for i, doc in enumerate(documents)
        ]

        batch_size = 100
        for batch_start in range(0, len(points), batch_size):
            batch = points[batch_start: batch_start + batch_size]
            self._client.upsert(
                collection_name=settings.QDRANT_COLLECTION_NAME,
                points=batch,
            )

        logger.info("Document indexed into Qdrant | document_id={} | total_points={}", document_id, len(points))

    def _create_store_faiss(self, documents: List[Document], document_id: str) -> None:
        embedding_model = get_embedding_model()
        texts = [doc.page_content for doc in documents]

        vectors = np.asarray(embedding_model.embed_documents(texts), dtype="float32")
        faiss.normalize_L2(vectors)

        index = faiss.IndexFlatIP(vectors.shape[1])
        index.add(vectors)

        with self._faiss_lock:
            self._faiss_stores[document_id] = _FaissDocumentStore(
                index=index,
                documents=list(documents),
            )

        logger.info("Document indexed into FAISS | document_id={} | total_points={}", document_id, len(documents))

    def search(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        if self._backend == "qdrant" and self._client:
            return self._search_qdrant(document_id, query_vector, top_k)
        else:
            return self._search_faiss(document_id, query_vector, top_k)

    def search_with_scores(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        """Return results preserving score metadata (alias for backward compatibility).

        Some callers expect 'score' in metadata; ensure float score is present.
        """
        return self.search(document_id, query_vector, top_k)

    def _search_qdrant(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        if not self.store_exists(document_id):
            raise FileNotFoundError(f"No indexed chunks for document_id='{document_id}'")

        results = self._client.search(
            collection_name=settings.QDRANT_COLLECTION_NAME,
            query_vector=query_vector,
            query_filter=Filter(
                must=[
                    FieldCondition(
                        key="document_id",
                        match=MatchValue(value=document_id),
                    )
                ]
            ),
            limit=top_k,
            with_payload=True,
        )

        documents = [
            Document(
                page_content=hit.payload["text"],
                metadata={
                    "document_id": hit.payload["document_id"],
                    "filename": hit.payload["filename"],
                    "chunk_index": hit.payload["chunk_index"],
                    "score": hit.score,
                },
            )
            for hit in results
        ]

        logger.info("Qdrant search complete | document_id={} | results={}", document_id, len(documents))
        return documents

    def _search_faiss(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        with self._faiss_lock:
            store = self._faiss_stores.get(document_id)

        if store is None or not store.documents:
            raise FileNotFoundError(f"No indexed chunks for document_id='{document_id}'")

        query = np.asarray([query_vector], dtype="float32")
        faiss.normalize_L2(query)

        limit = min(max(top_k, 1), len(store.documents))
        scores, indices = store.index.search(query, limit)

        results: List[Document] = []
        for idx, score in zip(indices[0], scores[0]):
            if idx < 0:
                continue
            source_doc = store.documents[idx]
            results.append(
                Document(
                    page_content=source_doc.page_content,
                    metadata={
                        "document_id": document_id,
                        "filename": source_doc.metadata.get("filename", ""),
                        "chunk_index": source_doc.metadata.get("chunk_index", idx),
                        "score": float(score),
                    },
                )
            )

        logger.info("FAISS search complete | document_id={} | results={}", document_id, len(results))
        return results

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

        Raises:
            FileNotFoundError: If document has no chunks
        """
        if self._backend == "qdrant" and self._client:
            return self._get_chunks_cyclic_qdrant(document_id, start_offset, count)
        else:
            return self._get_chunks_cyclic_faiss(document_id, start_offset, count)

    def _get_chunks_cyclic_qdrant(self, document_id: str, start_offset: int, count: int) -> List[Document]:
        """Cyclic retrieval for Qdrant backend."""
        total_chunks = self._get_chunk_count_qdrant(document_id)
        if total_chunks == 0:
            raise FileNotFoundError(f"No chunks for document_id={document_id}")

        import hashlib
        id_offset = int(hashlib.md5(document_id.encode()).hexdigest(), 16) % (10**9)

        results = []
        for i in range(count):
            idx = (start_offset + i) % total_chunks
            actual_id = id_offset + idx
            try:
                hit = self._client.retrieve(
                    collection_name=settings.QDRANT_COLLECTION_NAME,
                    ids=[actual_id],
                    with_payload=True,
                )
                if hit and hit[0].payload.get("document_id") == document_id:
                    results.append(Document(
                        page_content=hit[0].payload["text"],
                        metadata={
                            "document_id": hit[0].payload["document_id"],
                            "filename": hit[0].payload.get("filename", ""),
                            "chunk_index": hit[0].payload["chunk_index"],
                            "score": 1.0,
                        },
                    ))
            except Exception:
                continue

        return results

    def get_chunk_count(self, document_id: str) -> int:
        """Return total stored chunks for a document."""
        if self._backend == "qdrant" and self._client:
            return self._get_chunk_count_qdrant(document_id)

        with self._faiss_lock:
            store = self._faiss_stores.get(document_id)

        if store is None or not store.documents:
            return 0

        return len(store.documents)

    def get_all_chunks(self, document_id: str) -> List[Document]:
        """Return all stored chunks for a document."""
        total_chunks = self.get_chunk_count(document_id)
        if total_chunks <= 0:
            return []

        return self.get_chunks_cyclic(document_id, 0, total_chunks)

    def _get_chunks_cyclic_faiss(self, document_id: str, start_offset: int, count: int) -> List[Document]:
        """Cyclic retrieval for FAISS backend."""
        with self._faiss_lock:
            store = self._faiss_stores.get(document_id)

        if store is None or not store.documents:
            raise FileNotFoundError(f"No chunks for document_id={document_id}")

        total_chunks = len(store.documents)
        if total_chunks == 0:
            raise FileNotFoundError(f"No chunks for document_id={document_id}")

        results = []
        for i in range(count):
            idx = (start_offset + i) % total_chunks
            source_doc = store.documents[idx]
            results.append(Document(
                page_content=source_doc.page_content,
                metadata={
                    "document_id": document_id,
                    "filename": source_doc.metadata.get("filename", ""),
                    "chunk_index": idx,
                    "score": 1.0,
                },
            ))

        return results

    def _get_chunk_count_qdrant(self, document_id: str) -> int:
        """Get total chunk count for a document in Qdrant."""
        result = self._client.count(
            collection_name=settings.QDRANT_COLLECTION_NAME,
            count_filter=Filter(
                must=[
                    FieldCondition(
                        key="document_id",
                        match=MatchValue(value=document_id),
                    )
                ]
            ),
            exact=True,
        )
        return result.count


_vector_store_instance = None


def get_vector_store_manager_with_fallback() -> VectorStoreManager:
    """
    Returns singleton VectorStoreManager instance.
    Qdrant primary, FAISS fallback.
    """
    global _vector_store_instance
    if _vector_store_instance is None:
        _vector_store_instance = VectorStoreManager()
    return _vector_store_instance