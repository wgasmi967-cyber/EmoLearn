"""
app/rag/chunker.py
────────────────────────────────────────────────────────────
Document chunking module.

WHY DO WE CHUNK?
LLMs have a context window limit (e.g. 4096 tokens).
We cannot feed the entire PDF to the model.
Instead, we split the document into small overlapping chunks,
embed each chunk, and only retrieve the relevant ones at query time.

CHUNKING STRATEGY:
We use RecursiveCharacterTextSplitter from LangChain.
It tries to split on paragraphs first, then sentences, then words.
This preserves semantic meaning better than naive character splitting.

OVERLAP:
Each chunk overlaps with the previous one by CHUNK_OVERLAP tokens.
This ensures that sentences at chunk boundaries are not lost.

Example:
  Document: [----chunk1----][--overlap--][----chunk2----]
────────────────────────────────────────────────────────────
"""

from typing import List
from langchain.text_splitter import RecursiveCharacterTextSplitter
from langchain_core.documents import Document

from app.utils.config import settings
from app.utils.logger import logger


class DocumentChunker:
    """
    Splits raw document text into overlapping semantic chunks
    ready for embedding and vector storage.
    """

    def __init__(self):
        """
        Initialize the text splitter with config values.

        chunk_size: target size of each chunk in characters
                    (~600 chars ≈ 150 tokens for most tokenizers)
        chunk_overlap: how many characters to repeat between chunks
                       ensures context is not lost at boundaries
        """
        self.splitter = RecursiveCharacterTextSplitter(
            chunk_size=settings.CHUNK_SIZE * 4,   # characters (approx 4 chars/token)
            chunk_overlap=settings.CHUNK_OVERLAP * 4,
            # Try splitting at these separators in order of preference
            separators=["\n\n", "\n", ". ", " ", ""],
            length_function=len,
        )
        logger.debug(
            f"DocumentChunker initialized | "
            f"chunk_size={settings.CHUNK_SIZE} tokens | "
            f"overlap={settings.CHUNK_OVERLAP} tokens"
        )

    def chunk_text(self, text: str, document_id: str, filename: str) -> List[Document]:
        """
        Split raw text into LangChain Document objects.

        Each Document contains:
        - page_content: the text of the chunk
        - metadata: document_id, filename, chunk_index
                    (metadata is stored in the vector DB alongside the embedding)

        Args:
            text:        Full extracted text from the PDF
            document_id: ID of the source document (for retrieval filtering)
            filename:    Original filename (for display purposes)

        Returns:
            List of LangChain Document objects ready for embedding
        """
        if not text or not text.strip():
            logger.warning(f"Empty text received for document {document_id}")
            return []

        # Split into raw string chunks
        raw_chunks = self.splitter.split_text(text)

        # Wrap each chunk in a LangChain Document with metadata
        documents = []
        for idx, chunk_text in enumerate(raw_chunks):
            doc = Document(
                page_content=chunk_text,
                metadata={
                    "document_id": document_id,  # Used to filter retrieval per document
                    "filename": filename,
                    "chunk_index": idx,
                    "total_chunks": len(raw_chunks),
                }
            )
            documents.append(doc)

        logger.info(
            f"Chunking complete | document_id={document_id} | "
            f"{len(raw_chunks)} chunks created from {len(text)} characters"
        )
        return documents