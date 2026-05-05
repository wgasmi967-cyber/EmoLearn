# API Codebase Documentation

This document describes the current `API/` backend for EmoLearn.
It focuses on the queue-based session flow, the main modules, and how requests move through the system.

## 1. What The Backend Does

The API is a FastAPI backend that combines:

- PDF upload and course extraction
- RAG-based question generation from course content
- Session knowledge tracking with Redis-backed state
- A per-session question queue for low-latency delivery
- LSTM-style affect tracking from learner actions
- Optional frontend-provided FER vectors
- A rule-based RL layer that decides the next adaptation
- Firebase/Firestore persistence for course metadata and global knowledge state

The most important idea in the current design is this:

- the backend prepares questions ahead of time
- `/session/next` only delivers queued questions
- `/affect/log/action` is where the next question gets prepared

## 2. Core Flow

The current frontend/backend lifecycle is:

1. `POST /documents/upload`
   - extract course metadata
   - generate the 2 starter questions
   - store the course schema in Firebase
   - register starter questions in the registry

2. `POST /session/start`
   - bind the learner to the selected course
   - initialize the session knowledge state
   - seed the per-session question queue with the starter questions

3. `GET /session/next`
   - pop the next question from the queue
   - return question, hint, encouragement, and current difficulty

4. `POST /affect/log/action`
   - update the session knowledge state
   - run the LSTM prediction path if enough history exists
   - accept optional FER vector data from the frontend
   - let the RL policy choose the next adaptation
   - append the next pre-generated question to the queue

5. `GET /session/next`
   - pop the question that was already prepared by `/affect/log/action`

This keeps the frontend fast because the question is already ready when it asks for it.

## 3. Session Queue Design

The session queue is the delivery layer for questions.

Storage strategy:

- Primary storage: Redis list keyed by `session_id`
- Fallback: in-memory list inside `RedisClient` when Redis is unavailable

Queue responsibilities:

- `POST /session/start` seeds the queue with the starter questions from Firebase
- `POST /affect/log/action` appends the next generated question
- `GET /session/next` pops the next queued question

Important identifiers:

- `user_id`: learner identity
- `session_id`: active session identity
- `course_id`: selected course binding
- `quiz_id`: prepared-question grouping identifier

## 4. Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    actor Frontend
    participant Upload as POST /documents/upload
    participant Start as POST /session/start
    participant Next as GET /session/next
    participant Affect as POST /affect/log/action
    participant KS as KnowledgeStateService
    participant Queue as QuestionRegistry / Redis
    participant RL as RL Policy + ActionExecutor
    participant Firebase as Firebase / Firestore

    Frontend->>Upload: Upload course PDF
    Upload->>Firebase: Store course schema + starter questions
    Upload-->>Frontend: document_id + course_id + starter_questions

    Frontend->>Start: user_id + session_id + course_id + quiz_id
    Start->>KS: Initialize session knowledge state
    Start->>Firebase: Load course schema
    Start->>Queue: Seed session queue with starter questions
    Start-->>Frontend: started + queued_question_count

    Frontend->>Next: Fetch first question
    Next->>Queue: Pop next queued question
    Next-->>Frontend: question + hint + encouragement + difficulty

    Frontend->>Affect: Submit answer + optional fer_vector
    Affect->>KS: Update session knowledge state
    Affect->>RL: Build RL state and decide adaptation
    RL->>Queue: Append the next pre-generated question
    Affect-->>Frontend: logged

    Frontend->>Next: Fetch next question
    Next->>Queue: Pop pre-generated question
    Next-->>Frontend: next question ready immediately
```

## 5. Module Guide

### `app/main.py`

Responsibilities:

- create the FastAPI app
- register routers
- configure CORS
- initialize startup and shutdown hooks
- provide the shared vector store manager

### `app/api/routes.py`

Responsibilities:

- expose the HTTP endpoints
- initialize the session when a course is selected
- seed the queue with starter questions
- return already prepared questions from the queue

Current endpoints:

- `GET /health`
- `POST /documents/upload`
- `POST /session/start`
- `GET /session/next`
- `GET /quiz/{quiz_id}`

Notes:

- `POST /session/start` uses `course_id` because the learner is binding to a course
- `GET /session/next` should stay lightweight and only read from the queue
- `POST /affect/log/action` is the compute path, not the delivery path

### `app/services/document_processor.py`

Responsibilities:

- save the uploaded PDF
- extract plain text
- chunk the content
- index chunks into the vector store
- extract course metadata with the LLM
- store the course schema in Firebase
- register starter questions in the question registry

### `app/services/course_service.py`

Responsibilities:

- call Hugging Face to infer course metadata
- parse the response into `CourseMetadata`
- store course schemas in Firebase
- retrieve stored course schemas later

The course schema is the source of truth for:

- course title
- description
- course details
- starter questions

### `app/services/quiz_generator.py`

Responsibilities:

- bridge the API and the RAG agent
- generate the 2 starting questions
- generate later questions on demand
- register generated questions in the registry
- keep a small in-memory quiz cache for fast lookup

Important note:

- the in-memory quiz cache is only a fast path
- the real queue used by `/session/next` lives in Redis with fallback support

### `app/services/question_registry.py`

Responsibilities:

- store question metadata in Redis
- keep an in-memory fallback copy
- store prepared questions by quiz and question order
- maintain the per-session FIFO queue

This is the main coordination layer for question delivery.

### `app/services/redis_client.py`

Responsibilities:

- provide async Redis access
- offer JSON helpers
- support list operations for the question queue
- fall back to in-memory storage when Redis is unavailable

### `app/services/knowledge_state_service.py`

Responsibilities:

- store session knowledge state in Redis
- load and update KS during the session
- keep session state isolated per learner

### `app/services/session_manager.py`

Responsibilities:

- initialize sessions
- update session difficulty
- finalize sessions
- merge session knowledge into the global knowledge state

RL decisions are now log-only and are not stored as separate Firestore decision records.

### `app/affect/affect_router.py`

Responsibilities:

- receive learner action logs
- update the session buffer
- build the RL state
- call the rule-based policy
- pass the adaptation to the action executor
- accept optional frontend FER vectors

The FER model route still exists, but the main action path can work directly with frontend-provided FER data.

### `app/RL/rl_state_builder.py`

Responsibilities:

- combine KS data, LSTM predictions, and optional FER input
- produce the RL state vector
- derive policy-friendly metrics from KS

### `app/RL/rule_based_policy.py`

Responsibilities:

- choose the next adaptation bundle
- decide difficulty, hint behavior, encouragement, and end-session flags

### `app/RL/action_executor.py`

Responsibilities:

- execute the policy output
- generate the next question through the quiz generator
- append the generated question to the session queue
- update session difficulty
- finalize the session when the last question is reached

## 6. Request Guide

The frontend-facing request reference is documented in:

- [API_REQUESTS.md](C:/Users/DELL/OneDrive/Desktop/PFE/EmoLearn/API/API_REQUESTS.md)

That file contains the exact request shapes for:

- `/documents/upload`
- `/session/start`
- `/affect/log/action`
- `GET /session/next`

## 7. What To Remember

- `document_id` comes from the upload pipeline.
- `course_id` is the session binding used when the learner starts a course.
- `/session/start` seeds the queue.
- `/affect/log/action` appends the next generated question.
- `/session/next` only pops what is already prepared.
- Redis is the primary queue backend.
- In-memory fallback exists so the backend still works during Redis outages.

## 8. Test Coverage

The integration tests focus on:

- upload behavior
- session start initialization
- session next delivery
- affect log processing
- quiz cache lookup

If you want to validate the end-to-end flow manually, the safest order is:

1. upload the course
2. start the session
3. call `GET /session/next`
4. submit an answer to `POST /affect/log/action`
5. call `GET /session/next` again
