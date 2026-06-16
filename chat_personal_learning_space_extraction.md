# 1. Feature Overview
- The chat / personal learning space is the mobile chat feature implemented in `frontend/emolearn/lib/Mobile/Chat/ChatScreen.dart` with state handled by `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart`.
- Inside this space, the learner can:
  - start and resume chat conversations
  - upload a PDF from the chat
  - ask natural-language questions
  - request study outputs such as assignment/quiz, flashcards, and summary
  - reopen previous chat sessions
- The feature is directly connected to:
  - PDF upload through `POST /documents/upload`
  - document-based Q&A through `POST /chat/message`
  - retrieval over indexed PDF chunks through `DocumentRetriever`
  - assignment generation through `ChatStudyService` + `RAGAgent`
  - flashcard generation through `ChatStudyService` + `FlashcardService`
  - summary generation through `ChatStudyService` + `CourseSummaryService`
- Relationship between chat and course features:
  - the chat can upload the PDF and trigger study choices
  - the same uploaded PDF is also stored as a course-like object in Firestore under the user
  - the same indexed document knowledge is reused for chat answers, summaries, flashcards, and generated assignments
- Sprint placement based on implementation only:
  - `Sprint 3`: the personal chat space itself, chat UI, conversation history, and LLM interaction fit naturally here
  - `Sprint 4`: PDF upload, document-based study generation, summary, flashcards, and assignment/session integration fit naturally here
  - Recommended classification: `split between Sprint 3 and Sprint 4`
  - Justification: the code shows a distinct chat subsystem plus a document/course generation subsystem reused by that chat

# 2. Frontend Implementation
| File path | Screen/class/widget/service | Role | Main user actions | API calls triggered | Navigation flow |
|---|---|---|---|---|---|
| `frontend/emolearn/lib/Mobile/Chat/ChatScreen.dart` | `ChatScreen`, `_ChatView` | main personal learning/chat UI | open sessions sheet, view messages, tap study actions, open generated assignment/flashcards/summary | indirect through `ChatProvider` | learner enters chat screen, interacts, then can open `CardWidget`, `FlashcardsScreen`, or `CourseSummaryBottomSheet` |
| `frontend/emolearn/lib/Mobile/Chat/ChatInputBar.dart` | `ChatInputBar` | input area for text and attachments | attach PDF, attach image, take photo, send message | indirect through `ChatProvider.confirmAndSend()` and `sendMessage()` | stays inside chat screen |
| `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart` | `ChatProvider` | main frontend orchestration layer | start conversation, upload PDF, send message, load/resume/end sessions, fetch history, start quiz session | `/chat/start`, `/chat/message`, `/chat/end`, `/chat/conversations`, `/chat/resume`, `/chat/history`, `/documents/upload`, `/session/start` | called by chat screen/input bar; can also open recent course and persist local state |
| `frontend/emolearn/lib/services/session_question_service.dart` | `SessionQuestionService` | fetches prepared quiz questions after a session starts | poll for next question | `GET /session/next` | used after quiz session startup |
| `frontend/emolearn/lib/Mobile/Assignment/Card.dart` | `CardWidget` | displays generated assignment/quiz payload | review generated quiz content | no direct API call in this widget | opened from chat study result or upload flow |
| `frontend/emolearn/lib/Mobile/Course/course_summary_bottom_sheet.dart` | `CourseSummaryBottomSheet` | displays summary result | read/share summary | may trigger summary fetch through `CourseSummaryService` if not preloaded | opened from chat study result |
| `frontend/emolearn/lib/Mobile/Course/flashcards_bottom_sheet.dart` | `FlashcardsScreen` | displays flashcard deck | review cards, save progress | uses `CourseFlashcardService.saveProgress()` | opened from chat study result |
| `frontend/emolearn/lib/services/course_summary_service.dart` | `CourseSummaryService` | typed frontend client for course summary | fetch summary payload | `POST /api/courses/{courseId}/summary` | reused outside chat and in bottom sheet |
| `frontend/emolearn/lib/services/course_flashcard_service.dart` | `CourseFlashcardService` | typed frontend client for flashcards | fetch flashcards, save progress | `POST /api/courses/{courseId}/flashcards`, `POST /api/courses/{courseId}/flashcards/progress` | reused outside chat and in flashcard screen |

## Frontend behavior notes
- Chat session identifiers:
  - backend conversation ID is stored locally in SharedPreferences by `ChatProvider`
  - local keys include:
    - `chat_conversation_id_<userId>`
    - `chat_messages_<userId>_<conversationId>`
    - `chat_sessions_<userId>`
- Local file persistence:
  - attached PDFs are copied into app documents storage under `chat_pdfs`
  - attached images are copied under `chat_images`
- Firestore writes from chat:
  - uploaded PDF is mirrored into `users/{uid}/courses/{documentId}`
  - recent course is stored in `users/{uid}.Recent_Course`

# 3. Backend Implementation
| File path | Route/controller/service/schema | Role | Inputs | Outputs | Error handling | Dependencies |
|---|---|---|---|---|---|---|
| `API/app/chat/routes.py` | chat router | exposes chat conversation endpoints | `user_id`, `conversation_id`, `message` | JSON conversation metadata/history/responses | wraps failures with HTTP 500; 404 on missing conversation in resume/end | `ChatSessionService`, `ChatOrchestratorService`, `ChatHistoryService` |
| `API/app/chat/chat_session_service.py` | `ChatSessionService` | stores live chat state in Redis | `user_id`, `conversation_id`, `ChatConversationState` | session state object | logs parse/update failures, returns `None`/`False` best-effort | Redis via `get_redis()` |
| `API/app/chat/chat_history_service.py` | `ChatHistoryService` | persists conversations and message history in Firestore | `user_id`, `conversation_id`, `ChatMessage`, `ChatConversationState` | history payload and conversation list | logs and returns safe fallback lists / `None` | Firestore |
| `API/app/chat/chat_memory_service.py` | `ChatMemoryService` | stores recent messages and compressed summary in state | conversation id and messages | updated conversation state | best-effort persistence, warning on missing state | `ChatSessionService` |
| `API/app/chat/chat_intent_router.py` | `ChatIntentRouter` | decides whether retrieval is needed from similarity score | similarity score | `mode`, `needs_retrieval` | fallback to smalltalk if misused | `settings.RETRIEVER_CONFIDENCE_THRESHOLD` |
| `API/app/chat/chat_orchestrator_service.py` | `ChatOrchestratorService` | main chat processing pipeline | `conversation_id`, `user_id`, `message_text` | assistant response, mode, actions, optional `study_result` | catches retrieval/LLM errors and returns fallback response text | `ChatSessionService`, `ChatMemoryService`, `ChatHistoryService`, `ChatStudyService`, `DocumentRetriever`, Hugging Face router API |
| `API/app/chat/chat_study_service.py` | `ChatStudyService` | converts uploaded PDFs into study actions and outputs | conversation state, user id, intent | `ChatStudyResult` for `quiz`, `flashcards`, or `summary` | if metadata missing, builds fallback metadata; retrieval fallback uses all chunks | `DocumentRetriever`, `RAGAgent`, `CourseSummaryService`, `FlashcardService`, `CourseService` |
| `API/app/chat/schemas.py` | chat schemas | defines request/state/message/result contracts | chat request payloads | Pydantic models | schema validation by FastAPI/Pydantic | none |
| `API/app/api/routes.py` | document + session routes | handles upload and course/session generation | multipart PDF upload; session params | `DocumentUploadResponse`, session start/next/end payloads | rejects non-PDF, empty files, not found, queue errors | `DocumentProcessor`, `ChatStudyService`, `SessionManager`, `VectorStoreManager` |
| `API/app/services/document_processor.py` | `DocumentProcessor` | upload → save PDF → extract text → chunk → index → metadata | raw PDF bytes, filename | `DocumentUploadResponse` | raises on empty PDF, unreadable PDF, no chunks | `DocumentChunker`, `VectorStoreManager`, `CourseService`, `QuestionRegistry` |
| `API/app/services/course_service.py` | `CourseService` | metadata extraction and Firestore course storage | `document_id`, text, filename | `CourseMetadata` | falls back to inferred metadata when LLM extraction fails | Hugging Face router API, Firestore, Redis |
| `API/app/rag/chunker.py` | `DocumentChunker` | splits extracted text into overlapping chunks | text, document id, filename | LangChain `Document` chunks | returns empty list on blank text | LangChain splitter, config settings |
| `API/app/rag/embeddings.py` | embedding singleton | loads sentence transformer embeddings | query text or chunk texts | 384-d embeddings | singleton reuse, no custom fallback | `sentence-transformers/all-MiniLM-L6-v2` |
| `API/app/rag/vector_store.py` | `VectorStoreManager` | stores and searches vectors | document id, vectors, query vector | retrieved chunks with scores | Qdrant fallback to FAISS | Qdrant, FAISS, embeddings |
| `API/app/rag/retriever.py` | `DocumentRetriever` | embeds query and performs semantic retrieval | `document_id`, `query`, `top_k` | ranked chunks | raises if no document index exists | embedding model, vector store |
| `API/app/rag/rag_agent.py` | `RAGAgent` | calls the LLM for quiz or custom prompt generation | prompt or retrieved context | generated raw text / quiz | retries up to configured attempts, raises on repeated failure | Hugging Face router API |
| `API/app/services/course_summary_service.py` | `CourseSummaryService` | generates and caches summaries | `course_id`, `user_id`, optional metadata override | structured summary payload | fallback summary if LLM fails | retriever, vector store, Firestore, Hugging Face router API |
| `API/app/services/flashcard_service.py` | `FlashcardService` | generates and caches flashcards | `course_id`, `user_id`, difficulty/language | structured flashcard deck payload | fallback flashcards if LLM fails | retriever, vector store, Firestore, Hugging Face router API |

# 4. API Endpoints
| Endpoint | HTTP method | Purpose | Request body or parameters | Response data | Related frontend caller | Related backend service |
|---|---|---|---|---|---|---|
| `/chat/start` | `POST` | create new personal chat conversation | `{user_id}` | `conversation_id`, `meta` | `ChatProvider._ensureConversationStarted()` | `ChatSessionService.create`, `ChatHistoryService.create_conversation` |
| `/chat/message` | `POST` | process learner message and optionally generate study output | `{conversation_id, user_id, message}` | `response`, `mode_used`, `message_type`, `actions`, `study_result` | `ChatProvider.sendMessage()` | `ChatOrchestratorService.process_message()` |
| `/chat/conversations` | `GET` | list past conversations | `user_id` query | `conversations[]` | `ChatProvider.fetchConversations()` | `ChatHistoryService.list_conversations()` |
| `/chat/history` | `GET` | load persisted message history | `conversation_id`, `user_id` query | `messages[]`, `meta` | `ChatProvider.fetchHistory()` | `ChatHistoryService.load_history()` |
| `/chat/resume` | `POST` | rebuild state and reopen a conversation | `{conversation_id, user_id}` | `messages[]`, `meta` | `ChatProvider._resumeConversation()` | `ChatHistoryService.rebuild_state()`, `ChatSessionService.update()` |
| `/chat/end` | `POST` | finalize conversation and clear live state | `{conversation_id, user_id}` | `{status: ended}` | `ChatProvider._endConversation()` | `ChatHistoryService.finalize_conversation()`, `ChatSessionService.clear()` |
| `/documents/upload` | `POST` | upload and index PDF | multipart: `user_id`, `file`, optional `user_message`, optional `conversation_id` | `document_id`, `course_id`, `course_name`, `details`, `assistant_message`, `starter_questions` | `ChatProvider._analyzeDocument()`, `UploadCourse.dart`, `CourseDetailScreen.dart` | `DocumentProcessor.process_document()` |
| `/session/start` | `POST` | initialize adaptive assignment session | `SessionStartRequest` with `user_id`, `session_id`, `course_id`, optional `quiz_id`, metadata fields | `status`, ids, difficulty, queued count | `ChatProvider.startQuizForDocument()`, `FirebaseCourseScreen.dart`, `UploadCourse.dart`, `CourseDetailScreen.dart` | `SessionManager.initialize_session()`, learning progress, question queue setup |
| `/session/next` | `GET` | fetch next prepared question | `user_id`, `session_id`, optional `document_id`, `quiz_id` query | question payload, hint, encouragement, course info | `SessionQuestionService.fetchNextQuestionWithRetry()` | queue + knowledge state services |
| `/api/courses/{course_id}/summary` | `POST` | generate/load summary | `{courseId, userId, language, forceRegenerate}` | structured summary JSON | `CourseSummaryService.fetchSummary()` | `CourseSummaryService.get_summary()` |
| `/api/courses/{course_id}/flashcards` | `POST` | generate/load flashcards | `{courseId, userId, language, difficulty, forceRegenerate}` | structured flashcard deck JSON | `CourseFlashcardService.fetchFlashcards()` | `FlashcardService.get_flashcards()` |
| `/api/courses/{course_id}/flashcards/progress` | `POST` | save flashcard progress | course/user/card progress fields | stored progress and optional completion data | `CourseFlashcardService.saveProgress()` | `FlashcardService.store_progress()` / `complete_session()` |

## Partially implemented or unclear endpoint usage
- `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart` contains `generateQuizForDocument()` that posts `{document_id, difficulty, num_questions}` to `/session/start`.
- The backend `SessionStartRequest` is not shaped for that payload.
- The clearly compatible path is `startQuizForDocument()`, which sends `user_id`, `session_id`, `course_id`, and `quiz_id`.
- Recommended status: `Partially implemented / Needs confirmation`.

# 5. Data Storage
## Uploaded PDFs
- Stored on backend local filesystem in `settings.UPLOAD_DIR`
- Config default: `./uploads`
- Implemented in `API/app/services/document_processor.py`

## Extracted text and chunks
- Full extracted text is processed in memory during upload
- Chunks are created by `API/app/rag/chunker.py`
- Chunks are stored indirectly in the vector store backend with metadata:
  - `document_id`
  - `filename`
  - `chunk_index`
  - `text`

## Embeddings and vectors
- Primary backend: Qdrant collection `course_documents`
- Fallback backend: in-memory FAISS index per document
- Implemented in `API/app/rag/vector_store.py`

## Chat history
- Firestore path:
  - `chat_histories/{user_id}/conversations/{conversation_id}`
  - messages stored in nested `messages` subcollection
- Live conversation state is also stored in Redis key:
  - `chat:{conversation_id}`

## Generated assignments
- In chat flow, generated assignment payload is returned as `study_result` from `/chat/message`
- It is displayed in `CardWidget`
- No dedicated backend persistence for chat-generated assignment payload was found
- Status: `partially ephemeral / not clearly persisted`

## Generated summaries
- Cached in Firestore under:
  - `courses/{course_id}.summary_cache`
- Also cached client-side in `CourseSummaryService._cache`

## Generated flashcards
- Cached in Firestore under:
  - `courses/{course_id}.flashcards_cache`
- Progress stored in:
  - `users/{user_id}/flashcard_sessions/{course_id}`
- Also cached client-side in `CourseFlashcardService._cache`

## Chat-side user course mirroring
- After upload, chat provider writes a course entry to:
  - `users/{uid}/courses/{documentId}`
- It also updates:
  - `users/{uid}.Recent_Course`

## Local frontend persistence
- SharedPreferences stores:
  - active conversation id
  - per-conversation message cache
  - chat sessions index
- App documents directory stores copied files:
  - `chat_pdfs`
  - `chat_images`

# 6. RAG and LLM Flow
1. The learner opens the chat/personal learning space.
2. The learner attaches a PDF in `ChatInputBar`.
3. `ChatProvider.confirmAndSend()` sends the file to `POST /documents/upload`.
4. `DocumentProcessor` saves the PDF to `./uploads` with a generated UUID filename.
5. `DocumentProcessor` extracts text using `pypdf.PdfReader`.
6. `DocumentChunker` splits the text into overlapping chunks using `RecursiveCharacterTextSplitter`.
7. `VectorStoreManager.create_store()` embeds each chunk using `sentence-transformers/all-MiniLM-L6-v2`.
8. The vectors are stored in Qdrant if available, otherwise in FAISS fallback.
9. `CourseService.extract_metadata()` calls the LLM to infer course metadata and starter questions.
10. `CourseService.store_metadata_in_firebase()` stores the course in Firestore collection `courses`.
11. If `conversation_id` was supplied, `ChatStudyService.register_uploaded_document()` links the uploaded document to the chat conversation state.
12. The frontend receives `document_id`, `course_name`, `details`, and an assistant message.
13. The chat UI shows study-choice actions such as assignment, flashcards, and summary.
14. When the learner asks a question or sends a study keyword, `POST /chat/message` is called.
15. `ChatOrchestratorService` loads live state from Redis or rebuilds it from Firestore history.
16. If the chat has uploaded documents and the learner asks for summary/flashcards/quiz, `ChatStudyService.detect_intent()` routes to a study-generation path.
17. For normal document Q&A, `DocumentRetriever` embeds the query and searches the document chunks.
18. Retrieved chunks are grouped into larger parent contexts when retrieval is accepted.
19. `ChatIntentRouter` compares top similarity score to `RETRIEVER_CONFIDENCE_THRESHOLD`.
20. If retrieval is strong enough, the LLM is prompted to answer using only retrieved context.
21. If there is no document context, the orchestrator falls back to a general LLM chat prompt using conversation summary and recent messages.
22. The assistant response is stored in Firestore history and recent memory in Redis state.
23. For summaries, `ChatStudyService` collects course text from retrieved chunks and calls `CourseSummaryService.generate_summary_payload()`.
24. For flashcards, it collects course text and calls `FlashcardService.generate_flashcards_payload()`.
25. For assignment generation, it collects chunks and calls `RAGAgent._generate_from_context()` to build a quiz payload.

## Reuse of document knowledge
- Summary, flashcards, and quiz generation all reuse the same indexed PDF content.
- They differ mainly in:
  - retrieval query wording
  - output schema
  - frontend display component

# 7. Chat Use Cases
## Use Case 1: Ask a Question About an Uploaded PDF
- Main actor: Learner
- Goal: Obtain an answer grounded in the uploaded document.
- Main success scenario:
  1. Learner uploads a PDF.
  2. Learner asks a question in chat.
  3. The backend retrieves relevant chunks.
  4. The LLM answers using retrieved context.
  5. The answer is shown and stored in conversation history.
- Alternative scenarios:
  - retrieval score is too low, so the assistant says it lacks enough information
  - if no document is linked, the chat falls back to general LLM conversation
- Exceptions:
  - document index not found
  - LLM/retrieval error

## Use Case 2: Upload a PDF in the Personal Learning Space
- Main actor: Learner
- Goal: Turn a PDF into a usable study resource inside chat.
- Main success scenario:
  1. Learner selects a PDF.
  2. The PDF is uploaded and processed.
  3. Metadata and starter questions are generated.
  4. The document is indexed and linked to the conversation.
  5. Chat offers study choices.
- Alternative scenarios:
  - multiple PDFs are uploaded and later merged conceptually for study generation
- Exceptions:
  - non-PDF file
  - empty/unreadable PDF

## Use Case 3: Generate an Assignment from the Uploaded PDF
- Main actor: Learner
- Goal: Produce quiz/assignment questions from the uploaded document.
- Main success scenario:
  1. Learner selects the assignment action or sends a quiz intent.
  2. Chat backend detects `quiz` intent.
  3. Relevant chunks are gathered.
  4. `RAGAgent` generates a quiz payload.
  5. The frontend opens `CardWidget` to display it.
- Alternative scenarios:
  - learner starts a real quiz session through `startQuizForDocument()`
- Exceptions:
  - interactive session launch from chat is only partially wired and needs confirmation

## Use Case 4: Generate Flashcards from the Uploaded PDF
- Main actor: Learner
- Goal: Produce flashcards for review.
- Main success scenario:
  1. Learner selects the flashcards action.
  2. Chat backend detects `flashcards` intent.
  3. Relevant chunks are collected.
  4. `FlashcardService` generates a structured deck.
  5. The frontend opens the flashcard screen.
- Alternative scenarios:
  - if retrieval yields little content, fallback chunks/all chunks are used
- Exceptions:
  - generation failure leads to fallback deck or error

## Use Case 5: Generate a Summary from the Uploaded PDF
- Main actor: Learner
- Goal: Produce a concise cheatsheet summary.
- Main success scenario:
  1. Learner selects the summary action.
  2. Chat backend detects `summary` intent.
  3. Relevant chunks are collected.
  4. `CourseSummaryService` generates the summary payload.
  5. The frontend opens the summary bottom sheet.
- Alternative scenarios:
  - cached summary can be reused outside chat from the course feature
- Exceptions:
  - LLM failure triggers fallback summary generation

# 8. Recommended Backlog Items
| ID | Sprint | User Story | Priority |
|---|---|---|---|
| BL-CHAT-01 | Sprint 3 | Interact with an LLM inside a personal learning space | High |
| BL-CHAT-02 | Sprint 4 | Upload a PDF document as course material from the chat space | High |
| BL-CHAT-03 | Sprint 4 | Ask questions about uploaded course content | High |
| BL-CHAT-04 | Sprint 4 | Generate assignments from uploaded documents | High |
| BL-CHAT-05 | Sprint 4 | Generate flashcards from uploaded documents | High |
| BL-CHAT-06 | Sprint 4 | Generate summaries from uploaded documents | High |
| BL-CHAT-07 | Sprint 3 | Resume previous personal chat conversations | Medium |

# 9. Diagram Information
- Existing communication or dynamic diagram filename if found:
  - `Not found in the repository`
  - `assets/communication.drawio.png` was referenced in an older LaTeX fragment, but the actual file was not found in the workspace
- Existing class diagram related to chat if found:
  - `Not found`
- Existing activity diagram related to chat if found:
  - `Not found`
- Existing use case diagram related to chat if found:
  - `Not found`
- Existing source diagram file related to this feature:
  - `Not found`
- Suggested diagram titles:
  - `Communication Diagram – Chat-Based Learning from Uploaded PDF`
  - `Activity Diagram – Personal Learning Space PDF Upload and Study Generation`
  - `Class Diagram – Chat, RAG, and Study Generation Services`
  - `Use Case Diagram – Learner Interaction with Personal Learning Space`
- Recommended chapter placement:
  - communication/dynamic diagram: Sprint 4 dynamic view
  - activity diagram: Sprint 4 analysis
  - class diagram: Sprint 4 design
  - use case diagram: Sprint 4 analysis

# 10. Recommended Placement in Chapter 4
- Should it be included in Sprint 4 backlog?
  - `Yes`
  - especially the PDF upload, document-based Q&A, assignment generation, flashcards, and summaries
- Should it appear in Sprint 4 analysis?
  - `Yes`
  - because it is a major learner-facing workflow tied to course material processing
- Should it be selected as the Sprint 4 textual use case instead of “Upload a PDF and Start an Assignment Session”?
  - `Yes, recommended`
  - Recommended replacement: `Upload a PDF and Use the Personal Learning Space`
  - Reason: this broader use case captures upload, Q&A, assignment generation, flashcards, and summaries in one coherent flow
- Should the dynamic view use the chat communication diagram?
  - `Yes`
  - this is the most suitable dynamic representation based on the current implementation
- Section title updates recommended:
  - change Sprint 4 wording from only course management to include document-based learning interaction
  - example title:
    - `Sprint 4: Course Management and Chat-Based Learning Space`

# 11. Missing or Unclear Information
| Item | Status |
|---|---|
| Actual chat communication diagram asset file | Not found |
| Actual chat use case diagram asset file | Not found |
| Actual chat activity diagram asset file | Not found |
| Actual chat class diagram asset file | Not found |
| Dedicated backend endpoint only for “generate assignment from chat” | Not found; assignment generation is embedded in `/chat/message` |
| Dedicated backend endpoint only for “ask question about uploaded PDF” | Not found separately; handled by `/chat/message` |
| Persistent backend storage for chat-generated assignment payload | Not found |
| Whether image upload in chat is actively used by the backend | Needs confirmation |
| Whether `ChatProvider.generateQuizForDocument()` is still valid | Needs confirmation; payload appears inconsistent with backend session start schema |
| Whether chat quiz result should open only `CardWidget` or a full adaptive quiz flow by default | Needs confirmation |
| Existing official chapter diagram filenames for this feature | Not found |
