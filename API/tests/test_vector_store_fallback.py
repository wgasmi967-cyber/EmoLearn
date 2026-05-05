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


def test_faiss_vector_store_create_and_search(monkeypatch, fake_embeddings):
    monkeypatch.setattr(vector_store, "get_embedding_model", lambda: fake_embeddings)

    manager = vector_store.FAISSVectorStoreManager()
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


def test_factory_falls_back_to_faiss(monkeypatch):
    class BrokenQdrant(vector_store.QdrantVectorStoreManager):
        def __init__(self):
            raise RuntimeError("qdrant is down")

    monkeypatch.setattr(vector_store, "QdrantVectorStoreManager", BrokenQdrant)

    manager = vector_store.get_vector_store_manager_with_fallback()

    assert isinstance(manager, vector_store.FAISSVectorStoreManager)
    assert manager.backend_name == "faiss"
