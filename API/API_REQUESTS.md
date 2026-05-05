# API Request Reference

This file documents the current backend request flow for EmoLearn.

Frontend lifecycle:
1. `POST /documents/upload` prepares the course and starter questions.
2. `POST /session/start` binds the learner to a selected course, initializes the session KS, and seeds the session queue with the starter questions.
3. `GET /session/next` pops the next queued question.
4. On each submit, the frontend sends `POST /affect/log/action`.
5. Immediately after that, the frontend calls `GET /session/next` again to pop the already prepared next question.

## 1. `POST /documents/upload`

Purpose:
- Upload a course PDF.
- Extract course metadata and the first 2 starter questions.
- Store the course schema in Firebase.
- Register the starter questions for session start.

Request:
- `multipart/form-data`
- field `file`: PDF file
- optional field `user_message`: text

Example:
```http
POST /documents/upload
Content-Type: multipart/form-data
```

Response:
- `document_id`
- `filename`
- `num_chunks`
- `course_id`
- `course_name`
- `instructor_name`
- `details`
- `starter_questions`
- `assistant_message`

## 2. `POST /session/start`

Purpose:
- Start a learner session when a course is selected.
- Bind the learner to the selected course.
- Initialize the session knowledge state.
- Seed the session queue with the starter questions stored in Firebase.
- Set the active `session_id`, `course_id`, and `quiz_id`.

Request JSON:
```json
{
  "user_id": "user_123",
  "session_id": "session_456",
  "course_id": "doc_789",
  "quiz_id": "quiz_789"
}
```

Notes:
- `quiz_id` is optional, but recommended.
- This endpoint does not generate a new question.
- The frontend should call `/session/next` after this to pop the first queued question.
- `course_id` is the selected course binding used to load the course schema from Firebase.
- The response includes `queued_question_count` so you can confirm the queue was seeded.

Response:
```json
{
  "status": "started",
  "user_id": "user_123",
  "session_id": "session_456",
  "course_id": "doc_789",
  "quiz_id": "quiz_789",
  "current_difficulty": "medium",
  "starter_question_count": 2,
  "queued_question_count": 2
}
```

## 3. `POST /affect/log/action`

Purpose:
- Receive the learner submission for the current question.
- Update the knowledge state.
- Run the LSTM prediction if needed.
- Feed the RL engine.
- Pre-generate the next question and store it in the registry.

Request JSON:
```json
{
  "user_id": "user_123",
  "question_id": "q_123",
  "correct": 1,
  "hint_count": 0,
  "attempt_count": 1,
  "start_time": "2026-04-24T10:00:00",
  "end_time": "2026-04-24T10:00:05",
  "ms_first_response": 5000,
  "fer_vector": {
    "nb_frames": 5,
    "frustrated": 0.2,
    "happy": 0.5,
    "neutral": 0.3
  }
}
```

Notes:
- `fer_vector` is optional.
- The frontend can send it directly.
- If it is present, the route forwards it to the RL state builder.
- The separate FER module remains available for the `/log/frames` path.
- RL decisions are not stored in Firestore; they are only visible in runtime logs.

Response:
```json
{
  "status": "logged",
  "buffer_length": 2
}
```

## 4. `/action`

This is not a public HTTP endpoint.

It is the internal RL action bundle produced by the rule-based policy and consumed by the action executor.

Typical fields:
```json
{
  "difficulty": "same",
  "question_type": "multiple_choice",
  "trigger_hint": true,
  "give_encouragement": false,
  "end_session": false,
  "with_explanation": true,
  "camera_used": true,
  "_emergency_triggered": false,
  "_emergency_reason": ""
}
```

Meaning:
- `difficulty`: the next difficulty choice
- `question_type`: the next question format
- `trigger_hint`: whether the next question should include a hint
- `give_encouragement`: whether the frontend should show encouragement
- `end_session`: whether this is the final question
- `with_explanation`: whether the next question should include a richer explanation
- These decisions are logged only and are not persisted to Firestore.

## 4. `GET /session/next`

Purpose:
- Pop the next already-prepared question from the session queue.
- No generation happens here.
- The queue is seeded by `/session/start` and extended by `/affect/log/action`.
- It is called after the learner submits the current question.
- It can also be used right after `/session/start` to fetch the first queued question.
- It should not generate anything.

Query params:
- `user_id` required
- `session_id` required
- `document_id` optional
- `quiz_id` optional

Example:
```http
GET /session/next?user_id=user_123&session_id=session_456&document_id=doc_789&quiz_id=quiz_789
```

Response:
```json
{
  "user_id": "user_123",
  "session_id": "session_456",
  "course_id": "doc_789",
  "quiz_id": "quiz_789",
  "question_order": 2,
  "question": { "...": "..." },
  "hint": "Not correct: B, C",
  "encouragement": null,
  "current_difficulty": "medium",
  "course_title": "Introduction to Machine Learning",
  "course_description": "Learn ML fundamentals.",
  "course_details": ["..."],
  "starter_question_count": 2
}
```

Notes:
- The session queue lives in Redis, with an in-memory fallback when Redis is unavailable.
- Starter questions are pushed into the queue at session start.
- Later questions are appended to the same queue by `/affect/log/action`.
- `hint` and `encouragement` are returned when available.
- The frontend flow is:
  - learner selects a course
  - frontend sends `/session/start`
  - frontend calls `/session/next` to pop the first question
  - learner answers current question
  - frontend sends `/affect/log/action`
  - frontend immediately calls `/session/next`
  - `/session/next` pops the next pre-generated question
