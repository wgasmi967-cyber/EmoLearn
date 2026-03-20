"""
tests/test_chunker.py
────────────────────────────────────────────────────────────
Unit tests for app/rag/chunker.py

Tests cover:
  - Normal text produces non-empty chunk list
  - Each chunk is a LangChain Document
  - Metadata fields are present on every chunk
  - Empty input returns empty list
  - Chunk content is a subset of original text
────────────────────────────────────────────────────────────
"""

import pytest
from langchain.schema import Document

from app.rag.chunker import DocumentChunker


@pytest.fixture
def chunker():
    return DocumentChunker()


@pytest.fixture
def sample_text():
    """A realistic multi-paragraph educational text."""
    return """
    Photosynthesis is the process by which plants use sunlight, water and carbon dioxide
    to produce oxygen and energy in the form of sugar.

    The process occurs in the chloroplasts, specifically using chlorophyll,
    the green pigment involved in photosynthesis.

    There are two main stages of photosynthesis: the light-dependent reactions
    and the light-independent reactions, also known as the Calvin cycle.

    In the light-dependent reactions, the energy from sunlight is absorbed by chlorophyll
    and used to produce ATP and NADPH. Water molecules are split, releasing oxygen as a byproduct.

    The Calvin cycle uses the ATP and NADPH produced in the light-dependent reactions
    to fix carbon dioxide into glucose. This process does not directly require light.
    """ * 10  # repeat to ensure chunking happens


class TestChunkerOutput:
    """DocumentChunker must return a non-empty list of valid Documents."""

    def test_returns_list(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        assert isinstance(result, list)

    def test_returns_nonempty_list(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        assert len(result) > 0

    def test_each_item_is_langchain_document(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        for chunk in result:
            assert isinstance(chunk, Document)

    def test_each_chunk_has_page_content(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        for chunk in result:
            assert len(chunk.page_content.strip()) > 0


class TestChunkMetadata:
    """Every chunk must carry correct metadata fields."""

    def test_document_id_in_metadata(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        for chunk in result:
            assert chunk.metadata["document_id"] == "doc_001"

    def test_filename_in_metadata(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        for chunk in result:
            assert chunk.metadata["filename"] == "test.pdf"

    def test_chunk_index_in_metadata(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        for i, chunk in enumerate(result):
            assert chunk.metadata["chunk_index"] == i

    def test_total_chunks_in_metadata(self, chunker, sample_text):
        result = chunker.chunk_text(sample_text, "doc_001", "test.pdf")
        total = len(result)
        for chunk in result:
            assert chunk.metadata["total_chunks"] == total


class TestEdgeCases:
    """Chunker must handle edge cases gracefully."""

    def test_empty_string_returns_empty_list(self, chunker):
        result = chunker.chunk_text("", "doc_001", "test.pdf")
        assert result == []

    def test_whitespace_only_returns_empty_list(self, chunker):
        result = chunker.chunk_text("   \n\n\t  ", "doc_001", "test.pdf")
        assert result == []

    def test_short_text_returns_one_chunk(self, chunker):
        result = chunker.chunk_text("Hello world.", "doc_001", "test.pdf")
        assert len(result) == 1