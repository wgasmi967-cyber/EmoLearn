# 1. Existing LaTeX Structure
- The old chapter style visible from the available Sprint 3 LaTeX fragment is Scrum-oriented and organized by sprint.
- Recurring headings found:
  - `\section{Sprint X: ...}`
  - `\subsection{Sprint X Analysis}`
  - `\subsubsection{Detailed Use Case Diagram of Sprint X}`
  - `\subsection{Design}`
  - `\subsubsection{Static View}`
  - `\subsubsection{Dynamic View}`
  - `\subsection{Sprint X Implementation}`
- Figure conventions found:
  - `figure[H]`, `\centering`, `\IfFileExists{...}{\includegraphics...}{placeholder box}`
  - captions and labels are always explicit
  - placeholder style uses `\fbox{\parbox{...}{Figure placeholder: ...}}`
- Table conventions found:
  - standard tables with centered captions
  - green header rows via `\rowcolor{green!15}`
  - textual use cases use `longtable`
- Textual use case table style found:
  - fields such as `Title`, `Actor`, `Pre-conditions`, `Post-conditions`, `Nominal Scenario`, `Exceptions`
- Diagram asset filenames referenced in the old Sprint 3 fragment:
  - `assets/use_case_auth.png`
  - `assets/Diag_class.png`
  - `assets/communication.drawio.png`
  - `assets/diag_activity.png`
  - `assets/onboarding.png`
- Reuse:
  - reuse the Scrum sprint-by-sprint organization, figure placeholder pattern, longtable style, and green table headers
- Replace:
  - replace Sprint 3-specific titles, assets, and implementation subsections with Sprint 4 and Sprint 5 content only
- Needs confirmation:
  - the actual old Chapter 4 LaTeX source files were not found in the workspace; this structure is inferred from the available Sprint 3 fragment

# 2. Sprint 4 Extracted Features
| Feature | Frontend files/classes/screens | Backend files/routes/services | Data storage/models | Main user actions | Main system actions | Validation / exceptions | APIs / external services | Diagram asset |
|---|---|---|---|---|---|---|---|---|
| Register account | `frontend/emolearn/lib/auth/RegisterScreen.dart`, `frontend/emolearn/lib/services/auth_service.dart` | `API/app/api/auth_routes.py`, `API/app/services/auth_service.py` | Firestore `users` | fill registration form | create Firebase user and Firestore profile | password min 6, age 1..120, email required | `POST /auth/register`, Firebase Auth | Not found |
| Login via email/password | `frontend/emolearn/lib/auth/LoginPage.dart` | `API/app/api/auth_routes.py`, `API/app/services/auth_service.py` | Firebase Auth, Firestore `users` | enter credentials | verify credentials, return token/session data | invalid credentials handled, password reset path exists | `POST /auth/login`, Firebase Identity Toolkit | `assets/use_case_auth.png` could be replaced |
| Login via Google OAuth | `frontend/emolearn/lib/auth/LoginPage.dart` | `API/app/api/auth_routes.py`, `API/app/services/auth_service.py` | Firestore `users` | choose Google account | verify Google token, allow only registered Firestore user | existing account required or frontend signs out and shows error | `POST /auth/google`, Google Sign-In | `assets/use_case_auth.png` could be replaced |
| Log out | `frontend/emolearn/lib/Mobile/SettingsScreen.dart` | No dedicated backend route found | Firebase Auth, GoogleSignIn, FCM token removal | press sign out | remove FCM token, sign out Firebase and Google, navigate to `/login` | best-effort Google disconnect | Firebase Auth, GoogleSignIn | Not found |
| View all courses and descriptions | `frontend/emolearn/lib/Mobile/Course/PopularCoursesScreen.dart`, `NewCoursesScreen.dart`, `FirebaseCourseScreen.dart`, `frontend/emolearn/lib/services/home_service.dart` | `API/app/api/home_routes.py` | Firestore `courses`, user `Recent_Course` | browse course lists, open course | load home payload and course metadata | home route returns fallback-safe fields | `GET /home/{user_id}` | Not found |
| Search courses and manage favorites | `frontend/emolearn/lib/Mobile/Course/course_search.dart`, `FavoriteCoursesScreen.dart`, `PopularCoursesScreen.dart`, `NewCoursesScreen.dart`, `frontend/emolearn/lib/services/home_service.dart` | `API/app/api/home_routes.py` | Firestore subcollection `Favorite_Courses` | search, add/remove favorite | persist favorite keys and reload list | favorite add/remove errors surfaced | `GET/PUT/DELETE /home/{user_id}/favorites...` | Not found |
| Connect Google Classroom and import courses | `frontend/emolearn/lib/Mobile/Pages/ClassroomPage.dart`, `SignInPage.dart`, parts of `CourseDetailScreen.dart`, `UploadCourse.dart` | No dedicated backend classroom import controller found | Firestore user field `classroom` | connect Classroom, fetch enrolled courses | request scopes, fetch Google Classroom courses, store token/email/count | sign-in cancel and disconnect handled | Google Sign-In, Google Classroom REST API | Not found |
| Upload PDF | `frontend/emolearn/lib/Mobile/Pages/UploadCourse.dart`, `frontend/emolearn/lib/Mobile/Course/CourseDetailScreen.dart` | `API/app/api/routes.py`, `API/app/services/document_processor.py` | uploads dir, Firestore course metadata, vector store | pick PDF and upload | validate PDF, extract text, chunk, index, seed starter questions | rejects non-PDF and empty files | `POST /documents/upload` | `assets/communication.drawio.png` reusable |
| Start assignment session | `frontend/emolearn/lib/Mobile/Course/FirebaseCourseScreen.dart`, `CourseDetailScreen.dart`, `QuizScreen.dart` | `API/app/api/routes.py`, `API/app/services/session_manager.py`, `question_delivery_service.py`, `knowledge_state_service.py` | Redis queue, KS/session state, `my_learning` | start quiz/session | initialize session, queue starter questions, track learning progress | missing course/session causes 4xx/5xx | `POST /session/start`, `GET /session/next`, `POST /session/end` | `assets/communication.drawio.png` reusable |
| View course summary and flashcards | `frontend/emolearn/lib/Mobile/Course/course_summary_bottom_sheet.dart`, `flashcards_bottom_sheet.dart`, `FirebaseCourseScreen.dart` | `API/app/api/routes.py`, `course_summary_service.py`, `flashcard_service.py`, `learning_progress_service.py` | Firestore `summary_cache`, `flashcards_cache`, `my_learning` | open summary, open flashcards | generate or reuse cached content, record progress | path/body course mismatch checked | `POST /api/courses/{course_id}/summary`, `POST /api/courses/{course_id}/flashcards`, classroom compatibility routes | `assets/communication.drawio.png` reusable |
| Resume last course | `frontend/emolearn/lib/Mobile/MyLearningScreen.dart`, `FirebaseCourseScreen.dart`, `frontend/emolearn/lib/services/my_learning_service.dart`, `home_service.dart` | `API/app/api/home_routes.py`, `API/app/services/learning_progress_service.py`, `API/app/api/learning_progress_routes.py` | Firestore `my_learning`, user `Recent_Course` | reopen recent/ongoing course | persist recent course and module progress | fallback to Firestore exists in mobile service | `/learning/progress/*`, `GET /home/{user_id}` | Not found |

# 3. Sprint 4 Proposed Sprint Backlog
| ID | User Story | Priority | Estimated Complexity | Acceptance Criteria |
|---|---|---|---|---|
| S4-1 | As a learner, I want to register an account so I can access EmoLearn securely. | High | Medium | Account is created in Firebase Auth and a Firestore user document is stored. |
| S4-2 | As a learner, I want to log in using email/password or Google so I can access my courses. | High | Medium | Email login works; Google sign-in works only for registered users; invalid login shows error. |
| S4-3 | As a learner, I want to log out safely so my session ends cleanly. | High | Low | Firebase session ends, Google session is disconnected, and the app returns to login. |
| S4-4 | As a learner, I want to browse and search courses so I can choose what to study. | High | Medium | Course lists load, search filters courses, and course details are viewable. |
| S4-5 | As a learner, I want to manage favorites so I can quickly access preferred courses. | Medium | Low | Favorite add/remove is persisted and reflected in the UI. |
| S4-6 | As a learner, I want to connect Google Classroom so I can import my enrolled courses. | Medium | High | Classroom scopes are requested, active courses are fetched, and connection metadata is stored. |
| S4-7 | As a learner, I want to upload a PDF so the system can prepare learning content. | High | High | PDF upload succeeds only for valid PDFs; backend extracts and indexes content. |
| S4-8 | As a learner, I want to start an assignment session from a course so I can answer generated questions. | High | High | Session is initialized, starter questions are queued, and next-question retrieval works. |
| S4-9 | As a learner, I want summaries and flashcards so I can revise course material efficiently. | High | Medium | Summary/flashcards are generated or loaded from cache and displayed. |
| S4-10 | As a learner, I want to resume my last course so I can continue learning without restarting. | Medium | Medium | Recent course and `my_learning` progress can reopen a previously started course. |

# 4. Sprint 4 Use Case Candidates
## Candidate 1: Upload a PDF and Start an Assignment Session
- Main actor: Learner
- Why it is important: it connects document ingestion, course creation, question generation, and adaptive session startup
- Main success scenario: learner uploads a valid PDF, backend processes it, learner starts a session, first queued questions are returned
- Alternatives/exceptions: invalid file, empty file, metadata not found, session queue initialization failure

## Candidate 2: Connect Google Classroom and Import Courses
- Main actor: Learner
- Why it is important: it shows external platform integration and course acquisition workflow
- Main success scenario: learner grants scopes, app fetches Classroom courses, stores connection data, and displays imported courses
- Alternatives/exceptions: sign-in cancelled, scopes denied, token unavailable, disconnect flow

## Candidate 3: Register and Authenticate Learner
- Main actor: Learner
- Why it is important: it is the entry point for all later personalized features
- Main success scenario: learner registers or logs in, user profile is resolved, onboarding/home access is granted
- Alternatives/exceptions: invalid password, duplicate account, Google account not pre-registered

## Recommended
- `Upload a PDF and Start an Assignment Session`
- Reason: it is the richest Sprint 4 use case and naturally supports the dynamic view requirement and reuse of the existing chat communication diagram.

# 5. Sprint 4 Textual Use Case Description Data
- Title: Upload a PDF and Start an Assignment Session
- Actor: Learner
- Goal: Upload a course PDF and begin a generated assignment session.
- Pre-conditions:
  - Learner is authenticated.
  - Backend API is reachable.
  - Learner selects a PDF file.
- Post-conditions:
  - Document is processed and indexed.
  - Course metadata and starter questions are stored.
  - Session state is initialized and first questions are queued.
- Nominal scenario steps:
  1. Learner opens the upload/course screen.
  2. Learner selects a PDF document.
  3. Frontend sends the file and `user_id` to `POST /documents/upload`.
  4. Backend validates the file, extracts text, chunks content, indexes vectors, and stores course metadata.
  5. Frontend receives the generated `document_id/course_id`.
  6. Learner starts the assignment session.
  7. Frontend sends `user_id`, `session_id`, and `course_id` to `POST /session/start`.
  8. Backend initializes session state, learning progress, and starter question queue.
  9. Frontend requests the next question through `GET /session/next`.
  10. Backend returns the first prepared question.
- Alternative scenarios:
  - A cached course summary or flashcards may later be requested from the same uploaded course.
  - If the file came from Classroom, classroom compatibility routes may be used for summary/flashcards.
- Exceptions:
  - Uploaded file is not a PDF.
  - Uploaded file is empty.
  - Course metadata cannot be resolved.
  - Question queue initialization fails.
- Business rules:
  - Only `.pdf` uploads are accepted.
  - Empty uploads are rejected.
  - Session start requires `user_id`, `session_id`, and `course_id`.
  - Summary/flashcard routes reject mismatched path/body `course_id`.

# 6. Sprint 4 Analysis and Design Diagrams
- Suggested activity diagram title: `Sprint 4 Activity Diagram – PDF Upload and Assignment Session`
- Activity diagram placeholder filename: `assets/sprint4_activity_upload_session.png`
- Suggested class diagram title: `Sprint 4 Class Diagram – Authentication and Course Management`
- Class diagram placeholder filename: `assets/sprint4_class_auth_course.png`
- Dynamic view diagram title: `Sprint 4 Dynamic View – Course Upload and Learning Session Flow`
- Dynamic view diagram filename if already available: `assets/communication.drawio.png`
- Can the chat communication diagram be reused here: `Yes`
- Why:
  - it already matches the upload → processing → answer generation pattern
  - it is directly relevant to PDF upload, content processing, summary, flashcards, and learning flow
- Parts to move into analysis:
  - the Sprint 4 activity diagram should be placed in the analysis section, per supervisor requirement

# 7. Sprint 5 Extracted Features
| Feature | Frontend files/classes/screens | Backend files/routes/services | Data storage/models | User actions | System rules / actions | APIs / notifications | Diagram asset |
|---|---|---|---|---|---|---|---|
| Earn XP and level up | `frontend/emolearn/lib/providers/gamification_provider.dart`, `QuizScreen.dart`, `learning_pulse_home.dart`, `dashboard_api_service.dart`, `dashboard_models.dart` | `API/app/services/gamification_service.py`, `API/app/api/gamification_routes.py`, `API/app/affect/affect_router.py`, `API/app/api/routes.py` | Firestore `player_states` | answer questions, finish sessions, upload docs, log in | correct answer `+10`, no-hint bonus `+15`, session complete `+25`, login `+5`, upload `+15`, course complete `+100`, speed round `+20`, streak day 7 bonus `+50`; level curve starts at 500 XP then x1.5 | `/gamification/player/{user_id}`, `/xp`, `/session/end`, `/affect/log/action` | Not found |
| Unlock badges and achievements | `learning_pulse_home.dart`, `badges_screen.dart`, `QuizScreen.dart` | `gamification_service.py`, `gamification_schema.py`, `emotion_routes.py` | `player_states.unlocked_badges` | study, maintain streak, upload, complete content | badges checked from streak, study time, performance, content, and emotion session rules | badge notifications via notifications module | Not found |
| Maintain streaks | `learning_pulse_home.dart`, dashboard models | `gamification_service.py`, `gamification_routes.py` | `current_streak`, `longest_streak`, `last_login_date` | open app daily | streak increments on consecutive login day; resets if gap >1 day | `POST /gamification/login` | Not found |
| View global/monthly leaderboards | `leaderboard_screen.dart`, `leaderboard_screen_new.dart`, `dashboard_provider.dart`, `dashboard_api_service.dart` | `gamification_service.py`, `gamification_routes.py` | `player_states.xp_total`, `monthly_xp` | open leaderboard | global sorted by `xp_total`, monthly sorted by `monthly_xp`, ranks assigned by order | `GET /gamification/leaderboard/global`, `/monthly`, `/course/{course_id}` | Not found |
| Earn coins and use reward store | `learning_pulse_home.dart`, `SettingsScreen.dart`, dashboard models | `gamification_service.py`, `gamification_routes.py` | `coin_balance`, `coin_lifetime_earned`, `coin_events` subcollection | open store, earn coins, purchase items | coin awards are idempotent through `event_id`; store categories include encouragement packs, avatar presets, hint credit | `/gamification/store/items`, purchase/equip routes | Not found |
| Purchase avatars, hint credits, encouragement packs | `learning_pulse_home.dart`, avatar UI, `QuizScreen.dart` | `gamification_service.py`, `gamification_schema.py`, `API/app/api/routes.py` | `owned_avatar_preset_ids`, `owned_encouragement_pack_ids`, `active_encouragement_pack_id`, `extra_hint_credits` | buy/equip items, unlock hint | hint credit item grants extra credits; `session/hint/unlock` consumes one cached credit | `/gamification/player/{user_id}/store/purchase`, `/store/equip`, `/session/hint/unlock` | Not found |
| Personal dashboard and learning statistics | `learning_pulse_home.dart`, `stats_screen.dart`, `stats_details_screen.dart`, `Dashboard.dart`, `dashboard_provider.dart`, `dashboard_api_service.dart` | `gamification_routes.py`, `affect_router.py` | `PlayerStateModel`, `XpProgressModel`, `BadgeCollectionModel`, `StreakInfoModel`, `LeaderboardModel`, `AffectHealthModel` | view progress dashboard | frontend aggregates player, XP, badges, streak, leaderboards, affect health | multiple dashboard API calls plus `/affect/health` | Not found |
| Push and in-app notifications | `frontend/emolearn/lib/services/inapp_notification_handler.dart`, `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart`, `Notifications.dart`, `fcm_token_service.dart` | `API/app/api/notifications.py`, `gamification_service.py` | Firestore notifications data, user FCM tokens | open notifications, receive alerts | badge and level-up notifications are sent best-effort from gamification service | Firebase Cloud Messaging, Firestore, notification endpoints | Not found |

# 8. Sprint 5 Proposed Sprint Backlog
| ID | User Story | Priority | Estimated Complexity | Acceptance Criteria |
|---|---|---|---|---|
| S5-1 | As a learner, I want to earn XP from learning actions so that my progress is rewarded. | High | High | XP is updated after supported actions and returned to the app. |
| S5-2 | As a learner, I want my level to increase automatically as XP grows. | High | Medium | Level and remaining XP are recalculated from total XP. |
| S5-3 | As a learner, I want badges to unlock from meaningful achievements. | High | Medium | Badge checks run after tracked actions and newly unlocked badges are persisted. |
| S5-4 | As a learner, I want a login streak so I stay motivated to return daily. | Medium | Low | Daily login updates streak and longest streak correctly. |
| S5-5 | As a learner, I want to compare myself on leaderboards. | Medium | Medium | Global and monthly leaderboards load sorted ranking data. |
| S5-6 | As a learner, I want coins and a reward store so I can personalize my experience. | Medium | Medium | Store items are listed, purchases validate balance, and owned items persist. |
| S5-7 | As a learner, I want extra hint credits so I can unlock secondary hints when needed. | Medium | Medium | Hint credit purchases increase inventory and hint unlock consumes one credit. |
| S5-8 | As a learner, I want a dashboard showing my progress and learning statistics. | High | Medium | Dashboard displays XP, badges, streaks, leaderboards, and related stats. |
| S5-9 | As a learner, I want reward notifications so I notice badge and level events. | Medium | Medium | Badge/level notifications are created and sent best-effort. |

# 9. Sprint 5 Use Case Candidates
## Candidate 1: Complete a Learning Session and Receive Rewards
- Main actor: Learner
- Why it is important: it ties together answer submission, session closure, XP, badges, and notifications
- Main success scenario: learner answers questions, ends session, XP and badges are computed and returned
- Alternatives/exceptions: no active session, no new badge, level-up notification failure

## Candidate 2: Purchase an Item from the Reward Store
- Main actor: Learner
- Why it is important: it covers coins, inventory, personalization, and consumables
- Main success scenario: learner opens store, purchases eligible item, balance is reduced, inventory updates
- Alternatives/exceptions: insufficient coins, item already owned, non-equippable item

## Candidate 3: View Personal Progress Dashboard
- Main actor: Learner
- Why it is important: it represents the analytics interface part of Sprint 5
- Main success scenario: learner opens dashboard and sees XP, streaks, badges, leaderboards, and affect health
- Alternatives/exceptions: one or more API calls fail, partial dashboard still loads only if frontend handles it

## Recommended
- `Complete a Learning Session and Receive Rewards`
- Reason: it is the most central Sprint 5 use case and supports the detailed use case diagram naturally.

# 10. Sprint 5 Textual Use Case Description Data
- Title: Complete a Learning Session and Receive Rewards
- Actor: Learner
- Goal: Finish a learning session and receive XP, badges, and progression updates.
- Pre-conditions:
  - Learner is authenticated.
  - A course session has already been started.
  - The current session exists in backend session state.
- Post-conditions:
  - Session is finalized.
  - Player state is updated in Firestore.
  - XP/level/badge results are returned.
- Nominal scenario steps:
  1. Learner answers questions in the quiz screen.
  2. Frontend sends answer and FER/action data through `POST /affect/log/action`.
  3. Backend updates learner state and may award answer-based XP.
  4. Learner ends the session.
  5. Frontend calls `POST /session/end`.
  6. Backend finalizes the session through `SessionManager`.
  7. `GamificationService.on_session_completed(...)` computes session XP and badges.
  8. Updated player state is saved in `player_states`.
  9. Backend returns `xp_earned`, `xp_total`, `level`, `level_up`, and `new_badges`.
  10. Frontend displays rewards and refreshes dashboard/gamification state.
- Alternative scenarios:
  - No badges are unlocked.
  - The learner levels up and a level-up notification is sent.
  - A badge unlock triggers a push/in-app notification.
- Exceptions:
  - No active session is found.
  - Notification send fails but the gamification result still succeeds.
- Business rules:
  - Session completion base reward is `+25 XP`.
  - Correct answers and first-try answers contribute additional XP.
  - Level progression is recalculated from total XP.
  - Badge unlocks are checked after state updates.
  - Hint unlock requires available `extra_hint_credits`.

# 11. Sprint 5 Analysis and Design Diagrams
- Existing Sprint 5 use case diagram filename: `Not found in the workspace or old LaTeX references`
- Suggested activity diagram title: `Sprint 5 Activity Diagram – Reward Computation After Learning Session`
- Activity diagram placeholder filename: `assets/sprint5_activity_rewards.png`
- Suggested class diagram title: `Sprint 5 Class Diagram – Gamification and Analytics`
- Class diagram placeholder filename: `assets/sprint5_class_gamification.png`
- Suggested dynamic view diagram title: `Sprint 5 Dynamic View – Session Completion, Rewards, and Dashboard Refresh`
- Existing sequence/communication diagram filename if available: `Not found as a confirmed LaTeX asset`
- Relevant source diagram file found in workspace:
  - `corrected_gamification_class_diagram.puml` exists, but it is a PlantUML class diagram source, not a confirmed chapter asset filename
- Diagrams to replace/move/rename:
  - replace old Sprint 3 use case/class/activity labels with Sprint 5-specific ones
  - move Sprint 5 activity diagram into the analysis section
  - keep Sprint 5 class diagram under design

# 12. Suggested New Chapter 4 Structure
1. `\chapter{Implementation of Sprint 4 and Sprint 5}` or `\chapter{Scrum-Based Realisation of Sprint 4 and Sprint 5}`
2. Introduction
3. `\section{Sprint 4: Authentication and Course Management}`
4. `\subsection{Sprint 4 Analysis}`
5. Sprint 4 sprint backlog table
6. Sprint 4 use case diagram
7. Sprint 4 textual use case description table
8. Sprint 4 activity diagram placeholder
9. `\subsection{Sprint 4 Design}`
10. Sprint 4 class diagram placeholder
11. Sprint 4 dynamic view
12. Reuse/reference `assets/communication.drawio.png` for upload/course-learning flow where relevant
13. `\subsection{Sprint 4 Implementation}`
14. `\section{Sprint 5: Gamification and Analytics Interface}`
15. `\subsection{Sprint 5 Analysis}`
16. Sprint 5 sprint backlog table
17. Sprint 5 detailed use case diagram
18. Sprint 5 textual use case description table
19. Sprint 5 activity diagram placeholder
20. `\subsection{Sprint 5 Design}`
21. Sprint 5 class diagram placeholder
22. Sprint 5 dynamic view
23. `\subsection{Sprint 5 Implementation}`
24. Conclusion

# 13. Missing Information
| Missing / unclear item | Status |
|---|---|
| Actual old Chapter 4 LaTeX source file | Not found |
| Confirmed asset filenames for Sprint 4 diagrams | Needs confirmation |
| Confirmed asset filename for Sprint 5 detailed use case diagram | Not found |
| Confirmed screenshot filenames for Sprint 4 and Sprint 5 UI | Not found |
| Whether course search is purely client-side, Firestore-backed, or also backend-driven in every screen | Needs confirmation |
| Dedicated backend route for Classroom course import | Not found; current implementation is client-to-Google API + Firestore persistence |
| Dedicated backend logout endpoint | Not found |
| Final academic titles/captions/labels you want for new figures | Needs confirmation |
| Whether `corrected_gamification_class_diagram.puml` should be converted into the official Sprint 5 class diagram asset | Needs confirmation |
