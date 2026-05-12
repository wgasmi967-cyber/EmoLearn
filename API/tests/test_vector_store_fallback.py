import pytest

from langchain.schema import Document

import app.rag.vector_store as vector_store


class FakeEmbeddingModel:
    def __init__(self, vectors):
        self.vectors = vectors

    def embed_documents(self, texts):
        return [self.embed_query(text) for text in texts]

    def embed_query(self, text):
        return self.vectors[text]


@pytest.fixture
def fake_embeddings():
    return FakeEmbeddingModel(
        {
            "alpha chunk": [1.0, 0.0, 0.0],
            "beta chunk": [0.0, 1.0, 0.0],
            "alpha query": [1.0, 0.0, 0.0],
        }
    )


@pytest.fixture(autouse=True)
def reset_singleton():
    """Reset singleton before each test."""
    vector_store._vector_store_instance = None
    yield
    vector_store._vector_store_instance = None


def test_faiss_vector_store_create_and_search(monkeypatch, fake_embeddings, monkeypatch_settings):
    """Test FAISS fallback when Qdrant unavailable."""
    monkeypatch.setattr(vector_store, "get_embedding_model", lambda: fake_embeddings)
    monkeypatch.setattr(vector_store.settings, "QDRANT_URL", "")
    monkeypatch.setattr(vector_store.settings, "QDRANT_API_KEY", "")

    manager = vector_store.VectorStoreManager()
    assert manager.backend_name == "faiss"

    documents = [
        Document(page_content="alpha chunk", metadata={"filename": "course.pdf", "chunk_index": 0}),
        Document(page_content="beta chunk", metadata={"filename": "course.pdf", "chunk_index": 1}),
    ]

    manager.create_store(documents, "doc-1")

    assert manager.store_exists("doc-1") is True

    results = manager.search("doc-1", fake_embeddings.embed_query("alpha query"), top_k=1)

    assert len(results) == 1
    assert results[0].page_content == "alpha chunk"
    assert results[0].metadata["chunk_index"] == 0
    assert results[0].metadata["document_id"] == "doc-1"
    assert results[0].metadata["score"] == pytest.approx(1.0, rel=1e-6)


def test_singleton_returns_same_instance(monkeypatch_settings):
    """Test that factory returns same instance."""
    vector_store._vector_store_instance = None

    manager1 = vector_store.get_vector_store_manager_with_fallback()
    manager2 = vector_store.get_vector_store_manager_with_fallback()

    assert manager1 is manager2


def test_get_chunks_cyclic_faiss(monkeypatch, fake_embeddings, monkeypatch_settings):
    """Test get_chunks_cyclic with FAISS backend."""
    monkeypatch.setattr(vector_store, "get_embedding_model", lambda: fake_embeddings)
    monkeypatch.setattr(vector_store.settings, "QDRANT_URL", "")
    monkeypatch.setattr(vector_store.settings, "QDRANT_API_KEY", "")

    manager = vector_store.VectorStoreManager()

    documents = [
        Document(page_content=f"chunk {i}", metadata={"filename": "course.pdf", "chunk_index": i})
        for i in range(10)
    ]
    manager.create_store(documents, "doc-1")

    chunks = manager.get_chunks_cyclic("doc-1", start_offset=0, count=5)

    assert len(chunks) == 5
    assert chunks[0].page_content == "chunk 0"
    assert chunks[4].page_content == "chunk 4"