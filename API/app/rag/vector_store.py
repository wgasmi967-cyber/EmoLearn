"""
app/rag/vector_store.py
────────────────────────────────────────────────────────────
Vector database management module — Qdrant Cloud backend.

MIGRATION FROM FAISS:
  Previous: one FAISS flat-file index per document on disk
  Current:  one Qdrant Cloud collection for ALL documents,
            filtered at query time by document_id metadata

WHY QDRANT OVER FAISS:
  - Persistent cloud storage — survives server restarts and redeployments
  - Concurrent write safety — multiple uploads don't corrupt the index
  - Native metadata filtering — filter by document_id at query time
  - Scalable — handles millions of vectors without memory overhead
  - Dashboard UI — inspect collections, vectors, and run test queries
  - No local disk management

COLLECTION DESIGN:
  One collection named "course_documents" holds chunks from ALL documents.
  Each point (vector) carries a payload:
    {
      "document_id": str,    ← used to filter search by document
      "filename":    str,    ← original PDF filename
      "chunk_index": int,    ← position of this chunk in the document
      "text":        str,    ← the actual chunk text (returned with results)
    }

  At retrieval time: search with filter document_id == target
  This replaces the per-document FAISS index approach entirely.

EMBEDDING DIMENSION:
  all-MiniLM-L6-v2 produces 384-dimensional vectors.
  The Qdrant collection is created with size=384, distance=Cosine.
────────────────────────────────────────────────────────────
"""

from typing import List

from langchain.schema import Document
from qdrant_client import QdrantClient
from qdrant_client.models import (
    PayloadSchemaType,
    Distance,
    FieldCondition,
    Filter,
    MatchValue,
    PointStruct,
    VectorParams,
)

from app.rag.embeddings import get_embedding_model
from app.utils.config import settings
from app.utils.logger import logger


# ── Embedding dimension ────────────────────────────────────────────────────────
# Must match the output dimension of EMBEDDING_MODEL_NAME.
# all-MiniLM-L6-v2 → 384 dimensions.
EMBEDDING_DIM = 384


class VectorStoreManager:
    """
    Manages document chunk storage and retrieval using Qdrant Cloud.

    All document chunks are stored in a single Qdrant collection.
    Documents are identified and filtered by their document_id metadata field.

    The public interface is identical to the old FAISS-based manager:
      - store_exists(document_id) → bool
      - create_store(documents, document_id)
      - load_store(document_id) → used by retriever for similarity search

    Internal implementation switches from FAISS flat files to Qdrant Cloud.
    Nothing outside this file needs to change.
    """

    def __init__(self):
        """
        Initialize Qdrant client and ensure the collection exists.

        The collection is created once on first startup if it doesn't exist.
        Subsequent startups skip creation — Qdrant Cloud persists the data.
        """
        # ── Validate config ───────────────────────────────────────────────────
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

        # ── Connect to Qdrant Cloud with timeout ───────────────────────────
        try:
            self._client = QdrantClient(
                url=settings.QDRANT_URL,
                api_key=settings.QDRANT_API_KEY,
                timeout=30.0,  # seconds
                
            )

            logger.info(f"✅ Qdrant client connected | url={settings.QDRANT_URL}")
        except Exception as e:
            logger.error(f"❌ Failed to connect to Qdrant: {e}")
            raise RuntimeError(
                f"Cannot connect to Qdrant at {settings.QDRANT_URL}. "
                f"Check that Qdrant Cloud cluster is running and accessible."
            ) from e

        # ── Ensure collection exists ──────────────────────────────────────────
        self._ensure_collection()
        print("DEBUG URL:", repr(settings.QDRANT_URL))
        print("DEBUG KEY:", repr(settings.QDRANT_API_KEY))

    def _ensure_collection(self) -> None:
        """
        Create the Qdrant collection if it doesn't already exist.

        Called once at startup. Safe to call multiple times — skips creation
        if the collection already exists.

        Collection config:
          - name:     settings.QDRANT_COLLECTION_NAME ("course_documents")
          - vectors:  384-dimensional, cosine distance
          - storage:  cloud-persistent (Qdrant Cloud manages this)
        """
        collection_name = settings.QDRANT_COLLECTION_NAME

        # Check if collection already exists
        existing = [c.name for c in self._client.get_collections().collections]

        if collection_name not in existing:
            # Create collection with correct vector dimensions and distance metric
            self._client.create_collection(
                collection_name=collection_name,
                vectors_config=VectorParams(
                    size=EMBEDDING_DIM,
                    distance=Distance.COSINE,
                ),
            )
            logger.info(
                f"Qdrant collection created | "
                f"name={collection_name} | "
                f"dim={EMBEDDING_DIM} | "
                f"distance=cosine"
            )
        else:
            logger.info(f"Qdrant collection '{collection_name}' already exists")

        # ── Create payload index on document_id ──────────────────────────────
        # Required for filtered search and count operations.
        # Safe to call on existing collections — Qdrant ignores if already set.
        self._client.create_payload_index(
            collection_name=collection_name, 
            field_name="document_id",
            field_schema=PayloadSchemaType.KEYWORD,
        )
        logger.info(f"Payload index ensured on 'document_id' field")

    def close(self) -> None:
        """
        Close the Qdrant client connection.
        
        Called during app shutdown to cleanly release resources.
        Safe to call if already closed.
        """
        try:
            if self._client:
                self._client.close()
            logger.info(" Qdrant client connection closed")
        except Exception as e:
            logger.error(f"Error closing Qdrant client: {e}")

    def store_exists(self, document_id: str) -> bool:
        """
        Check if any chunks for this document_id exist in Qdrant.

        Used to avoid re-indexing the same document twice.

        Args:
            document_id: Unique document identifier

        Returns:
            True if at least one chunk exists for this document_id
        """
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
        logger.debug(f"store_exists | document_id={document_id} | count={result.count} | exists={exists}")
        return exists

    def create_store(
        self,
        documents: List[Document],
        document_id: str,
    ) -> None:
        """
        Embed and upsert document chunks into the Qdrant collection.

        Process:
          1. Extract text from each LangChain Document chunk
          2. Generate 384-dim embeddings for all chunks in one batch
          3. Build Qdrant PointStructs with vector + payload (metadata)
          4. Upsert all points into the collection

        Upsert (not insert) is used so re-uploading a document safely
        overwrites its previous chunks without duplicates.

        Args:
            documents:   List of chunked LangChain Document objects
            document_id: UUID assigned to this document at upload time
        """
        logger.info(
            f"Indexing document into Qdrant | "
            f"document_id={document_id} | "
            f"chunks={len(documents)}"
        )

        embedding_model = get_embedding_model()

        # ── Extract texts for batch embedding ─────────────────────────────────
        texts = [doc.page_content for doc in documents]

        # ── Embed all chunks in one batch call ────────────────────────────────
        # embed_documents() returns List[List[float]], one vector per chunk
        logger.info(f"Generating embeddings for {len(texts)} chunks...")
        vectors = embedding_model.embed_documents(texts)
        logger.info("Embeddings generated")

        # ── Build Qdrant points ───────────────────────────────────────────────
        # Each point = one chunk vector + metadata payload
        # Point ID = sequential integer within this document's chunks
        # We offset by document_id hash to avoid collisions across documents
        import hashlib
        id_offset = int(hashlib.md5(document_id.encode()).hexdigest(), 16) % (10 ** 9)

        points = [
            PointStruct(
                id=id_offset + i,
                vector=vectors[i],
                payload={
                    "document_id": document_id,
                    "filename":    doc.metadata.get("filename", ""),
                    "chunk_index": doc.metadata.get("chunk_index", i),
                    "text":        doc.page_content,
                },
            )
            for i, doc in enumerate(documents)
        ]

        # ── Upsert into Qdrant ────────────────────────────────────────────────
        # Batch upsert in chunks of 100 to avoid payload size limits
        batch_size = 100
        for batch_start in range(0, len(points), batch_size):
            batch = points[batch_start: batch_start + batch_size]
            self._client.upsert(
                collection_name=settings.QDRANT_COLLECTION_NAME,
                points=batch,
            )
            logger.debug(
                f"Upserted batch | "
                f"points {batch_start}-{batch_start + len(batch)} / {len(points)}"
            )

        logger.info(
            f"Document indexed into Qdrant | "
            f"document_id={document_id} | "
            f"total_points={len(points)}"
        )

    def search(
        self,
        document_id: str,
        query_vector: List[float],
        top_k: int,
    ) -> List[Document]:
        """
        Search for the most similar chunks for a query vector,
        filtered to a specific document.

        Args:
            document_id:  Only return chunks belonging to this document
            query_vector: 384-dim embedding of the search query
            top_k:        Number of results to return

        Returns:
            List of LangChain Document objects with text and metadata

        Raises:
            FileNotFoundError: if no chunks exist for this document_id
        """
        if not self.store_exists(document_id):
            raise FileNotFoundError(
                f"No indexed chunks found for document_id='{document_id}'. "
                f"Please upload and index the document first."
            )

        # ── Filtered similarity search ────────────────────────────────────────
        # Filter restricts search to chunks belonging to this document only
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
            with_payload=True,   # include text and metadata in results
        )

        # ── Convert Qdrant results → LangChain Documents ──────────────────────
        documents = [
            Document(
                page_content=hit.payload["text"],
                metadata={
                    "document_id": hit.payload["document_id"],
                    "filename":    hit.payload["filename"],
                    "chunk_index": hit.payload["chunk_index"],
                    "score":       hit.score,
                },
            )
            for hit in results
        ]

        logger.info(
            f"Qdrant search complete | "
            f"document_id={document_id} | "
            f"results={len(documents)}"
        )

        return documents