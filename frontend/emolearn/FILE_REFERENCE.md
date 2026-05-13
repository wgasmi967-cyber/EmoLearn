# 📁 Notification System — File Reference

## Service Layer

### `lib/services/fcm_token_service.dart`
**Purpose:** FCM token lifecycle management

**Key Methods:**
- `initializeNotifications()` — Async init on app start
- `_requestNotificationPermissions()` — Ask user for permission
- `_getAndSaveToken()` — Get token from FCM → save to Firestore
- `_setupTokenRefreshListener()` — Listen to token updates
- `removeTokenOnLogout()` — Clean up on logout

**Firestore Interactions:**
```
writes: users/{userId}.fcmTokens (array union/remove)
        users/{userId}.lastTokenUpdate (timestamp)
```

---

### `lib/services/inapp_notification_handler.dart`
**Purpose:** Foreground notification interception & custom banner

**Key Components:**
- `InAppNotificationHandler` — Main service class
- `_BannerWidget` — Animated banner UI component
- `_BannerWidgetState` — Banner animation state

**Key Methods:**
- `setupForegroundNotificationListener()` — Listen to `FirebaseMessaging.onMessage`
- `_showCustomBanner()` — Display animated banner
- `dismissBanner()` — Manual dismiss

**Animations:**
- Slide-down entrance (400ms, easeOut)
- Auto-dismiss after 3 seconds
- Slide-up exit (300ms, easeIn)

**Features:**
- ✅ No OS popup shown
- ✅ OverlayEntry for z-index management
- ✅ Safe area padding
- ✅ Dark mode support
- ✅ Tap to dismiss
- ✅ Close button

---

## UI Layer

### `lib/Mobile/Pages/NotificationsScreen.dart`
**Purpose:** Main notifications list screen

**Key Classes:**
- `NotificationModel` — Data model from Firestore
- `NotificationsScreen` — StatefulWidget
- `_NotificationsScreenState` — Screen logic
- `_NotificationCard` — Individual notification item

**Key Methods:**
- `_setupNotificationsStream()` — Real-time Firestore listener
- `_markAllAsRead()` — Batch update to Firestore
- `_deleteNotification()` — Remove from Firestore
- `_groupByDate()` — Group by Today/Yesterday/Earlier
- `_getNotificationIcon()` — Emoji by type
- `_getUnreadCount()` — Badge count

**Firestore Interactions:**
```
reads:  users/{userId}/notifications (real-time snapshots)
writes: users/{userId}/notifications/{id}.isRead = true
        users/{userId}/notifications/{id} (delete on swipe)
```

**UI Features:**
- ✅ Real-time updates via StreamBuilder
- ✅ SliverList with date grouping
- ✅ Shimmer skeleton loading
- ✅ Lottie empty state animation
- ✅ Dismissible (swipe-to-delete)
- ✅ Unread indicator (blue border)
- ✅ Relative timestamps
- ✅ Badge count in AppBar
- ✅ Dark mode support
- ✅ Emoji icons by type

---

## App Integration

### `lib/main.dart`
**Changes:**
- ✅ Import FCM & services
- ✅ Add `_firebaseMessagingBackgroundHandler()` — Background message handler
- ✅ Changed `MyApp` from StatelessWidget → StatefulWidget
- ✅ Added `_NotificationInitializer` wrapper widget
- ✅ Initializes `FCMTokenService` on app start
- ✅ Wraps AuthGate with notification setup

**Flow:**
```
main()
  ↓
Firebase.initializeApp()
  ↓
FirebaseMessaging.onBackgroundMessage(handler)
  ↓
MyApp()
  ├─ _NotificationInitializer
  │   └─ FCMTokenService().initializeNotifications()
  │   └─ setupForegroundNotificationListener()
  └─ AuthGate()
```

---

### `lib/Mobile/HomeScreen.dart`
**Changes:**
- ✅ Import `NotificationsScreen`
- ✅ Update notification button to use new screen

**Navigation:**
```dart
IconButton(
  onPressed: () => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (context) => const NotificationsScreen(),
    ),
  ),
  icon: Icon(Icons.notifications),
)
```

---

### `lib/Mobile/SettingsScreen.dart`
**Changes:**
- ✅ Import `FCMTokenService`
- ✅ Call `removeTokenOnLogout()` before `signOut()`

**Logout Flow:**
```dart
onPressed: () async {
  await FCMTokenService().removeTokenOnLogout();
  await FirebaseAuth.instance.signOut();
  // ... cleanup
}
```

---

### `lib/auth/RegisterScreen.dart`
**Changes:**
- ✅ Import `FCMTokenService`
- ✅ Call `removeTokenOnLogout()` on sign out

**Logout Flow:**
```dart
onPressed: () async {
  await FCMTokenService().removeTokenOnLogout();
  await FirebaseAuth.instance.signOut();
  // ... navigation
}
```

---

### `lib/auth/LoginPage.dart`
**No changes needed** — FCM auto-initializes on next app launch

---

## Assets

### `assets/animations/empty_notifications.json`
- **Purpose:** Lottie animation for empty state
- **Size:** ~3KB
- **Type:** JSON animation (rotating bell icon)
- **Customization:** Replace with custom animation

---

## Configuration

### `pubspec.yaml`
**Packages Added:**
```yaml
firebase_messaging: ^15.1.3  # FCM
timeago: ^3.6.1              # Relative timestamps
shimmer: ^3.0.0              # Loading skeleton
lottie: ^3.1.0               # Animations
```

**Assets Added:**
```yaml
assets:
  - assets/animations/
```

---

## Data Models

### NotificationModel (NotificationsScreen.dart)

```dart
class NotificationModel {
  final String id;              // Firestore doc ID
  final String title;           // "New Course Available"
  final String body;            // "You unlocked Mathematics 101"
  final String type;            // "course", "badge_unlocked", etc.
  final bool isRead;            // Unread indicator
  final Timestamp createdAt;    // Server timestamp
}
```

---

## Firestore Structure

### Required Collections

```
┌─ users/{userId}/
│  ├─ fcmTokens: [array<string>]         // Multiple devices
│  ├─ lastTokenUpdate: Timestamp          // Token update time
│  │
│  └─ notifications/{notificationId}/
│     ├─ id: string                       // Unique ID
│     ├─ title: string                    // Notification title
│     ├─ body: string                     // Notification body
│     ├─ type: string                     // Type for emoji
│     ├─ isRead: boolean                  // Read status
│     └─ createdAt: Timestamp             // Sent time
```

### Example Document

```json
{
  "id": "notif_123",
  "title": "New Course Available",
  "body": "You unlocked Mathematics 101 - Advanced Calculus",
  "type": "course",
  "isRead": false,
  "createdAt": {"_seconds": 1715511600}
}
```

---

## Notification Types

Maps type → Emoji:

```dart
const icons = {
  'badge_unlocked': '🏅',
  'message': '💬',
  'alert': '⚠️',
  'reward': '🎁',
  'course': '📚',
  'achievement': '🌟',
  'reminder': '⏰',
  'info': 'ℹ️',
};
```

Default: `📬` (mailbox)

---

## Stream Architecture

### FCM Token Service
```
App Start
  ↓
requestPermission()
  ↓
getToken() → Save to Firestore
  ↓
onTokenRefresh.listen() → Update Firestore
  ↓
On Logout
  ↓
removeToken() → Remove from Firestore
```

### In-App Handler
```
FirebaseMessaging.onMessage.listen()
  ↓
foreground? 
  ├─ Yes → Show custom banner
  └─ No  → (Handled by OS)
```

### Notifications Screen
```
Firestore.collection('users/{userId}/notifications')
  .orderBy('createdAt', descending: true)
  .snapshots()
  ↓
StreamBuilder → Update UI
  ↓
First load? → Mark all as read (batch)
  ↓
Display with real-time updates
```

---

## Dependencies Tree

```
main.dart
├─ Firebase Core
├─ Firebase Auth
├─ Firebase Cloud Messaging
├─ Cloud Firestore
│
├─ FCMTokenService
│  ├─ FirebaseMessaging
│  ├─ Firestore
│  └─ FirebaseAuth
│
├─ InAppNotificationHandler
│  ├─ FirebaseMessaging
│  └─ Material (Overlay, Animation)
│
└─ NotificationsScreen
   ├─ Firestore
   ├─ Firebase Auth
   ├─ timeago (timestamps)
   ├─ shimmer (loading)
   └─ lottie (empty state)
```

---

## Error Handling

### FCM Token Service
- ✅ Handles token fetch failure
- ✅ Handles Firestore write errors
- ✅ Merges document if not found
- ✅ Catches and logs all errors

### Notification Screen
- ✅ Shows error state on Firestore failure
- ✅ Handles empty list gracefully
- ✅ Shimmer during loading
- ✅ Catches batch write errors

### In-App Handler
- ✅ Null-safe notification data
- ✅ Safe area padding
- ✅ Mounted context check

---

## Performance Considerations

- ✅ Lazy initialization: Services start on demand
- ✅ Real-time listeners: Only when screen visible
- ✅ Batch writes: Mark all read in single operation
- ✅ Dismissible caching: Optimized swipe detection
- ✅ Shimmer loading: Responsive during fetch
- ✅ SliverList: Efficient large lists

---

## Security

### Firestore Rules
```
Only user can read/write their own:
- users/{userId} ← Auth check
- users/{userId}/notifications/* ← Auth check
```

### Token Safety
- Tokens stored in Firestore (encrypted at rest)
- Removed on logout
- Updated on refresh
- Array union prevents duplicates

---

## Testing Points

- [ ] Token saved on first launch
- [ ] Token removed on logout
- [ ] Token refreshes are captured
- [ ] Banner appears in foreground
- [ ] Banner auto-dismisses
- [ ] Real-time updates work
- [ ] Batch mark-as-read works
- [ ] Swipe delete removes doc
- [ ] Empty state shows with lottie
- [ ] Timestamps are relative ("2 min ago")
- [ ] Emojis display by type
- [ ] Badge count updates

---

**Total Files:** 3 new + 5 modified  
**Lines of Code:** ~800  
**Packages:** 4 new  
**Build Time:** No impact (packages pre-compiled)
