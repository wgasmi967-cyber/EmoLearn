# 1. Sprint 4 Entity Models

| Model / Entity name | Source file path | Backend / Frontend / Firestore | Attributes / fields | Purpose | Should appear in diagram? Yes/No | Reason |
|---|---|---|---|---|---|---|
| `User` | `API/app/services/auth_service.py`, `API/app/api/profile_routes.py`, `frontend/emolearn/lib/models/onboarding_model.dart` | Firestore + Backend + Frontend | `fullName`, `email`, `provider`, `fcmTokens`, `name`, `surname`, `age`, `avatarType`, `avatarValue`, `learning_style`, `focus_keywords`, `daily_goal_minutes`, `notifications_enabled`, `onboarding_completed`, `completed_at`, `Recent_Course`, `classroom` | Main learner profile and preferences document under `users/{uid}` | Yes | Central entity for auth, onboarding, profile, classroom connection, recent course, and notification preferences. |
| `CourseMetadata` | `API/app/schemas/course_schema.py` | Backend + Firestore | `course_id`, `course_title`, `course_instructor`, `course_description`, `course_details`, `starter_questions`, `category`, `extracted_at` | Structured course record stored in `courses/{course_id}` | Yes | This is the formal course model used across upload, browsing, summary, flashcards, and sessions. |
| `Question` | `API/app/schemas/quiz_schema.py` | Backend | `question_id`, `type`, `question`, `options`, `correct_answer`, `explanation`, `hint`, `is_last_question` | Atomic assessment item | Yes | Reused in starter questions and quiz generation. |
| `Quiz` | `API/app/schemas/quiz_schema.py` | Backend | `quiz_id`, `course_id`, `difficulty`, `num_questions`, `questions` | Generated assignment / quiz container | Yes | Formal class for generated assessment content. |
| `DocumentUploadResponse` | `API/app/schemas/quiz_schema.py` | Backend JSON | `document_id`, `filename`, `num_chunks`, `course_id`, `course_name`, `instructor_name`, `details`, `category`, `starter_questions`, `assistant_message` | API response for uploaded PDF processing | No | Useful for API flow, but it is a response DTO rather than a persisted entity. |
| `UploadedDocument` | `API/app/chat/schemas.py`, `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart` | Backend + Firestore JSON | `document_id`, `filename`, `course_title`, `uploaded_at`; frontend Firestore course copy also stores `fileName`, `numChunks`, `progress` | Represents a document attached to a chat learning flow | Yes | There is no single standalone backend class for all uploaded documents, but the concept clearly exists in chat state and Firestore writes. |
| `DocumentChunk` | `API/app/rag/chunker.py`, `API/app/rag/vector_store.py` | Vector store payload / runtime | `document_id`, `filename`, `chunk_index`, `total_chunks`, `text` / `page_content` | Chunked text unit indexed for retrieval | Yes | Not a Pydantic class, but it is a real data entity in the RAG pipeline. |
| `FavoriteCourse` | `API/app/api/home_routes.py` (`FavoriteCourseRequest` + Firestore payload) | Firestore + Backend JSON | `course_id`, `source_doc_id`, `course_title`, `course_instructor`, `course_description`, `course_details`, `starter_questions`, `category`, `extracted_at`, `saved_at` | Stored in `users/{uid}/Favorite_Courses/{courseKey}` | Yes | Explicit persisted subcollection for saved courses. |
| `RecentCourse` | `API/app/api/home_routes.py`, `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart`, `frontend/emolearn/lib/Mobile/Course/FirebaseCourseScreen.dart` | Firestore JSON | `course_id`, `source_doc_id`, `course_title`, `course_instructor`, `course_description`, `course_details`, `starter_questions`, `category`, `extracted_at`, `saved_at` | Embedded recent course object under `users/{uid}.Recent_Course` | Yes | Clearly used for “resume last course” behavior. |
| `ClassroomConnection` | `frontend/emolearn/lib/Mobile/Pages/ClassroomPage.dart` | Firestore JSON | `accessToken`, `email`, `connectedAt`, `courseCount` | Stores Google Classroom connection data in `users/{uid}.classroom` | Yes | Needed to model classroom connection and imported-course ownership. |
| `ClassroomCourse` | `frontend/emolearn/lib/Mobile/Pages/ClassroomPage.dart` | Firestore JSON | `id`, `name`, `section`, `description`, `state`, `alternateLink`, `teacherGroupEmail`, `enrollmentCode` | Imported classroom course under `users/{uid}/courses/{courseId}` | Yes | Real persisted per-user course import structure. |
| `ClassroomMaterial` | `frontend/emolearn/lib/Mobile/Course/CourseDetailScreen.dart` | Firestore JSON | `title`, `fileUrl`, `mimeType`, `driveFileId`, `source`, `sourceTitle` | Imported classroom file under `users/{uid}/courses/{courseId}/materials` | Optional | Useful for a detailed classroom subdiagram, but can be omitted in the main Sprint 4 diagram for readability. |
| `ChatConversationState` | `API/app/chat/schemas.py` | Backend + Firestore + Redis/runtime | `conversation_id`, `user_id`, `started_at`, `title`, `last_update`, `ended`, `ended_at`, `last_message_preview`, `turn_count`, `active_topic`, `current_mode`, `conversation_summary`, `recent_messages`, `last_document_context`, `last_retrieved_chunks`, `uploaded_documents`, `total_tokens` | Main persisted/resumable chat conversation state | Yes | Core entity for personal AI learning space and resume-chat behavior. |
| `ChatMessage` | `API/app/chat/schemas.py` | Backend + Firestore | `role`, `content`, `timestamp` | Individual chat turn stored under conversation messages | Yes | Formal model and explicit subcollection payload. |
| `ChatStudyResult` | `API/app/chat/schemas.py` | Backend JSON | `type`, `scope`, `document_ids`, `title`, `payload` | Chat-generated study artifact wrapper | No | Response/result structure rather than a long-lived entity. |
| `CourseSummaryStored` | `API/app/schemas/course_summary_schema.py`, `API/app/services/course_summary_service.py` | Backend + Firestore JSON | `courseId`, `title`, `emoji`, `generated_at`, `cheatsheet`, `difficulty_color`, `estimated_read_time_seconds`, `sections_covered`, `created_by_user_id` | Cached generated summary stored as `courses/{course_id}.summary_cache` | Yes | Real generated learning artifact stored in course documents. |
| `SummaryCheatsheet` | `API/app/schemas/course_summary_schema.py` | Backend | `key_concepts`, `must_know_rules`, `quick_tips`, `key_formula_or_syntax`, `takeaway` | Nested summary content structure | Optional | Good for a detailed diagram, but it can be flattened inside `CourseSummaryStored` in a simplified class diagram. |
| `SummaryConcept` | `API/app/schemas/course_summary_schema.py` | Backend | `term`, `definition` | Nested concept pair inside summary cheatsheet | No | Better treated as nested value object, not a top-level diagram class unless a very detailed diagram is required. |
| `SummaryFormulaOrSyntax` | `API/app/schemas/course_summary_schema.py` | Backend | `label`, `value` | Nested formula/syntax entry inside summary cheatsheet | No | Same reason as `SummaryConcept`. |
| `FlashcardStored` | `API/app/schemas/flashcard_schema.py`, `API/app/services/flashcard_service.py` | Backend + Firestore JSON | `courseId`, `title`, `generated_at`, `total_cards`, `flashcards`, `estimated_study_time_seconds`, `topics_covered`, `created_by_user_id`, `language`, `difficulty` | Cached flashcard deck stored as `courses/{course_id}.flashcards_cache` | Yes | Real generated learning artifact stored in course documents. |
| `FlashcardItem` | `API/app/schemas/flashcard_schema.py` | Backend | `id`, `type`, `front`, `back`, `hint`, `difficulty`, `emoji` | Individual flashcard item | Yes | Formal nested entity inside flashcard decks. |
| `FlashcardProgressRecord` | `API/app/schemas/flashcard_schema.py`, `API/app/services/flashcard_service.py` | Backend + Firestore | `courseId`, `userId`, `knownCards`, `learningCards`, `sessionCompleted`, `totalCardsReviewed`, `totalCards`, `updated_at` | Resume/progress record stored in `users/{uid}/flashcard_sessions/{courseId}` | Yes | Explicit persisted learner-progress structure. |
| `LearningProgressRecord` | `API/app/services/learning_progress_service.py`, `frontend/emolearn/lib/services/my_learning_service.dart` | Firestore JSON | `id`, `userId`, `courseId`, `courseTitle`, `courseThumbnail`, `courseCategory`, `source_doc_id`, `first_accessed_at`, `last_accessed_at`, `enrollment_counted`, `completion_counted`, `completed_at`, `status`, `overall_progress_percent`, nested `progress.quiz`, `progress.flashcards`, `progress.summary` | Unified per-user learning record in `my_learning/{userId_courseId}` | Yes | This is the strongest persistence model for “My Learning”, course resume, and module progress. |
| `SessionKnowledgeState` | `API/app/schemas/Knowledge_state.py` | Backend runtime / Redis | `user_id`, `session_id`, `current_course_id`, `current_quiz_id`, `current_difficulty`, `questions_completed`, `mastery_estimate`, `recent_accuracy`, `hint_rate_norm`, rolling-window and skill-tracking fields | Active assignment session state | Yes | It is not Firestore-persistent, but it is the implemented session entity behind assignment flow and adaptation. |
| `QuestionMetadata` | `API/app/services/question_registry.py` | Backend runtime / Redis | `question_id`, `quiz_id`, `course_id`, `difficulty`, `skill`, `question_order`, `question_payload`, `is_last_question` | Registry entry that links generated questions to session context | Optional | Helpful in a detailed session subdiagram; can be omitted from the main persistence-focused view. |
| `HomeSnapshot` | `frontend/emolearn/lib/services/home_service.dart` | Frontend | `user`, `recentCourse`, `exploreCourses`, `favoriteCourseKeys` | Aggregated home-page response model | No | Aggregation DTO, not a core persisted entity. |
| `ProfileData` | `frontend/emolearn/lib/services/profile_service.dart` | Frontend | `userId`, `email`, `fullName`, `name`, `surname`, `age`, `avatarType`, `avatarValue` | Frontend profile view model | No | Mirrors the user document but is not the canonical storage model. |

# 2. Sprint 4 Relationships

| Source entity | Relationship name | Target entity | Cardinality | Evidence from code | Notes |
|---|---|---|---|---|---|
| `User` | has favorites | `FavoriteCourse` | `1 -> 0..*` | `API/app/api/home_routes.py` writes `users/{uid}/Favorite_Courses/{courseKey}` | Strongly confirmed. |
| `User` | has recent course | `RecentCourse` | `1 -> 0..1` | `API/app/api/home_routes.py`, `frontend/.../ChatProvider.dart`, `frontend/.../FirebaseCourseScreen.dart` write/read `Recent_Course` | Strongly confirmed. |
| `User` | has classroom connection | `ClassroomConnection` | `1 -> 0..1` | `frontend/emolearn/lib/Mobile/Pages/ClassroomPage.dart` writes `users/{uid}.classroom` | Strongly confirmed. |
| `User` | imports | `ClassroomCourse` | `1 -> 0..*` | `frontend/emolearn/lib/Mobile/Pages/ClassroomPage.dart` writes `users/{uid}/courses/{courseId}` | Strongly confirmed. |
| `ClassroomCourse` | contains | `ClassroomMaterial` | `1 -> 0..*` | `frontend/emolearn/lib/Mobile/Course/CourseDetailScreen.dart` reads `users/{uid}/courses/{courseId}/materials` | Material sync write path is only partially visible from the inspected code comments/read logic. |
| `CourseMetadata` | contains starter questions | `Question` | `1 -> 0..2` | `API/app/schemas/course_schema.py` field `starter_questions: List[Question]` | Strongly confirmed. |
| `Quiz` | contains | `Question` | `1 -> 1..*` | `API/app/schemas/quiz_schema.py` field `questions: List[Question]` | Strongly confirmed. |
| `UploadedDocument` | is transformed into | `CourseMetadata` | `1 -> 1` | `API/app/services/document_processor.py`, `API/app/services/course_service.py` | The course ID is the uploaded document ID. |
| `UploadedDocument` | contains | `DocumentChunk` | `1 -> 1..*` | `API/app/rag/chunker.py`, `API/app/rag/vector_store.py` | Implemented through vector-store payloads, not a formal ORM class. |
| `ChatConversationState` | contains | `ChatMessage` | `1 -> 0..*` | `API/app/chat/chat_history_service.py` stores message subcollection; schema includes `recent_messages` | Strongly confirmed. |
| `ChatConversationState` | references uploaded documents | `UploadedDocument` | `1 -> 0..*` | `API/app/chat/schemas.py` field `uploaded_documents`, `API/app/chat/chat_study_service.py` | Strongly confirmed. |
| `ChatConversationState` | references current document context | `UploadedDocument` | `1 -> 0..1` | `last_document_context.document_id` in `API/app/chat/schemas.py` and `chat_study_service.py` | The link is by document ID inside a dict, not a strict typed relation. |
| `CourseMetadata` | has cached summary | `CourseSummaryStored` | `1 -> 0..1` | `API/app/services/course_summary_service.py` stores `summary_cache` in course document | Strongly confirmed. |
| `CourseMetadata` | has cached flashcards | `FlashcardStored` | `1 -> 0..1` | `API/app/services/flashcard_service.py` stores `flashcards_cache` in course document | Strongly confirmed. |
| `FlashcardStored` | contains | `FlashcardItem` | `1 -> 1..*` | `API/app/schemas/flashcard_schema.py` field `flashcards` | Strongly confirmed. |
| `User` | has flashcard session progress | `FlashcardProgressRecord` | `1 -> 0..*` | `API/app/services/flashcard_service.py` writes `users/{uid}/flashcard_sessions/{courseId}` | Strongly confirmed. |
| `User` | has learning progress | `LearningProgressRecord` | `1 -> 0..*` | `API/app/services/learning_progress_service.py` writes `my_learning/{userId_courseId}` | Strongly confirmed. |
| `LearningProgressRecord` | references | `CourseMetadata` | `0..* -> 1` | `courseId`, `source_doc_id`, course metadata resolution in `learning_progress_service.py` | Strongly confirmed. |
| `SessionKnowledgeState` | references active course | `CourseMetadata` | `1 -> 0..1` | `current_course_id` in `API/app/schemas/Knowledge_state.py` | Runtime session relation. |
| `SessionKnowledgeState` | references active quiz | `Quiz` | `1 -> 0..1` | `current_quiz_id` in `API/app/schemas/Knowledge_state.py` | Runtime session relation. |
| `QuestionMetadata` | belongs to | `Quiz` | `0..* -> 1` | `quiz_id` in `API/app/services/question_registry.py` | Strongly confirmed. |
| `QuestionMetadata` | references | `CourseMetadata` | `0..* -> 1` | `course_id` in `API/app/services/question_registry.py` | Strongly confirmed. |
| `User` | owns uploaded course copy | `CourseMetadata` / uploaded course JSON | `1 -> 0..*` | `frontend/emolearn/lib/Mobile/Chat/ChatProvider.dart` writes `users/{uid}/courses/{documentId}` | Needs confirmation for whether this should be modeled as the same `CourseMetadata` entity or as a user-scoped course copy. |
| `User` | browses global course catalog | `CourseMetadata` | Needs confirmation | `API/app/api/home_routes.py` returns `exploreCourses` from `courses` collection | Read-only browsing relation, not ownership. |

# 3. Sprint 4 Recommended Class Diagram Content

## Final list of classes/entities to include

- `User`
- `FavoriteCourse`
- `RecentCourse`
- `ClassroomConnection`
- `ClassroomCourse`
- `CourseMetadata`
- `UploadedDocument`
- `DocumentChunk`
- `ChatConversationState`
- `ChatMessage`
- `Quiz`
- `Question`
- `CourseSummaryStored`
- `FlashcardStored`
- `FlashcardItem`
- `FlashcardProgressRecord`
- `LearningProgressRecord`
- `SessionKnowledgeState`

## Attributes to display inside each class

- `User`: `userId`, `fullName`, `email`, `provider`, `daily_goal_minutes`, `notifications_enabled`
- `FavoriteCourse`: `course_id`, `course_title`, `source_doc_id`, `saved_at`
- `RecentCourse`: `course_id`, `course_title`, `source_doc_id`, `saved_at`
- `ClassroomConnection`: `email`, `connectedAt`, `courseCount`
- `ClassroomCourse`: `id`, `name`, `section`, `state`
- `CourseMetadata`: `course_id`, `course_title`, `course_instructor`, `category`
- `UploadedDocument`: `document_id`, `filename`, `course_title`, `uploaded_at`
- `DocumentChunk`: `document_id`, `chunk_index`, `text`
- `ChatConversationState`: `conversation_id`, `title`, `turn_count`, `ended`
- `ChatMessage`: `role`, `content`, `timestamp`
- `Quiz`: `quiz_id`, `course_id`, `difficulty`, `num_questions`
- `Question`: `question_id`, `type`, `question`, `correct_answer`, `is_last_question`
- `CourseSummaryStored`: `courseId`, `title`, `generated_at`, `estimated_read_time_seconds`
- `FlashcardStored`: `courseId`, `title`, `total_cards`, `difficulty`
- `FlashcardItem`: `id`, `type`, `front`, `back`
- `FlashcardProgressRecord`: `courseId`, `userId`, `sessionCompleted`, `totalCardsReviewed`
- `LearningProgressRecord`: `userId`, `courseId`, `status`, `overall_progress_percent`
- `SessionKnowledgeState`: `user_id`, `session_id`, `current_course_id`, `current_quiz_id`, `current_difficulty`

## Relationships to display

- `User 1 -- 0..* FavoriteCourse`
- `User 1 -- 0..1 RecentCourse`
- `User 1 -- 0..1 ClassroomConnection`
- `User 1 -- 0..* ClassroomCourse`
- `CourseMetadata 1 -- 0..2 Question`
- `Quiz 1 -- 1..* Question`
- `UploadedDocument 1 -- 1..* DocumentChunk`
- `ChatConversationState 1 -- 0..* ChatMessage`
- `ChatConversationState 1 -- 0..* UploadedDocument`
- `CourseMetadata 1 -- 0..1 CourseSummaryStored`
- `CourseMetadata 1 -- 0..1 FlashcardStored`
- `FlashcardStored 1 -- 1..* FlashcardItem`
- `User 1 -- 0..* FlashcardProgressRecord`
- `User 1 -- 0..* LearningProgressRecord`
- `LearningProgressRecord * -- 1 CourseMetadata`
- `SessionKnowledgeState * -- 0..1 CourseMetadata`
- `SessionKnowledgeState * -- 0..1 Quiz`

## Suggested diagram title

`Sprint 4 - Authentication, Course Management, and AI Learning Space Entity Diagram`

## Suggested caption

`Entity-oriented class diagram for Sprint 4 showing user, course, chat, generated-content, and learning-progress data structures in EmoLearn.`

## Suggested PlantUML class diagram code

```plantuml
@startuml
title Sprint 4 - Authentication, Course Management, and AI Learning Space Entity Diagram
skinparam classAttributeIconSize 0
hide empty methods

class User <<Firestore>> {
  userId
  fullName
  email
  provider
  daily_goal_minutes
  notifications_enabled
}

class FavoriteCourse <<Firestore>> {
  course_id
  course_title
  source_doc_id
  saved_at
}

class RecentCourse <<Firestore>> {
  course_id
  course_title
  source_doc_id
  saved_at
}

class ClassroomConnection <<Firestore>> {
  email
  connectedAt
  courseCount
}

class ClassroomCourse <<Firestore>> {
  id
  name
  section
  state
}

class CourseMetadata <<Backend/Firestore>> {
  course_id
  course_title
  course_instructor
  category
}

class UploadedDocument <<JSON/Firestore>> {
  document_id
  filename
  course_title
  uploaded_at
}

class DocumentChunk <<VectorStore>> {
  document_id
  chunk_index
  text
}

class ChatConversationState <<Backend/Firestore>> {
  conversation_id
  title
  turn_count
  ended
}

class ChatMessage <<Backend/Firestore>> {
  role
  content
  timestamp
}

class Quiz <<Backend>> {
  quiz_id
  course_id
  difficulty
  num_questions
}

class Question <<Backend>> {
  question_id
  type
  question
  correct_answer
  is_last_question
}

class CourseSummaryStored <<Firestore>> {
  courseId
  title
  generated_at
  estimated_read_time_seconds
}

class FlashcardStored <<Firestore>> {
  courseId
  title
  total_cards
  difficulty
}

class FlashcardItem <<Backend>> {
  id
  type
  front
  back
}

class FlashcardProgressRecord <<Firestore>> {
  courseId
  userId
  sessionCompleted
  totalCardsReviewed
}

class LearningProgressRecord <<Firestore>> {
  userId
  courseId
  status
  overall_progress_percent
}

class SessionKnowledgeState <<Runtime>> {
  user_id
  session_id
  current_course_id
  current_quiz_id
  current_difficulty
}

User "1" -- "0..*" FavoriteCourse
User "1" -- "0..1" RecentCourse
User "1" -- "0..1" ClassroomConnection
User "1" -- "0..*" ClassroomCourse
CourseMetadata "1" -- "0..2" Question : starter_questions
Quiz "1" -- "1..*" Question
UploadedDocument "1" -- "1..*" DocumentChunk
ChatConversationState "1" -- "0..*" ChatMessage
ChatConversationState "1" -- "0..*" UploadedDocument
CourseMetadata "1" -- "0..1" CourseSummaryStored
CourseMetadata "1" -- "0..1" FlashcardStored
FlashcardStored "1" -- "1..*" FlashcardItem
User "1" -- "0..*" FlashcardProgressRecord
User "1" -- "0..*" LearningProgressRecord
LearningProgressRecord "*" -- "1" CourseMetadata
SessionKnowledgeState "*" -- "0..1" CourseMetadata
SessionKnowledgeState "*" -- "0..1" Quiz

note bottom of UploadedDocument
Implemented as a mix of upload response data,
chat document state, and Firestore course-copy writes.
end note

note bottom of DocumentChunk
Stored as vector-store payload, not as a dedicated
Pydantic or ORM entity class.
end note
@enduml
```

## Suggested Mermaid class diagram code

```mermaid
classDiagram
    class User {
      userId
      fullName
      email
      provider
      daily_goal_minutes
      notifications_enabled
    }

    class FavoriteCourse {
      course_id
      course_title
      source_doc_id
      saved_at
    }

    class RecentCourse {
      course_id
      course_title
      source_doc_id
      saved_at
    }

    class ClassroomConnection {
      email
      connectedAt
      courseCount
    }

    class ClassroomCourse {
      id
      name
      section
      state
    }

    class CourseMetadata {
      course_id
      course_title
      course_instructor
      category
    }

    class UploadedDocument {
      document_id
      filename
      course_title
      uploaded_at
    }

    class DocumentChunk {
      document_id
      chunk_index
      text
    }

    class ChatConversationState {
      conversation_id
      title
      turn_count
      ended
    }

    class ChatMessage {
      role
      content
      timestamp
    }

    class Quiz {
      quiz_id
      course_id
      difficulty
      num_questions
    }

    class Question {
      question_id
      type
      question
      correct_answer
      is_last_question
    }

    class CourseSummaryStored {
      courseId
      title
      generated_at
      estimated_read_time_seconds
    }

    class FlashcardStored {
      courseId
      title
      total_cards
      difficulty
    }

    class FlashcardItem {
      id
      type
      front
      back
    }

    class FlashcardProgressRecord {
      courseId
      userId
      sessionCompleted
      totalCardsReviewed
    }

    class LearningProgressRecord {
      userId
      courseId
      status
      overall_progress_percent
    }

    class SessionKnowledgeState {
      user_id
      session_id
      current_course_id
      current_quiz_id
      current_difficulty
    }

    User "1" --> "0..*" FavoriteCourse
    User "1" --> "0..1" RecentCourse
    User "1" --> "0..1" ClassroomConnection
    User "1" --> "0..*" ClassroomCourse
    CourseMetadata "1" --> "0..2" Question : starter_questions
    Quiz "1" --> "1..*" Question
    UploadedDocument "1" --> "1..*" DocumentChunk
    ChatConversationState "1" --> "0..*" ChatMessage
    ChatConversationState "1" --> "0..*" UploadedDocument
    CourseMetadata "1" --> "0..1" CourseSummaryStored
    CourseMetadata "1" --> "0..1" FlashcardStored
    FlashcardStored "1" --> "1..*" FlashcardItem
    User "1" --> "0..*" FlashcardProgressRecord
    User "1" --> "0..*" LearningProgressRecord
    LearningProgressRecord "*" --> "1" CourseMetadata
    SessionKnowledgeState "*" --> "0..1" CourseMetadata
    SessionKnowledgeState "*" --> "0..1" Quiz
```

The diagram will stay more readable if `ClassroomMaterial`, `SummaryCheatsheet`, `SummaryConcept`, `SummaryFormulaOrSyntax`, and `QuestionMetadata` are either hidden or moved to a secondary subdiagram.

# 4. Sprint 5 Entity Models

| Model / Entity name | Source file path | Backend / Frontend / Firestore | Attributes / fields | Purpose | Should appear in diagram? Yes/No | Reason |
|---|---|---|---|---|---|---|
| `User` | `API/app/services/auth_service.py`, `API/app/api/profile_routes.py` | Firestore + Backend | `fullName`, `email`, `provider`, `fcmTokens`, `avatarType`, `avatarValue` | Owner of player state and recipient of notifications | Yes | Still the root actor/entity for Sprint 5 persistence. |
| `PlayerState` | `API/app/schemas/gamification_schema.py` | Backend + Firestore | `user_id`, `xp_total`, `level`, `xp_current_level`, `xp_needed_next`, `coin_balance`, `coin_lifetime_earned`, `owned_encouragement_pack_ids`, `active_encouragement_pack_id`, `owned_avatar_preset_ids`, `extra_hint_credits`, `current_streak`, `longest_streak`, `last_login_date`, `total_study_minutes`, `total_questions_answered`, `total_correct_answers`, `unlocked_badges`, `uploaded_documents_count`, `completed_courses_count`, `joined_courses_count`, `consecutive_correct`, `perfect_sessions`, `failed_then_aced_count`, `speed_rounds_completed`, `monthly_xp`, `monthly_xp_reset_at`, `course_xp`, `total_flashcard_sessions`, `total_cards_reviewed`, `last_wrong_answer`, `latest_wrong_tip` | Canonical gamification profile in `player_states/{user_id}` | Yes | Core persistence model for Sprint 5. |
| `BadgeDefinition` | `API/app/schemas/gamification_schema.py` | Backend | `id`, `name`, `description`, `category`, `icon` | Badge metadata dictionary | Yes | Formal model for achievements. |
| `XPChange` | `API/app/schemas/gamification_schema.py` | Backend | `xp_earned`, `xp_total`, `level`, `level_up`, `new_badges` | Result of XP/badge update operations | No | Response model, not a long-lived persisted entity. |
| `CoinEvent` | `API/app/schemas/gamification_schema.py`, `API/app/services/gamification_service.py` | Backend + Firestore | `event_id`, `user_id`, `amount`, `reason`, `timestamp` | Idempotent coin transaction stored under `player_states/{user}/coin_events/{event_id}` | Yes | Real persisted subcollection entity. |
| `StoreItem` | `API/app/schemas/gamification_schema.py` | Backend | `id`, `name`, `description`, `price`, `category`, `preview_color`, `animation_type`, `equippable`, `consumable`, `grant_amount`, `avatar_preset_id` | Static reward-store catalog entry | Yes | Formal model for reward store content. |
| `LeaderboardEntry` | `API/app/schemas/gamification_schema.py` | Backend | `rank`, `user_id`, `xp_total`, `level`, `display_name` | Row in a leaderboard response | Yes | Formal model representing leaderboard membership. |
| `LeaderboardResponse` | `API/app/schemas/gamification_schema.py` | Backend | `entries`, `user_rank`, `total_players` | Aggregated leaderboard container | Yes | Useful top-level entity for Sprint 5 dashboard / leaderboard view. |
| `Notification` | `API/app/api/notifications.py`, `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart` | Firestore + Frontend | `id`, `title`, `body`, `type`, `isRead`, `createdAt` | Reward and reminder notification document under `users/{uid}/notifications` | Yes | Clearly persisted and surfaced to the learner. |
| `PlayerStateModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | Mirrors backend `PlayerState` including XP, streaks, study stats, course counters, coin/store ownership, and `courseXp` | Frontend dashboard model | Optional | Useful if the diagram includes the analytics interface layer; not needed in a backend-only persistence diagram. |
| `StoreItemModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `id`, `name`, `description`, `price`, `category`, `previewColor`, `animationType`, `equippable`, `consumable`, `grantAmount`, `avatarPresetId` | Frontend mirror of store entries | No | UI/API model mirror, not the canonical entity. |
| `XpProgressModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `xpTotal`, `level`, `xpCurrentLevel`, `xpNeededNext`, `progressPercentage` | Dashboard XP progress projection | Yes | Good interface-side entity if the diagram is meant to cover the analytics interface. |
| `BadgeDefinitionModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `id`, `name`, `description`, `category`, `icon` | Frontend badge metadata view model | No | Redundant if backend `BadgeDefinition` is already included. |
| `BadgeCollectionModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `unlocked`, `locked`, `unlockedCount`, `totalCount` | Dashboard aggregation of badge state | Yes | Useful interface aggregation entity for Sprint 5. |
| `StreakInfoModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `currentStreak`, `longestStreak`, `lastLoginDate` | Dashboard streak projection | Yes | Useful interface aggregation entity for Sprint 5. |
| `LeaderboardEntryModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `rank`, `userId`, `xpTotal`, `level`, `displayName` | Frontend row model for leaderboard | No | Redundant with backend `LeaderboardEntry` unless the diagram is purely frontend. |
| `LeaderboardModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `entries`, `totalPlayers`, `userRank` | Frontend leaderboard aggregation | Yes | Useful interface aggregation entity. |
| `AffectHealthModel` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `status`, `model` | Dashboard health widget data | No | System-health DTO, not really a Sprint 5 domain entity. |
| `DashboardSnapshot` | `frontend/emolearn/lib/models/dashboard_models.dart` | Frontend | `player`, `xpProgress`, `badges`, `streak`, `globalLeaderboard`, `monthlyLeaderboard`, `affectHealth` | Aggregated dashboard object | Yes | Strong candidate if the diagram explicitly represents the analytics interface. |
| `NotificationModel` | `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart` | Frontend | `id`, `title`, `body`, `type`, `isRead`, `createdAt` | Frontend notification model | No | Mirrors the Firestore notification entity. |
| `RewardInventory` | Not found as a standalone class | Represented inside `PlayerState` | `owned_encouragement_pack_ids`, `owned_avatar_preset_ids`, `extra_hint_credits`, `active_encouragement_pack_id` | Owned rewards / equip state | No | Implemented as `PlayerState` fields rather than a separate entity. |
| `AvatarPreset` | Not found as a standalone class | Represented by `StoreItem.avatar_preset_id` + `PlayerState.owned_avatar_preset_ids` | preset ID values such as `boy1`, `girl1`, `boy3`, etc. | Purchasable avatar ownership | No | No formal entity class or collection was found. |
| `HintCredit` | Not found as a standalone class | Represented by `PlayerState.extra_hint_credits` and store item `hint_credit_single` | count-based value only | Consumable hint resource | No | Stored as a numeric field inside `PlayerState`. |
| `EncouragementPack` | Not found as a standalone class | Represented by `StoreItem` rows and `PlayerState.owned_encouragement_pack_ids` | pack IDs such as `classic_coach`, `focus_pulse`, etc. | Equippable motivational message pack | No | Implemented through `StoreItem` plus ownership fields, not a dedicated entity class. |
| `LearningStatistics` | Not found as a standalone class | Represented mainly by `PlayerState` and `PlayerStateModel` fields | `total_study_minutes`, `total_questions_answered`, `total_correct_answers`, `uploaded_documents_count`, `completed_courses_count`, `joined_courses_count`, `total_flashcard_sessions`, `total_cards_reviewed` | Analytics counters | No | Implemented as fields inside player state rather than a separate entity. |

# 5. Sprint 5 Relationships

| Source entity | Relationship name | Target entity | Cardinality | Evidence from code | Notes |
|---|---|---|---|---|---|
| `User` | owns | `PlayerState` | `1 -> 1` | `player_states/{user_id}` in `API/app/services/gamification_service.py` | Strongly confirmed. |
| `PlayerState` | unlocks | `BadgeDefinition` | `1 -> 0..*` | `unlocked_badges` list in `API/app/schemas/gamification_schema.py` | Badge link is by badge ID values. |
| `PlayerState` | records | `CoinEvent` | `1 -> 0..*` | `player_states/{user}/coin_events/{event_id}` in `gamification_service.py` | Strongly confirmed. |
| `LeaderboardResponse` | contains | `LeaderboardEntry` | `1 -> 0..*` | `entries: list[LeaderboardEntry]` in `API/app/schemas/gamification_schema.py` | Strongly confirmed. |
| `LeaderboardEntry` | references | `User` | `0..* -> 1` | `user_id` and optional `display_name` in `LeaderboardEntry` | Strongly confirmed. |
| `User` | receives | `Notification` | `1 -> 0..*` | `users/{uid}/notifications/{notificationId}` in `API/app/api/notifications.py` | Strongly confirmed. |
| `PlayerState` | contains XP progress data | `XpProgressModel` / XP progress view | `1 -> 1` | Same fields exposed through `/gamification/player/{uid}/xp` and mapped in `dashboard_models.dart` | Interface-side projection, not a separate persisted model. |
| `PlayerState` | contains streak data | `StreakInfoModel` / streak view | `1 -> 1` | Same fields exposed through `/gamification/player/{uid}/streak` | Interface-side projection. |
| `PlayerState` | contains statistics | `LearningStatistics` | `1 -> 1` | Stats fields are embedded directly in `PlayerState` | Not a standalone implemented class. |
| `PlayerState` | owns reward inventory | `StoreItem` / reward IDs | Needs confirmation | Ownership implemented as ID lists in `owned_encouragement_pack_ids` and `owned_avatar_preset_ids` | There is no persisted join entity or store inventory collection. |
| `PlayerState` | uses active encouragement pack | `StoreItem` | `0..1 -> 1` | `active_encouragement_pack_id` in `PlayerState`; store item definitions in gamification service | Link is by store item ID. |
| `DashboardSnapshot` | aggregates | `PlayerStateModel` | `1 -> 1` | `frontend/emolearn/lib/models/dashboard_models.dart` | Strongly confirmed. |
| `DashboardSnapshot` | aggregates | `XpProgressModel` | `1 -> 1` | `dashboard_models.dart` | Strongly confirmed. |
| `DashboardSnapshot` | aggregates | `BadgeCollectionModel` | `1 -> 1` | `dashboard_models.dart` | Strongly confirmed. |
| `DashboardSnapshot` | aggregates | `StreakInfoModel` | `1 -> 1` | `dashboard_models.dart` | Strongly confirmed. |
| `DashboardSnapshot` | aggregates | `LeaderboardModel` | `1 -> 2` | `globalLeaderboard` and `monthlyLeaderboard` fields in `dashboard_models.dart` | Strongly confirmed. |
| `BadgeCollectionModel` | contains | `BadgeDefinition` / `BadgeDefinitionModel` | `1 -> 0..*` | `unlocked` and `locked` lists in `dashboard_models.dart` | If the diagram is backend-focused, use `BadgeDefinition`; if frontend-focused, use `BadgeDefinitionModel`. |
| `LeaderboardModel` | contains | `LeaderboardEntry` / `LeaderboardEntryModel` | `1 -> 0..*` | `entries` field in `dashboard_models.dart` | Same simplification choice as above. |

# 6. Sprint 5 Recommended Class Diagram Content

## Final list of classes/entities to include

- `User`
- `PlayerState`
- `BadgeDefinition`
- `CoinEvent`
- `StoreItem`
- `LeaderboardEntry`
- `LeaderboardResponse`
- `Notification`
- `DashboardSnapshot`
- `XpProgressModel`
- `BadgeCollectionModel`
- `StreakInfoModel`
- `LeaderboardModel`

## Attributes to display inside each class

- `User`: `userId`, `fullName`, `email`, `avatarType`, `avatarValue`
- `PlayerState`: `user_id`, `xp_total`, `level`, `coin_balance`, `current_streak`, `monthly_xp`, `extra_hint_credits`
- `BadgeDefinition`: `id`, `name`, `category`, `icon`
- `CoinEvent`: `event_id`, `amount`, `reason`, `timestamp`
- `StoreItem`: `id`, `name`, `category`, `price`, `equippable`, `avatar_preset_id`
- `LeaderboardEntry`: `rank`, `user_id`, `xp_total`, `level`
- `LeaderboardResponse`: `total_players`, `user_rank`
- `Notification`: `id`, `title`, `type`, `isRead`, `createdAt`
- `DashboardSnapshot`: `player`, `xpProgress`, `badges`, `streak`, `globalLeaderboard`, `monthlyLeaderboard`
- `XpProgressModel`: `xpTotal`, `level`, `xpCurrentLevel`, `xpNeededNext`, `progressPercentage`
- `BadgeCollectionModel`: `unlockedCount`, `totalCount`
- `StreakInfoModel`: `currentStreak`, `longestStreak`, `lastLoginDate`
- `LeaderboardModel`: `totalPlayers`, `userRank`

## Relationships to display

- `User 1 -- 1 PlayerState`
- `PlayerState 1 -- 0..* BadgeDefinition`
- `PlayerState 1 -- 0..* CoinEvent`
- `LeaderboardResponse 1 -- 0..* LeaderboardEntry`
- `LeaderboardEntry * -- 1 User`
- `User 1 -- 0..* Notification`
- `DashboardSnapshot 1 -- 1 PlayerStateModel`
- `DashboardSnapshot 1 -- 1 XpProgressModel`
- `DashboardSnapshot 1 -- 1 BadgeCollectionModel`
- `DashboardSnapshot 1 -- 1 StreakInfoModel`
- `DashboardSnapshot 1 -- 2 LeaderboardModel`

## Suggested diagram title

`Sprint 5 - Gamification and Analytics Interface Entity Diagram`

## Suggested caption

`Entity-oriented class diagram for Sprint 5 showing player state, rewards, leaderboard, notification, and dashboard aggregation structures in EmoLearn.`

## Suggested PlantUML class diagram code

```plantuml
@startuml
title Sprint 5 - Gamification and Analytics Interface Entity Diagram
skinparam classAttributeIconSize 0
hide empty methods

class User <<Firestore>> {
  userId
  fullName
  email
  avatarType
  avatarValue
}

class PlayerState <<Backend/Firestore>> {
  user_id
  xp_total
  level
  coin_balance
  current_streak
  monthly_xp
  extra_hint_credits
}

class BadgeDefinition <<Backend>> {
  id
  name
  category
  icon
}

class CoinEvent <<Firestore>> {
  event_id
  amount
  reason
  timestamp
}

class StoreItem <<Backend>> {
  id
  name
  category
  price
  equippable
  avatar_preset_id
}

class LeaderboardEntry <<Backend>> {
  rank
  user_id
  xp_total
  level
}

class LeaderboardResponse <<Backend>> {
  total_players
  user_rank
}

class Notification <<Firestore>> {
  id
  title
  type
  isRead
  createdAt
}

class DashboardSnapshot <<Frontend>> {
  player
  xpProgress
  badges
  streak
  globalLeaderboard
  monthlyLeaderboard
}

class XpProgressModel <<Frontend>> {
  xpTotal
  level
  xpCurrentLevel
  xpNeededNext
  progressPercentage
}

class BadgeCollectionModel <<Frontend>> {
  unlockedCount
  totalCount
}

class StreakInfoModel <<Frontend>> {
  currentStreak
  longestStreak
  lastLoginDate
}

class LeaderboardModel <<Frontend>> {
  totalPlayers
  userRank
}

User "1" -- "1" PlayerState
PlayerState "1" -- "0..*" BadgeDefinition : unlocked_badges
PlayerState "1" -- "0..*" CoinEvent
LeaderboardResponse "1" -- "0..*" LeaderboardEntry
LeaderboardEntry "*" -- "1" User
User "1" -- "0..*" Notification
DashboardSnapshot "1" -- "1" XpProgressModel
DashboardSnapshot "1" -- "1" BadgeCollectionModel
DashboardSnapshot "1" -- "1" StreakInfoModel
DashboardSnapshot "1" -- "2" LeaderboardModel

note bottom of PlayerState
Reward inventory, avatar ownership, hint credits,
and learning statistics are implemented mainly as
embedded fields inside PlayerState.
end note

note bottom of StoreItem
Encouragement packs, avatar presets, and hint credits
are represented by StoreItem definitions rather than
separate entity classes.
end note
@enduml
```

## Suggested Mermaid class diagram code

```mermaid
classDiagram
    class User {
      userId
      fullName
      email
      avatarType
      avatarValue
    }

    class PlayerState {
      user_id
      xp_total
      level
      coin_balance
      current_streak
      monthly_xp
      extra_hint_credits
    }

    class BadgeDefinition {
      id
      name
      category
      icon
    }

    class CoinEvent {
      event_id
      amount
      reason
      timestamp
    }

    class StoreItem {
      id
      name
      category
      price
      equippable
      avatar_preset_id
    }

    class LeaderboardEntry {
      rank
      user_id
      xp_total
      level
    }

    class LeaderboardResponse {
      total_players
      user_rank
    }

    class Notification {
      id
      title
      type
      isRead
      createdAt
    }

    class DashboardSnapshot {
      player
      xpProgress
      badges
      streak
      globalLeaderboard
      monthlyLeaderboard
    }

    class XpProgressModel {
      xpTotal
      level
      xpCurrentLevel
      xpNeededNext
      progressPercentage
    }

    class BadgeCollectionModel {
      unlockedCount
      totalCount
    }

    class StreakInfoModel {
      currentStreak
      longestStreak
      lastLoginDate
    }

    class LeaderboardModel {
      totalPlayers
      userRank
    }

    User "1" --> "1" PlayerState
    PlayerState "1" --> "0..*" BadgeDefinition : unlocked_badges
    PlayerState "1" --> "0..*" CoinEvent
    LeaderboardResponse "1" --> "0..*" LeaderboardEntry
    LeaderboardEntry "*" --> "1" User
    User "1" --> "0..*" Notification
    DashboardSnapshot "1" --> "1" XpProgressModel
    DashboardSnapshot "1" --> "1" BadgeCollectionModel
    DashboardSnapshot "1" --> "1" StreakInfoModel
    DashboardSnapshot "1" --> "2" LeaderboardModel
```

If you want a stricter persistence-only Sprint 5 diagram, keep only `User`, `PlayerState`, `BadgeDefinition`, `CoinEvent`, `StoreItem`, `LeaderboardEntry`, `LeaderboardResponse`, and `Notification`, and remove all frontend dashboard aggregation models.

# 7. Diagram Simplification Suggestions

## Sprint 4

- Which entities should be merged
  - Merge `UploadedDocument` with `CourseMetadata` if you want a cleaner academic diagram, because the uploaded document ID becomes the course ID in the backend.
  - Merge `CourseSummaryStored` and `SummaryCheatsheet` into a single `CourseSummary` box.
  - Merge `FlashcardStored` and `FlashcardItem` only if the diagram must be very compact.
- Which fields should be hidden
  - Hide long text fields such as `course_description`, `course_details`, `conversation_summary`, and full `question_payload`.
  - Hide timestamps except where they explain resume behavior, such as `saved_at`, `updated_at`, and `completed_at`.
- Which relationships should be omitted
  - Omit `ClassroomMaterial` and `DocumentChunk` from the main diagram if space is limited.
  - Omit `QuestionMetadata` unless you want a separate runtime/session subdiagram.
- Whether the diagram should focus on backend persistence models or frontend view models
  - Prefer backend persistence models plus Firestore document shapes.
  - Use frontend models only as supporting evidence, not as the main class set.

## Sprint 5

- Which entities should be merged
  - Merge `XpProgressModel`, `StreakInfoModel`, and `LearningStatistics` into `PlayerState` if you want a persistence-centric diagram.
  - Merge `BadgeCollectionModel` into `BadgeDefinition` + `PlayerState.unlocked_badges`.
  - Merge reward-inventory concepts into `PlayerState` rather than drawing separate `RewardInventory`, `AvatarPreset`, `HintCredit`, or `EncouragementPack` classes.
- Which fields should be hidden
  - Hide low-level counters such as `failed_then_aced_count`, `speed_rounds_completed`, and `last_wrong_answer` unless analytics detail is important.
  - Hide color/animation UI fields in `StoreItem` if the diagram should look data-centric rather than UI-centric.
- Which relationships should be omitted
  - Omit interface-only models such as `AffectHealthModel`, `NotificationModel`, and `StoreItemModel`.
  - Omit `StoreItem` ownership relationships if you want to avoid conceptual links that are implemented only as ID lists.
- Whether the diagram should focus on backend persistence models or frontend view models
  - For an academic entity diagram, prefer backend persistence models first.
  - Add `DashboardSnapshot` and related frontend aggregation models only if the sprint deliverable explicitly emphasizes the analytics interface layer.

# 8. Missing or Unclear Information

- Missing model files
  - `RewardInventory`: Not found as a standalone class.
  - `AvatarPreset`: Not found as a standalone class.
  - `HintCredit`: Not found as a standalone class.
  - `EncouragementPack`: Not found as a standalone class.
  - `LearningStatistics`: Not found as a standalone class.
  - `UploadedDocument`: Not found as a single canonical model class; represented across multiple schemas and Firestore writes.
  - `DocumentChunk`: Not found as a formal Pydantic entity; represented through LangChain `Document` payloads.

- Missing Firestore field definitions
  - `ClassroomMaterial` write logic is not cleanly centralized in the inspected backend; its fields are inferred mainly from frontend comments and read code.
  - User classroom-course and user-uploaded-course copies rely on Firestore writes in Flutter rather than backend schemas.

- Unclear relationships
  - `User owns CourseMetadata`: Needs confirmation.
    - Global course documents exist in `courses/{course_id}`, but some user-scoped copies also exist under `users/{uid}/courses/{courseId}`.
  - `AssignmentSession contains Question`: Partly confirmed through `SessionKnowledgeState`, `Quiz`, and `QuestionMetadata`, but the exact persisted “session contains questions” structure is split across Redis/runtime services rather than a single document model.
  - `PlayerState owns StoreItem`: Needs confirmation as a diagram relationship.
    - Ownership is represented by ID arrays, not by a store-inventory association entity.

- Inconsistent model names
  - `PlayerStateModel` exists in both `frontend/emolearn/lib/models/player_state_model.dart` and `frontend/emolearn/lib/models/dashboard_models.dart`, but they are not the same structure.
  - `LeaderboardScreen` exists in two frontend files, but that does not affect the entity layer.
  - `Recent_Course` and `Favorite_Courses` use Firestore-style names, while backend response models expose `recentCourse` and `favoriteCourseKeys`.

- Entities found only in frontend
  - `DashboardSnapshot`
  - `XpProgressModel`
  - `BadgeCollectionModel`
  - `StreakInfoModel`
  - `LeaderboardModel`
  - `NotificationModel`
  - `HomeSnapshot`
  - `ProfileData`

- Entities found only in backend
  - `CourseMetadata`
  - `Quiz`
  - `Question`
  - `CourseSummaryStored`
  - `SummaryCheatsheet`
  - `FlashcardStored`
  - `FlashcardItem`
  - `FlashcardProgressRecord`
  - `PlayerState`
  - `BadgeDefinition`
  - `CoinEvent`
  - `LeaderboardEntry`
  - `LeaderboardResponse`
  - `SessionKnowledgeState`
  - `QuestionMetadata`

- Entities inferred from Firestore writes
  - `FavoriteCourse`
  - `RecentCourse`
  - `ClassroomConnection`
  - `ClassroomCourse`
  - `ClassroomMaterial`
  - `LearningProgressRecord`
  - `Notification`

- Anything that needs manual confirmation
  - Whether Sprint 4’s class diagram should treat `UploadedDocument` and `CourseMetadata` as separate classes or one merged entity.
  - Whether Sprint 4 should include transient runtime entities like `SessionKnowledgeState` and `QuestionMetadata`, or stay purely Firestore/persistence-focused.
  - Whether Sprint 5’s diagram should be backend-persistence-only or should also include frontend aggregation entities such as `DashboardSnapshot`.
