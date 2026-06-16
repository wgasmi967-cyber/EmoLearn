# Sprint 5 Gamification and Analytics Extraction

## 1. Feature Overview

Sprint 5 implements a gamification and learner engagement layer across the Flutter mobile frontend and the FastAPI backend. The implemented scope includes XP accumulation, non-linear level progression, badge unlocking, login streak tracking, global and monthly leaderboards, a reward store for encouragement packs, avatar presets, and hint credits, Firestore-backed in-app notifications with Firebase Cloud Messaging (FCM) delivery, and dashboard-style learner statistics screens.

On the frontend, the main modules are `frontend/emolearn/lib/providers/gamification_provider.dart`, `frontend/emolearn/lib/providers/dashboard_provider.dart`, `frontend/emolearn/lib/services/dashboard_api_service.dart`, `frontend/emolearn/lib/services/inapp_notification_handler.dart`, `frontend/emolearn/lib/Mobile/Settings/Screens/learning_pulse_home.dart`, `frontend/emolearn/lib/Mobile/Settings/Screens/badges_screen.dart`, `frontend/emolearn/lib/Mobile/Settings/Screens/leaderboard_screen_new.dart`, and `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart`. On the backend, the central implementation is in `API/app/services/gamification_service.py`, exposed through `API/app/api/gamification_routes.py`, and connected to `API/app/api/notifications.py`, `API/app/affect/affect_router.py`, `API/app/api/routes.py`, `API/app/api/learning_progress_routes.py`, and `API/app/api/profile_routes.py`.

The persistence layer is primarily Firebase Firestore. The main Sprint 5 collection is `player_states`, while user notifications are stored under `users/{userId}/notifications`. External services used in this sprint are Firebase Cloud Messaging for push delivery and Firebase Authentication / Firestore client SDKs on the mobile side.

## 2. Frontend Implementation

| Frontend file | Main class/component | Functionality |
|---|---|---|
| `frontend/emolearn/lib/providers/gamification_provider.dart` | `GamificationProvider` | Maintains live player state from Firestore, starts/stops quiz sessions, awards local coins for quiz actions, tracks local streak activity, and refreshes data from backend APIs. |
| `frontend/emolearn/lib/providers/dashboard_provider.dart` | `DashboardProvider` | Loads and refreshes dashboard data using `DashboardApiService`; aggregates player state, XP progress, badges, streak, leaderboard, and affect health. |
| `frontend/emolearn/lib/services/dashboard_api_service.dart` | `DashboardApiService` | HTTP client for Sprint 5 backend endpoints: player state, XP progress, badges, streak, leaderboards, store items, inventory, coin award, purchase, equip, hint unlock, wrong-tip retrieval, and affect health. |
| `frontend/emolearn/lib/models/dashboard_models.dart` | `PlayerStateModel`, `XpProgressModel`, `BadgeDefinitionModel`, `BadgeCollectionModel`, `LeaderboardModel`, `AffectHealthModel`, `DashboardSnapshot`, `StoreItemModel` | Data models used by dashboard and leaderboard screens. |
| `frontend/emolearn/lib/models/player_state_model.dart` | `PlayerStateModel` | Lightweight Firestore-driven live player model used by `GamificationProvider`. |
| `frontend/emolearn/lib/Mobile/Settings/Screens/learning_pulse_home.dart` | `LPHomeScreen`, `EncouragementStoreScreen` | Main gamification dashboard UI and reward store UI; displays XP, level, coins, streak, badges preview, leaderboard preview, and allows store purchases/equip operations. |
| `frontend/emolearn/lib/Mobile/Settings/Screens/badges_screen.dart` | `BadgesScreen` | Displays earned and locked badges with filtering tabs. |
| `frontend/emolearn/lib/Mobile/Settings/Screens/leaderboard_screen_new.dart` | `LeaderboardScreen` | Displays global and monthly leaderboards. |
| `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart` | `NotificationsScreen` | Streams notification documents from Firestore, marks a notification as read through the backend, and deletes a notification through the backend. |
| `frontend/emolearn/lib/services/inapp_notification_handler.dart` | `InAppNotificationHandler` | Handles FCM foreground/opened-app messages, listens for Firestore notification changes, and triggers daily goal reminder requests. |
| `frontend/emolearn/lib/services/notification_popup_service.dart` | `NotificationPopupService` | Displays queued in-app popup notifications. |
| `frontend/emolearn/lib/Mobile/Course/QuizScreen.dart` | `QuizScreen` | Uses hint-credit unlocking, surfaces badge unlock feedback, and integrates quiz answer results with gamification responses. |
| `frontend/emolearn/lib/Mobile/SettingsScreen.dart` | `SettingsScreen` | Exposes entry navigation to the rewards store and reads avatar presentation fields from the user profile. |

## 3. Backend Implementation

| Backend file | Main class/module | Functionality |
|---|---|---|
| `API/app/services/gamification_service.py` | `GamificationService` | Core Sprint 5 service for XP calculation, level progression, badge evaluation, streak updates, store purchases, hint credit consumption, leaderboard generation, monthly reset checks, and notification triggers for badges and level-ups. |
| `API/app/api/gamification_routes.py` | FastAPI router | Exposes player state, XP, badges, streak, leaderboards, store item listing, inventory, coin award, purchase, equip, wrong-tip lookup, and login recording endpoints. |
| `API/app/schemas/gamification_schema.py` | `PlayerState`, `BadgeDefinition`, `StoreItem`, `CoinEvent`, `XPChange`, `LeaderboardEntry`, `LeaderboardResponse` | Sprint 5 backend data models and state fields. |
| `API/app/api/notifications.py` | FastAPI router + `_create_and_send` | Creates notification documents in Firestore, sends FCM notifications, marks notifications as read, deletes notifications, and lists notifications. |
| `API/app/schemas/notification_schema.py` | `NotificationType`, request models | Defines notification request bodies and notification types such as `badge_unlocked` and `reward`. |
| `API/app/affect/affect_router.py` | FastAPI router | Logs learner actions, calls `GamificationService.on_answer_submitted`, and returns XP and badge results after answers. |
| `API/app/api/routes.py` | FastAPI router | Calls gamification during document upload and session end; exposes hint-credit unlock endpoint. |
| `API/app/services/session_manager.py` | `SessionManager` | Finalizes sessions and forwards completion data to `GamificationService.on_session_completed`. |
| `API/app/api/learning_progress_routes.py` | FastAPI router | Updates learning progress and indirectly affects gamification via course join/course completion events. |
| `API/app/services/learning_progress_service.py` | `LearningProgressService` | Writes course progress and triggers `on_course_joined` and `on_course_completed` behavior. |
| `API/app/api/profile_routes.py` | FastAPI router | Handles avatar selection persistence; validates preset avatar ownership against `owned_avatar_preset_ids`. |

## 4. API Endpoints

| Endpoint | Method | Backend file | Purpose |
|---|---|---|---|
| `/gamification/store/items` | `GET` | `API/app/api/gamification_routes.py` | Return available store items. |
| `/gamification/player/{user_id}/inventory` | `GET` | `API/app/api/gamification_routes.py` | Return owned encouragement pack IDs. |
| `/gamification/player/{user_id}/coins/award` | `POST` | `API/app/api/gamification_routes.py` | Award coins with an idempotent event ID. |
| `/gamification/player/{user_id}/store/purchase` | `POST` | `API/app/api/gamification_routes.py` | Purchase store items. |
| `/gamification/player/{user_id}/store/equip` | `POST` | `API/app/api/gamification_routes.py` | Equip an owned encouragement pack. |
| `/gamification/player/{user_id}/wrong-tip` | `GET` | `API/app/api/gamification_routes.py` | Return the latest wrong-answer tip if present. |
| `/gamification/player/{user_id}` | `GET` | `API/app/api/gamification_routes.py` | Return full player state. |
| `/gamification/player/{user_id}/xp` | `GET` | `API/app/api/gamification_routes.py` | Return XP and level progress data. |
| `/gamification/player/{user_id}/badges` | `GET` | `API/app/api/gamification_routes.py` | Return badge collection state. |
| `/gamification/player/{user_id}/streak` | `GET` | `API/app/api/gamification_routes.py` | Return streak information. |
| `/gamification/leaderboard/global` | `GET` | `API/app/api/gamification_routes.py` | Return global leaderboard. |
| `/gamification/leaderboard/monthly` | `GET` | `API/app/api/gamification_routes.py` | Return monthly leaderboard. |
| `/gamification/leaderboard/course/{course_id}` | `GET` | `API/app/api/gamification_routes.py` | Return course leaderboard. Frontend use was not clearly confirmed in the inspected screens. |
| `/gamification/login` | `POST` | `API/app/api/gamification_routes.py` | Record learner login and update streak/XP. |
| `/gamification/badges` | `GET` | `API/app/api/gamification_routes.py` | Return all badge definitions. |
| `/notifications/send` | `POST` | `API/app/api/notifications.py` | Create and send a single notification. |
| `/notifications/send-bulk` | `POST` | `API/app/api/notifications.py` | Send notifications to multiple users. |
| `/notifications/send-topic` | `POST` | `API/app/api/notifications.py` | Send a topic notification. |
| `/notifications/{userId}/{notificationId}` | `DELETE` | `API/app/api/notifications.py` | Delete one notification from Firestore. |
| `/notifications/{userId}/{notificationId}/read` | `PATCH` | `API/app/api/notifications.py` | Mark one notification as read. |
| `/notifications/{userId}/mark-all-read` | `PATCH` | `API/app/api/notifications.py` | Mark all notifications as read. |
| `/notifications/{userId}` | `GET` | `API/app/api/notifications.py` | List user notifications. |
| `/affect/log/action` | `POST` | `API/app/affect/affect_router.py` | Log an answer/action and return next-question gamification outputs such as XP and new badges. |
| `/session/hint/unlock` | `POST` | `API/app/api/routes.py` | Consume one hint credit. |
| `/session/end` | `POST` | `API/app/api/routes.py` | Finalize session and return completion rewards. |
| `/documents/upload` | `POST` | `API/app/api/routes.py` | Registers uploaded document gamification reward in addition to document processing. |
| `/profile/{user_id}/avatar` | `PATCH` | `API/app/api/profile_routes.py` | Persist selected avatar after purchase/ownership validation. |

## 5. Data Storage

### Main Sprint 5 storage locations

- `player_states` collection in Firestore
  - Defined and used through `API/app/schemas/gamification_schema.py` and `API/app/services/gamification_service.py`.
  - Stores the persistent gamification profile for each learner.
- `users/{userId}/notifications` subcollection in Firestore
  - Used in `API/app/api/notifications.py` and read on the frontend in `frontend/emolearn/lib/Mobile/Pages/NotificationsScreen.dart`.
- User document fields in Firestore
  - `fcmTokens`, `avatarType`, `avatarValue`, notification settings such as `notifications_enabled`, daily-goal settings such as `daily_goal_minutes`, and reminder tracking such as `last_goal_reminder_date`.

### PlayerState fields related to Sprint 5

Source: `API/app/schemas/gamification_schema.py`

- XP and progression:
  - `xp_total`
  - `level`
  - `xp_current_level`
  - `xp_needed_next`
  - `monthly_xp`
  - `monthly_xp_reset_at`
  - `course_xp`
- Coins and reward store:
  - `coin_balance`
  - `coin_lifetime_earned`
  - `owned_encouragement_pack_ids`
  - `active_encouragement_pack_id`
  - `owned_avatar_preset_ids`
  - `extra_hint_credits`
- Streak and engagement:
  - `current_streak`
  - `longest_streak`
  - `last_login_date`
  - `total_study_minutes`
- Performance counters:
  - `total_questions_answered`
  - `total_correct_answers`
  - `consecutive_correct`
  - `perfect_sessions`
  - `failed_then_aced_count`
  - `speed_rounds_completed`
  - `last_answer_correct`
  - `last_answer_used_hint`
  - `last_wrong_answer`
  - `latest_wrong_tip`
- Content/course counters:
  - `uploaded_documents_count`
  - `completed_courses_count`
  - `joined_courses_count`
  - `total_flashcard_sessions`
  - `total_cards_reviewed`
- Achievements:
  - `unlocked_badges`

### Notification document fields

Source: `API/app/api/notifications.py`

- `id`
- `title`
- `body`
- `type`
- `isRead`
- `createdAt`

## 6. Gamification Rules

### XP calculation logic

Source: `API/app/services/gamification_service.py`

- `on_answer_submitted(...)`
  - Correct answer: `+10 XP`
  - Correct answer without hint: additional `+15 XP`
- `on_session_completed(...)`
  - Session completion base reward: `+25 XP`
- `on_login(...)`
  - Daily login reward: `+5 XP`
  - Additional streak bonus at 7-day multiples: `+50 XP`
- `on_document_uploaded(...)`
  - Document upload reward: `+15 XP`
- `on_course_completed(...)`
  - Course completion reward: `+100 XP`
- `on_speed_round_completed(...)`
  - Speed round reward: `+20 XP`
- `on_flashcard_session_completed(...)`
  - XP formula: `20 + (known_cards * 3) + total_cards_reviewed`
  - Additional `+2 XP` if `learning_cards > 0`

### Level progression

Sources:
- Backend canonical logic: `API/app/services/gamification_service.py`
- Backend constants: `API/app/schemas/gamification_schema.py`

Implemented backend logic:
- Initial requirement for level 1 to level 2: `500 XP`
- Next level requirement multiplies by `1.5`
- Constants:
  - `XP_PER_LEVEL = 500`
  - `LEVEL_MULTIPLIER = 1.5`

Important note:
- The lightweight frontend model in `frontend/emolearn/lib/models/player_state_model.dart` computes level linearly using `(xpTotal / 500).floor() + 1`, which does not match the backend’s progressive scaling logic. The backend should be treated as the source of truth.

### Badge unlock logic

Source: `API/app/services/gamification_service.py`

Implemented badges and conditions:

- Streak badges
  - `first_spark`: `current_streak >= 3`
  - `on_a_roll`: `current_streak >= 7`
  - `week_warrior`: `current_streak >= 14`
  - `unstoppable`: `current_streak >= 30`
  - `legendary`: `current_streak >= 100`
- Study-time badges
  - `curious_mind`: `total_study_minutes >= 30`
  - `deep_diver`: `total_study_minutes >= 180`
  - `scholar`: `total_study_minutes >= 600`
  - `academic`: `total_study_minutes >= 3000`
  - `einstein_mode`: `total_study_minutes >= 6000`
- Performance badges
  - `quick_learner`: `consecutive_correct >= 10`
  - `perfectionist`: `perfect_sessions >= 5`
  - `speed_demon`: `speed_rounds_completed >= 10`
  - `comeback_kid`: `failed_then_aced_count >= 5`
- Content/course badges
  - `first_upload`: `uploaded_documents_count >= 1`
  - `librarian`: `uploaded_documents_count >= 10`
  - `course_crusher`: `completed_courses_count >= 5`
  - `collector`: `joined_courses_count >= 10`
- Emotion-performance badge
  - `focus_master`
  - Triggered in `evaluate_emotion_performance(...)` if:
    - `frames_with_face >= 5`
    - `dominant_emotion == "happy"`
    - `happy >= 0.70`

### Streak computation

Primary backend logic:
- `API/app/services/gamification_service.py`
- Endpoint trigger: `POST /gamification/login` in `API/app/api/gamification_routes.py`

Behavior:
- Streak is updated on login using `last_login_date`, `current_streak`, and `longest_streak`.
- The service increments or resets streak depending on the number of days since the previous login.

Important note:
- `frontend/emolearn/lib/providers/gamification_provider.dart` also updates local streak-related fields directly in Firestore using `last_active_date`. This is not the same field name as the backend’s `last_login_date`, so the frontend local activity handling should be considered supplementary rather than canonical.

### Daily challenge logic

- Not found as a dedicated backend daily-challenge module.
- A daily reminder behavior exists in `frontend/emolearn/lib/services/inapp_notification_handler.dart`, but this is not a full daily challenge implementation.

### Leaderboard ranking logic

Source: `API/app/services/gamification_service.py`

- `get_global_leaderboard(limit)`
  - Orders learners by `xp_total` descending.
- `get_monthly_leaderboard(limit)`
  - Orders learners by `monthly_xp` descending.
  - Calls `_check_monthly_reset(...)` before ranking.
- `get_course_leaderboard(course_id, limit)`
  - Uses per-course values from `course_xp`.

## 7. Sprint 5 Use Cases

### Implemented use cases

- View personal gamification dashboard
  - Supported by `LPHomeScreen` and `DashboardProvider`.
- View XP, level, and progression
  - Supported by dashboard API calls and XP models.
- View earned and locked badges
  - Supported by `BadgesScreen`.
- View leaderboard rankings
  - Supported by `LeaderboardScreen` and leaderboard endpoints.
- Receive badge unlock notification
  - Supported by backend notification creation and frontend notification handling.
- Receive level-up notification
  - Supported by backend notification creation.
- Purchase encouragement packs
  - Supported by store UI and backend store purchase route.
- Purchase avatar presets
  - Supported by store purchase logic and avatar ownership fields.
- Purchase hint credits
  - Supported by hint tab and `extra_hint_credits`.
- Equip encouragement pack
  - Supported by `/store/equip`.
- Use hint credit during quiz
  - Supported by `/session/hint/unlock`.
- Mark notifications as read
  - Supported by notification read endpoint and notification screen.
- Delete notifications
  - Supported by notification delete endpoint and notification screen.

### Partially implemented or split use cases

- Equip purchased avatar
  - Purchase ownership is handled in gamification state, but actual avatar selection persistence is done through `/profile/{user_id}/avatar`, not through `/gamification/player/{user_id}/store/equip`.
- Analytics dashboard
  - Dashboard metrics are implemented, but some areas are more operational statistics than a dedicated analytics/reporting subsystem.

### Not found clearly in code

- Dedicated daily challenge gameplay screen
- Weekly report export
- Dedicated reporting file export
- Explicit “emotion trend insights” screen with a verified charting workflow
- Dedicated “recommended focus areas” engine clearly tied to Sprint 5 dashboard screens

## 8. Recommended Textual Use Case

### Suggested use case for the report

- **Use case name:** Complete Learning Session and Receive Rewards
- **Primary actor:** Learner
- **Supporting systems:** Flutter mobile app, FastAPI backend, Firestore, Firebase Cloud Messaging
- **Preconditions:** The learner is authenticated and has an existing player state.
- **Trigger:** The learner answers learning questions and completes the session.
- **Main success scenario:**
  1. The learner starts a learning or quiz session.
  2. The learner submits an answer.
  3. The frontend sends the action and affect summary to the backend.
  4. The backend updates XP and player metrics.
  5. The backend evaluates level progression and badge conditions.
  6. If a badge or level-up occurs, the backend creates a notification and sends an FCM message.
  7. At session end, the backend awards completion XP and updates session statistics.
  8. The frontend refreshes the dashboard and displays the updated rewards state.
- **Alternative flows:**
  - If the learner uses a hint, one hint credit is consumed.
  - If no hint credits remain, the learner must purchase more from the store.
  - If no new badge is unlocked, the session still updates XP and streak metrics.
- **Postconditions:** Player state, badges, XP, and notifications are persisted in Firestore.

## 9. Activity Diagram Information

### Suggested title

`Sprint 5 - Learner Session Reward and Notification Flow`

### Main swimlanes

- Learner
- Flutter App
- FastAPI Backend
- GamificationService
- Firestore
- Notification Service

### Main decisions

- Was the submitted answer correct?
- Was a hint used?
- Did the learner level up?
- Were new badges unlocked?
- Did the learner complete the session?

### Mermaid activity-style flow

```mermaid
flowchart TD
    A[Learner starts session] --> B[Flutter App sends answer/action]
    B --> C[POST /affect/log/action]
    C --> D[GamificationService.on_answer_submitted]
    D --> E{Answer correct?}
    E -- Yes --> F[Add answer XP]
    E -- No --> G[Update wrong-answer state]
    F --> H{Hint used?}
    G --> H
    H -- No --> I[Add no-hint bonus]
    H -- Yes --> J[Skip bonus]
    I --> K[Update PlayerState in Firestore]
    J --> K
    K --> L[Evaluate badges]
    L --> M{New badges?}
    M -- Yes --> N[Create Firestore notification and send FCM]
    M -- No --> O[Return answer result]
    N --> O
    O --> P{Session ended?}
    P -- Yes --> Q[POST /session/end]
    Q --> R[GamificationService.on_session_completed]
    R --> S[Add session completion XP]
    S --> T[Update PlayerState]
    T --> U{Level up?}
    U -- Yes --> V[Create level-up notification]
    U -- No --> W[Return completion result]
    V --> W
    W --> X[Refresh dashboard]
```

### PlantUML activity diagram

```plantuml
@startuml
title Sprint 5 - Learner Session Reward and Notification Flow

|Learner|
start
:Start learning session;
:Submit answer;

|Flutter App|
:Send answer/action to backend;

|FastAPI Backend|
:POST /affect/log/action;

|GamificationService|
:on_answer_submitted(...);
if (Answer correct?) then (yes)
  :Add base XP;
  if (Hint used?) then (no)
    :Add no-hint bonus;
  endif
else (no)
  :Update wrong-answer state;
endif
:Update counters and state;
:Check badges;

|Firestore|
:Persist PlayerState;

|GamificationService|
if (New badges unlocked?) then (yes)
  |Notification Service|
  :Create notification document;
  :Send FCM message;
endif

|FastAPI Backend|
:Return answer result;

|Learner|
:End session;

|FastAPI Backend|
:POST /session/end;

|GamificationService|
:on_session_completed(...);
:Add session completion XP;
:Update PlayerState;
if (Level up?) then (yes)
  |Notification Service|
  :Create level-up notification;
endif

|FastAPI Backend|
:Return completion result;

|Flutter App|
:Refresh dashboard and rewards UI;
stop
@enduml
```

### Short report paragraph

The Sprint 5 activity flow begins when the learner interacts with a learning session and submits answers through the mobile application. Each answer triggers backend gamification processing, where XP, correctness counters, streak-related values, and badge conditions are updated and persisted in Firestore. If reward milestones are reached, the backend generates notification records and may dispatch push notifications through Firebase Cloud Messaging. At session completion, the backend performs a second update step to award completion XP, evaluate level progression, and return the final reward state to the frontend for dashboard refresh.

## 10. Class Diagram Information

### Core classes to include

- `GamificationService`
- `PlayerState`
- `BadgeDefinition`
- `StoreItem`
- `CoinEvent`
- `XPChange`
- `LeaderboardEntry`
- `LeaderboardResponse`
- `DashboardApiService`
- `DashboardProvider`
- `GamificationProvider`
- `DashboardSnapshot`
- `PlayerStateModel` from `dashboard_models.dart`
- `StoreItemModel`
- `BadgeDefinitionModel`
- `LeaderboardModel`
- `NotificationsScreen`
- `InAppNotificationHandler`

### Important attributes

- `PlayerState`
  - `xp_total`
  - `level`
  - `xp_current_level`
  - `xp_needed_next`
  - `coin_balance`
  - `owned_encouragement_pack_ids`
  - `active_encouragement_pack_id`
  - `owned_avatar_preset_ids`
  - `extra_hint_credits`
  - `current_streak`
  - `longest_streak`
  - `monthly_xp`
  - `unlocked_badges`
- `StoreItem`
  - `id`
  - `name`
  - `category`
  - `price_coins`
  - `equippable`
  - `grant_amount`
  - `avatar_preset_id`
- `XPChange`
  - `xp_earned`
  - `xp_total`
  - `level`
  - `level_up`
  - `new_badges`
- `LeaderboardEntry`
  - `user_id`
  - `display_name`
  - `xp`
  - `rank`

### Relationships

- `GamificationService` uses `PlayerState`.
- `GamificationService` evaluates `BadgeDefinition`.
- `GamificationService` returns `XPChange`.
- `GamificationService` returns `LeaderboardResponse`.
- `LeaderboardResponse` contains `LeaderboardEntry`.
- `DashboardProvider` uses `DashboardApiService`.
- `DashboardProvider` exposes `DashboardSnapshot`.
- `DashboardSnapshot` contains `PlayerStateModel`, badges, streak, leaderboards, and affect health.
- `NotificationsScreen` reads notification documents and calls notification endpoints.
- `InAppNotificationHandler` listens for notification documents and FCM events.

### Important modeling note

The store inventory, coin wallet, avatar ownership, and hint credits are not implemented as standalone backend classes. They are represented as fields inside `PlayerState`, plus store metadata in `StoreItem`. A class diagram should therefore avoid inventing unsupported entity classes unless they are explicitly labeled as conceptual rather than implemented.

### Existing class diagram file

- `corrected_gamification_class_diagram.puml`

### Suggested diagram title

`Sprint 5 - Gamification, Rewards, and Dashboard Class Structure`

### Mermaid class diagram

```mermaid
classDiagram
    class GamificationService {
      +award_coins(user_id, amount, reason, event_id)
      +purchase_item(user_id, item_id)
      +equip_item(user_id, item_id)
      +consume_hint_credit(user_id)
      +on_answer_submitted(user_id, correct, used_hint, question_id, skill)
      +on_session_completed(user_id, session_ks, duration_minutes, course_id)
      +on_login(user_id)
      +on_document_uploaded(user_id)
      +on_course_completed(user_id, course_id, count_completion)
      +on_course_joined(user_id, course_id, count_join)
      +get_player_state(user_id)
      +get_global_leaderboard(limit)
      +get_monthly_leaderboard(limit)
    }

    class PlayerState {
      +user_id
      +xp_total
      +level
      +xp_current_level
      +xp_needed_next
      +coin_balance
      +owned_encouragement_pack_ids
      +active_encouragement_pack_id
      +owned_avatar_preset_ids
      +extra_hint_credits
      +current_streak
      +longest_streak
      +monthly_xp
      +unlocked_badges
    }

    class BadgeDefinition {
      +id
      +name
      +description
      +icon
      +category
    }

    class StoreItem {
      +id
      +name
      +category
      +price_coins
      +equippable
      +grant_amount
      +avatar_preset_id
    }

    class XPChange {
      +xp_earned
      +xp_total
      +level
      +level_up
      +new_badges
    }

    class LeaderboardEntry {
      +user_id
      +display_name
      +xp
      +rank
    }

    class LeaderboardResponse {
      +entries
      +generated_at
    }

    class DashboardApiService {
      +fetchPlayerState(userId)
      +fetchXpProgress(userId)
      +fetchPlayerBadges(userId)
      +fetchStreakInfo(userId)
      +fetchGlobalLeaderboard(limit)
      +fetchMonthlyLeaderboard(limit)
      +fetchStoreItems()
      +purchaseItem(userId, itemId)
      +equipItem(userId, itemId)
      +unlockHint(userId, courseId, questionId)
    }

    class DashboardProvider {
      +initialize()
      +load()
      +refresh()
    }

    class GamificationProvider {
      +startQuizSession(sessionId)
      +onAnswerSubmitted(isCorrect, questionId)
      +stopQuizSession()
      +refreshFromBackend()
    }

    class DashboardSnapshot
    class PlayerStateModel
    class StoreItemModel
    class BadgeDefinitionModel
    class LeaderboardModel
    class NotificationsScreen
    class InAppNotificationHandler

    GamificationService --> PlayerState
    GamificationService --> BadgeDefinition
    GamificationService --> StoreItem
    GamificationService --> XPChange
    GamificationService --> LeaderboardResponse
    LeaderboardResponse *-- LeaderboardEntry
    DashboardProvider --> DashboardApiService
    DashboardProvider --> DashboardSnapshot
    DashboardSnapshot *-- PlayerStateModel
    DashboardApiService --> StoreItemModel
    DashboardApiService --> BadgeDefinitionModel
    DashboardApiService --> LeaderboardModel
    GamificationProvider --> PlayerStateModel
    NotificationsScreen --> InAppNotificationHandler
```

### PlantUML class diagram

```plantuml
@startuml
title Sprint 5 - Gamification, Rewards, and Dashboard Class Structure
skinparam classAttributeIconSize 0
hide empty members

class GamificationService {
  +award_coins(user_id, amount, reason, event_id)
  +purchase_item(user_id, item_id)
  +equip_item(user_id, item_id)
  +consume_hint_credit(user_id)
  +on_answer_submitted(user_id, correct, used_hint, question_id, skill)
  +on_session_completed(user_id, session_ks, duration_minutes, course_id)
  +on_login(user_id)
  +on_document_uploaded(user_id)
  +on_course_completed(user_id, course_id, count_completion)
  +on_course_joined(user_id, course_id, count_join)
  +get_player_state(user_id)
  +get_global_leaderboard(limit)
  +get_monthly_leaderboard(limit)
}

class PlayerState {
  +user_id
  +xp_total
  +level
  +xp_current_level
  +xp_needed_next
  +coin_balance
  +owned_encouragement_pack_ids
  +active_encouragement_pack_id
  +owned_avatar_preset_ids
  +extra_hint_credits
  +current_streak
  +longest_streak
  +monthly_xp
  +unlocked_badges
}

class BadgeDefinition
class StoreItem
class CoinEvent
class XPChange
class LeaderboardEntry
class LeaderboardResponse
class DashboardApiService
class DashboardProvider
class GamificationProvider
class DashboardSnapshot
class "dashboard_models.dart::PlayerStateModel" as DashboardPlayerStateModel
class StoreItemModel
class BadgeDefinitionModel
class LeaderboardModel
class NotificationsScreen
class InAppNotificationHandler

GamificationService --> PlayerState
GamificationService --> BadgeDefinition
GamificationService --> StoreItem
GamificationService --> XPChange
GamificationService --> LeaderboardResponse
LeaderboardResponse *-- LeaderboardEntry
DashboardProvider --> DashboardApiService
DashboardProvider --> DashboardSnapshot
DashboardSnapshot *-- DashboardPlayerStateModel
DashboardApiService --> StoreItemModel
DashboardApiService --> BadgeDefinitionModel
DashboardApiService --> LeaderboardModel
GamificationProvider --> DashboardPlayerStateModel
NotificationsScreen --> InAppNotificationHandler

note bottom of PlayerState
Reward ownership, hint credits, and avatar ownership
are implemented as fields in PlayerState rather than
as separate backend entity classes.
end note
@enduml
```

## 11. Dynamic View Information

### Suggested title

`Sprint 5 - Answer Submission, Reward Update, and Notification Flow`

### Recommended scope

Use a sequence diagram centered on reward processing after a learner answer, because this flow connects the mobile UI, backend answer processing, gamification, Firestore persistence, and notifications.

### Existing file

- No dedicated Sprint 5 sequence diagram file was clearly confirmed in the inspected repository.

### Sequence/communication messages

1. Learner -> `QuizScreen`: `submitAnswer()`
2. `QuizScreen` -> backend `/affect/log/action`: `postAnswerResult(answer, ferVector, metadata)`
3. `/affect/log/action` -> `GamificationService`: `on_answer_submitted(user_id, correct, used_hint, question_id, skill)`
4. `GamificationService` -> Firestore `player_states/{user}`: `loadPlayerState()`
5. `GamificationService` -> Firestore `player_states/{user}`: `saveUpdatedState()`
6. `GamificationService` -> notification module: `notifyBadgeUnlocks()` or `notifyLevelUp()`
7. notification module -> Firestore `users/{user}/notifications`: `createNotification()`
8. notification module -> FCM: `sendPush()`
9. backend `/affect/log/action` -> `QuizScreen`: `answerResult(xp, level, newBadges, nextQuestion)`
10. `QuizScreen` -> `GamificationProvider`: `refreshFromBackend()`
11. `GamificationProvider` / `DashboardProvider` -> `DashboardApiService`: `fetchPlayerState()` / `fetchDashboardSnapshot()`
12. `DashboardApiService` -> backend gamification routes: `getPlayerState/getXp/getBadges/getStreak`
13. backend -> frontend: `dashboardData()`
14. frontend -> Learner: `displayUpdatedRewards()`

### Mermaid sequence diagram

```mermaid
sequenceDiagram
    actor Learner
    participant QuizScreen
    participant AffectRoute as POST /affect/log/action
    participant GamificationService
    participant Firestore as Firestore player_states
    participant Notifications as Notification Module
    participant FCM
    participant DashboardApi as DashboardApiService

    Learner->>QuizScreen: submitAnswer()
    QuizScreen->>AffectRoute: postAnswerResult(...)
    AffectRoute->>GamificationService: on_answer_submitted(...)
    GamificationService->>Firestore: loadPlayerState()
    GamificationService->>Firestore: saveUpdatedState()
    GamificationService->>Notifications: notifyBadgeUnlocks()/notifyLevelUp()
    Notifications->>Firestore: createNotification()
    Notifications->>FCM: sendPush()
    AffectRoute-->>QuizScreen: answerResult(...)
    QuizScreen->>DashboardApi: refreshGamificationData()
    DashboardApi->>AffectRoute: related state refresh via gamification endpoints
    AffectRoute-->>DashboardApi: updatedState()
    DashboardApi-->>QuizScreen: dashboardData()
    QuizScreen-->>Learner: displayUpdatedRewards()
```

### Short report paragraph

The dynamic behavior of Sprint 5 is centered on the learner answer loop. After the learner submits an answer, the frontend posts the action data to the backend affect route, which delegates reward processing to `GamificationService`. The service updates the learner’s persistent state in Firestore, evaluates badges and level progression, and triggers notifications when milestones are reached. The resulting XP and badge information is then returned to the mobile application, which refreshes dashboard-related data and presents the updated reward state to the learner.

## 12. Sprint Review Content

### Paragraph 1

Sprint 5 introduced the core gamification infrastructure of the EmoLearn application by integrating persistent learner rewards into the mobile and backend layers. The implementation includes XP accumulation, progressive level calculation, badge unlocking, streak tracking, and leaderboard generation, all centered around a Firestore-backed `PlayerState` model managed by the backend `GamificationService`. This structure enables the system to convert learning activity into measurable engagement signals that can be surfaced consistently across the application.

### Paragraph 2

From the frontend perspective, the sprint delivered a dedicated dashboard experience composed of learner progress, streak, badge, and ranking views. These screens consume backend data through `DashboardApiService` and `DashboardProvider`, while `GamificationProvider` maintains a live view of player state from Firestore. The resulting interface gives learners direct feedback on their progress, coins, unlocked achievements, and comparative standings, thereby strengthening motivation and continuity of use.

### Paragraph 3

The sprint also implemented a reward-store mechanism that allows learners to spend coins on encouragement packs, avatar presets, and hint credits. The purchase logic is handled on the backend through dedicated gamification routes, while the frontend store interface is integrated into the dashboard area. In addition, hint credits are functionally linked to learning sessions through the hint-unlock route, creating a concrete connection between earned rewards and subsequent learning support.

### Paragraph 4

Notification support further extended the engagement model by combining Firestore-stored in-app notifications with Firebase Cloud Messaging push delivery. Badge unlocks and level-up events are generated by the backend service, while the frontend notification handler manages foreground display, notification reading, and deletion behavior. Overall, Sprint 5 establishes a coherent engagement layer that connects learning actions, persistent rewards, interface feedback, and user re-engagement mechanisms.

## 13. Missing or Unclear Information

### Implemented with clear code evidence

- XP award logic
- Progressive level logic in backend
- Badge evaluation logic
- Streak logic on login
- Global and monthly leaderboards
- Reward store purchases
- Hint credit consumption
- Badge and level-up notifications
- Notification read/delete behavior
- Dashboard aggregation via multiple endpoints

### Partially implemented or inconsistent

- Frontend level display logic
  - `frontend/emolearn/lib/models/player_state_model.dart` uses a linear `500 XP per level` calculation, while the backend uses progressive scaling by `1.5`.
- Frontend local streak updates
  - `GamificationProvider` uses `last_active_date`, while the backend canonical streak logic uses `last_login_date`.
- Avatar equip flow
  - Ownership is granted by gamification purchase logic, but applied avatar selection is persisted through `PATCH /profile/{user_id}/avatar`, not by `/store/equip`.
- Dashboard initialization
  - `DashboardProvider` initializes with sample/mock snapshot data before real API loading, so some UI states may be placeholders until refreshed.

### Not found in code

- Dedicated daily challenge backend logic
- Weekly report export
- Report file generation for analytics
- A clearly implemented “emotion trends” dashboard chart pipeline
- A clearly implemented “recommended focus areas” analytics engine
- A clearly implemented dedicated “Gamification Hub” screen under that exact name

### Safest reporting advice

For the report, it is safest to describe Sprint 5 as an implemented gamification and engagement layer with dashboard-oriented learner statistics, reward-store interactions, and notification support. It is less safe to claim a full analytics reporting subsystem, a daily challenge engine, or weekly report export unless additional code outside the inspected files is provided.
