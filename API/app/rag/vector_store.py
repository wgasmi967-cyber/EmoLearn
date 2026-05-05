"""
app/rag/vector_store.py
───────────────────────
Vector store abstraction for the RAG pipeline.

This module now exposes a small interface plus two implementations:
  - QdrantVectorStoreManager: primary cloud backend
  - FAISSVectorStoreManager: local in-memory fallback

The rest of the app only depends on the interface methods:
  - store_exists(document_id)
  - create_store(documents, document_id)
  - search(document_id, query_vector, top_k)
  - close()

The startup factory tries Qdrant first and falls back to FAISS if Qdrant
cannot be initialized. This keeps the fallback isolated and easy to remove.
"""

from __future__ import annotations

from abc import ABC, abstractmethod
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


class VectorStoreManager(ABC):
    """
    Base vector store interface used across the app.

    Downstream services depend on this class, not on the concrete backend.
    """

    backend_name: str

    @abstractmethod
    def store_exists(self, document_id: str) -> bool:
        raise NotImplementedError

    @abstractmethod
    def create_store(self, documents: List[Document], document_id: str) -> None:
        raise NotImplementedError

    @abstractmethod
    def search(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        raise NotImplementedError

    @abstractmethod
    def get_chunks_by_index_range(self, document_id: str, start: int, end: int) -> List[Document]:
        """Get chunks by sequential index range. Used for pool generation to avoid semantic redundancy."""
        raise NotImplementedError

    @abstractmethod
    def close(self) -> None:
        raise NotImplementedError


class QdrantVectorStoreManager(VectorStoreManager):
    """
    Qdrant Cloud implementation of the vector store.
    """

    backend_name = "qdrant"

    def __init__(self):
        if not settings.QDRANT_URL:
            raise RuntimeError(
                "QDRANT_URL is not set in .env\n"
                "Add: QDRANT_URL=https://your-cluster.qdrant.io"
            )
        if not settings.QDRANT_API_KEY:
            raise RuntimeError(
                "QDRANT_API_KEY is not set in .env\n"
                "Add: QDRANT_API_KEY=your_api_key"
            )

        try:
            self._client = QdrantClient(
                url=settings.QDRANT_URL,
                api_key=settings.QDRANT_API_KEY,
                timeout=30.0,
            )
            logger.info("Qdrant client connected | url={}", settings.QDRANT_URL)
        except Exception as exc:
            raise RuntimeError(
                f"Cannot connect to Qdrant at {settings.QDRANT_URL}. "
                "Check that the cluster is running and accessible."
            ) from exc

        self._ensure_collection()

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
        else:
            logger.info("Qdrant collection '{}' already exists", collection_name)

        self._client.create_payload_index(
            collection_name=collection_name,
            field_name="document_id",
            field_schema=PayloadSchemaType.KEYWORD,
        )
        logger.info("Payload index ensured on 'document_id' field")

    def close(self) -> None:
        try:
            if getattr(self, "_client", None):
                self._client.close()
            logger.info("Qdrant client connection closed")
        except Exception as exc:
            logger.error("Error closing Qdrant client: {}", exc)

    def store_exists(self, document_id: str) -> bool:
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

        exists = result.count > 0
        logger.debug(
            "store_exists | document_id={} | count={} | exists={}",
            document_id,
            result.count,
            exists,
        )
        return exists

    def create_store(self, documents: List[Document], document_id: str) -> None:
        logger.info(
            "Indexing document into Qdrant | document_id={} | chunks={}",
            document_id,
            len(documents),
        )

        if not documents:
            logger.warning("No documents received for indexing | document_id={}", document_id)
            return

        embedding_model = get_embedding_model()
        texts = [doc.page_content for doc in documents]

        logger.info("Generating embeddings for {} chunks...", len(texts))
        vectors = embedding_model.embed_documents(texts)
        logger.info("Embeddings generated")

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
            batch = points[batch_start : batch_start + batch_size]
            self._client.upsert(
                collection_name=settings.QDRANT_COLLECTION_NAME,
                points=batch,
            )
            logger.debug(
                "Upserted batch | points {}-{} / {}",
                batch_start,
                batch_start + len(batch),
                len(points),
            )

        logger.info(
            "Document indexed into Qdrant | document_id={} | total_points={}",
            document_id,
            len(points),
        )

    def search(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        if not self.store_exists(document_id):
            raise FileNotFoundError(
                f"No indexed chunks found for document_id='{document_id}'. "
                "Please upload and index the document first."
            )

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

        logger.info(
            "Qdrant search complete | document_id={} | results={}",
            document_id,
            len(documents),
        )
        return documents

    def get_chunks_by_index_range(self, document_id: str, start: int, end: int) -> List[Document]:
        """Get chunks by sequential index range (not semantic). Used for pool generation."""
        if not self.store_exists(document_id):
            raise FileNotFoundError(f"No chunks for document_id={document_id}")

        results = []
        for idx in range(start, min(end, start + 100)):
            try:
                hit = self._client.retrieve(
                    collection_name=settings.QDRANT_COLLECTION_NAME,
                    ids=[idx],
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

        logger.debug(f"Qdrant index range | document_id={document_id} | start={start} | end={end} | found={len(results)}")
        return results


@dataclass
class _FaissDocumentStore:
    index: faiss.Index
    documents: List[Document]


class FAISSVectorStoreManager(VectorStoreManager):
    """
    Local in-memory FAISS fallback.

    This keeps the app usable if Qdrant is unavailable at startup.
    """

    backend_name = "faiss"

    def __init__(self):
        self._stores: Dict[str, _FaissDocumentStore] = {}
        self._lock = RLock()
        logger.info("FAISS fallback vector store initialized")

    def close(self) -> None:
        with self._lock:
            self._stores.clear()
        logger.info("FAISS fallback vector store cleared")

    def store_exists(self, document_id: str) -> bool:
        with self._lock:
            exists = document_id in self._stores and len(self._stores[document_id].documents) > 0
        logger.debug("FAISS store_exists | document_id={} | exists={}", document_id, exists)
        return exists

    def create_store(self, documents: List[Document], document_id: str) -> None:
        logger.info(
            "Indexing document into FAISS fallback | document_id={} | chunks={}",
            document_id,
            len(documents),
        )

        embedding_model = get_embedding_model()
        texts = [doc.page_content for doc in documents]

        if not texts:
            with self._lock:
                self._stores[document_id] = _FaissDocumentStore(
                    index=faiss.IndexFlatIP(EMBEDDING_DIM),
                    documents=[],
                )
            logger.warning("Empty document indexed into FAISS fallback | document_id={}", document_id)
            return

        vectors = np.asarray(embedding_model.embed_documents(texts), dtype="float32")
        faiss.normalize_L2(vectors)

        index = faiss.IndexFlatIP(vectors.shape[1])
        index.add(vectors)

        with self._lock:
            self._stores[document_id] = _FaissDocumentStore(
                index=index,
                documents=list(documents),
            )

        logger.info(
            "Document indexed into FAISS fallback | document_id={} | total_points={}",
            document_id,
            len(documents),
        )

    def search(self, document_id: str, query_vector: List[float], top_k: int) -> List[Document]:
        with self._lock:
            store = self._stores.get(document_id)

        if store is None or not store.documents:
            raise FileNotFoundError(
                f"No indexed chunks found for document_id='{document_id}'. "
                "Please upload and index the document first."
            )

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

        logger.info(
            "FAISS search complete | document_id={} | results={}",
            document_id,
            len(results),
        )
        return results

    def get_chunks_by_index_range(self, document_id: str, start: int, end: int) -> List[Document]:
        """Get chunks by sequential index range (not semantic). Used for pool generation."""
        with self._lock:
            store = self._stores.get(document_id)

        if store is None or not store.documents:
            raise FileNotFoundError(f"No chunks for document_id={document_id}")

        results = []
        for idx in range(start, min(end, len(store.documents))):
            if idx >= 0 and idx < len(store.documents):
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

        logger.debug(f"FAISS index range | document_id={document_id} | start={start} | end={end} | found={len(results)}")
        return results


def get_vector_store_manager_with_fallback() -> VectorStoreManager:
    """
    Instantiate the primary Qdrant backend, falling back to local FAISS if
    Qdrant cannot be initialized during startup.
    """

    try:
        manager = QdrantVectorStoreManager()
        logger.info("Vector store backend selected: qdrant")
        return manager
    except Exception as exc:
        logger.error("Qdrant unavailable at startup; using FAISS fallback: {}", exc)
        manager = FAISSVectorStoreManager()
        logger.info("Vector store backend selected: faiss")
        return manager
