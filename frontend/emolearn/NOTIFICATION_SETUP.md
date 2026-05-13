# Flutter Notification System - Complete Setup Guide

## Overview

Three-part notification system:
1. **FCM Device Token Management** — Auto token sync to Firestore
2. **In-App Notification Handler** — Custom animated banner in foreground
3. **Notifications Screen** — Real-time Firestore-backed UI

---

## Part 1: Firebase & Firestore Setup

### A. Enable Firebase Cloud Messaging (FCM)

1. Go to Firebase Console → Your Project
2. **Android Setup:**
   - Download `google-services.json`
   - Place in `android/app/`
   - FCM already enabled by default
   
3. **iOS Setup:**
   - Upload Apple Push Notification (APN) certificate in Firebase Console
   - APNs Authentication Key can be generated from Apple Developer account

### B. Firestore Collection Structure

Create this structure in Firestore:

```
users/{userId}/
├── fcmTokens: [array of strings]          // FCM tokens for this user
├── lastTokenUpdate: Timestamp              // When tokens last updated
└── notifications/
    ├── {notificationId1}/
    │   ├── id: string
    │   ├── title: string                   // "New Course Available"
    │   ├── body: string                    // Notification description
    │   ├── type: string                    // "badge_unlocked", "message", "alert", "reward", "course", "achievement", "reminder", "info"
    │   ├── isRead: boolean                 // Unread indicator
    │   └── createdAt: Timestamp            // When sent
    │
    └── {notificationId2}/
        └── ...
```

### C. Firestore Security Rules

Add these rules for secure notification access:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{userId} {
      allow read, write: if request.auth.uid == userId;
      
      match /notifications/{notification} {
        allow read, write: if request.auth.uid == userId;
      }
    }
  }
}
```

---

## Part 2: Android Configuration

### AndroidManifest.xml

Already included by firebase_messaging plugin, but ensure:

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
```

### build.gradle (app level)

Already configured by firebase_core. Verify:

```gradle
dependencies {
    implementation 'com.google.firebase:firebase-messaging'
}
```

---

## Part 3: iOS Configuration

### Info.plist

Ensure capabilities in Xcode:
- Push Notifications ✅
- Background Modes: Remote Notifications ✅

---

## Part 4: App Integration

### Step 1: Install Dependencies

```bash
flutter pub get
```

This installs:
- `firebase_messaging: ^15.1.3` — FCM
- `timeago: ^3.6.1` — Relative timestamps
- `shimmer: ^3.0.0` — Loading state
- `lottie: ^3.1.0` — Empty state animation

### Step 2: Main Entry Point

Already updated in `lib/main.dart`:
- ✅ Initializes FCM on app launch
- ✅ Sets up background message handler
- ✅ Wraps app with notification initializer

### Step 3: User Auth Flow

**On Login:**
- `FCMTokenService.initializeNotifications()` auto-runs
- Requests notification permissions
- Gets FCM token → saves to `users/{userId}/fcmTokens`
- Listens to token refresh

**On Logout:**
- Calls `FCMTokenService.removeTokenOnLogout()`
- Removes token from Firestore array
- Already integrated in SettingsScreen, RegisterScreen

### Step 4: Navigation

Notification icon in HomeScreen AppBar:
- Click icon → Opens `NotificationsScreen`
- Shows real-time notifications from Firestore
- Marks all as read on first open
- Swipe to delete

---

## Part 5: Sending Notifications from Backend

### Backend API Example (Python/Node.js)

```python
from firebase_admin import messaging

def send_notification(user_id, title, body, notif_type):
    # Get user FCM tokens from Firestore
    tokens = db.collection('users').document(user_id).get().get('fcmTokens', [])
    
    if not tokens:
        return
    
    message = messaging.MulticastMessage(
        notification=messaging.Notification(title=title, body=body),
        data={
            'type': notif_type,
            'userId': user_id,
        },
        tokens=tokens,
    )
    
    response = messaging.send_multicast(message)
    print(f"Sent to {response.success_count} devices")

# Also save to Firestore for history
def log_notification(user_id, title, body, notif_type):
    db.collection('users').document(user_id).collection('notifications').add({
        'title': title,
        'body': body,
        'type': notif_type,
        'isRead': False,
        'createdAt': firestore.SERVER_TIMESTAMP,
    })
```

### Notification Types

Use these types for proper emoji display:

| Type | Emoji | Use Case |
|------|-------|----------|
| `badge_unlocked` | 🏅 | Achievement/Badge earned |
| `message` | 💬 | Chat/Message received |
| `alert` | ⚠️ | Important alert |
| `reward` | 🎁 | Reward/Prize |
| `course` | 📚 | New course available |
| `achievement` | 🌟 | Achievement milestone |
| `reminder` | ⏰ | Task/Lesson reminder |
| `info` | ℹ️ | General info |

---

## Part 6: Features Breakdown

### FCM Token Management (`fcm_token_service.dart`)

```dart
// On app start
await FCMTokenService().initializeNotifications();

// Automatically:
// ✅ Requests permissions
// ✅ Gets initial token
// ✅ Saves to Firestore
// ✅ Listens to token refresh
// ✅ Updates Firestore on refresh
```

**Firestore Updates:**
```
users/{userId}
├── fcmTokens: [token1, token2, token3, ...]  // Multiple devices
└── lastTokenUpdate: <current timestamp>
```

### In-App Banner (`inapp_notification_handler.dart`)

When app is **in foreground**:
- ✅ Intercepts notification
- ✅ Shows custom animated banner (slides down)
- ✅ Auto-dismisses after 3 seconds
- ✅ Swipe close or click X to dismiss
- ✅ Smooth slide-up exit animation

**Does NOT show:**
- OS popup
- Sound alert (can add if needed)

**In Background/Terminated:**
- OS handles normally

### Notifications Screen (`NotificationsScreen.dart`)

**Real-time Features:**
- ✅ Streams notifications from Firestore
- ✅ Auto-groups by: Today / Yesterday / Earlier
- ✅ Red badge count in AppBar
- ✅ Marks all as read on first open (batch update)
- ✅ Shimmer loading skeleton
- ✅ Empty state with Lottie animation
- ✅ Swipe-to-delete (removes from Firestore)
- ✅ Smooth animations as items appear/disappear

**UI Details:**
- Unread: blue left border + darker text
- Read: faded out + lighter text
- Icons: emoji based on notification type
- Timestamp: relative (e.g., "2 min ago")
- Dark mode support

---

## Part 7: Testing

### Manual Testing

1. **Token Sync:**
   - Launch app
   - Check Firestore: `users/{userId}/fcmTokens`
   - Should have ≥1 token

2. **In-App Banner:**
   - Send test notification via Firebase Console
   - Verify custom banner appears (not OS popup)
   - Check it auto-dismisses after 3 sec

3. **Notifications Screen:**
   - Open from AppBar icon
   - Verify real-time sync from Firestore
   - Test swipe-to-delete
   - Verify batch mark-as-read

### Firebase Console Testing

1. Go to Engage → Cloud Messaging → Send Your First Message
2. Select audience: **Single device**
3. Target: Use FCM registration token from Firestore
4. Fill: Title, Body, Notification type
5. Click Send → Should see banner in-app

---

## Part 8: Troubleshooting

### Tokens Not Saving

- ✓ Check Firestore rules allow user write
- ✓ Verify `users/{userId}` doc exists
- ✓ Check user is authenticated

### Banner Not Showing

- ✓ Verify `setupForegroundNotificationListener()` called
- ✓ App must be in foreground
- ✓ Check `_NotificationInitializer` is wrapping AuthGate

### Real-time Sync Not Working

- ✓ Verify Firestore rules
- ✓ Check notifications collection exists
- ✓ Verify real-time listener is active

---

## Part 9: Customization

### Change Banner Colors

Edit `_BannerWidget.dart` in `inapp_notification_handler.dart`:

```dart
Container(
  decoration: BoxDecoration(
    color: Colors.red.shade400,  // Change color here
    borderRadius: BorderRadius.circular(12),
  ),
)
```

### Add Sound Alert

In `setupForegroundNotificationListener()`:

```dart
// Play sound on foreground notification
await Wakelock.toggle(on: true);  // Optional
```

### Customize Emoji by Type

In `NotificationsScreen.dart`:

```dart
const icons = {
  'your_type': '🔔',  // Add custom types
  ...
};
```

---

## Quick Reference

| File | Purpose |
|------|---------|
| `fcm_token_service.dart` | Token lifecycle management |
| `inapp_notification_handler.dart` | Foreground banner UI + animation |
| `NotificationsScreen.dart` | Main notification list screen |
| `main.dart` | App initialization + FCM setup |
| `SettingsScreen.dart` | Logout cleanup |
| `HomeScreen.dart` | Navigation entry |

---

## Dependencies

```yaml
firebase_messaging: ^15.1.3
timeago: ^3.6.1
shimmer: ^3.0.0
lottie: ^3.1.0
```

All already added to `pubspec.yaml`.

---

## What's Ready

✅ FCM token auto-management  
✅ Custom in-app banner  
✅ Real-time Firestore sync  
✅ Batch mark-as-read  
✅ Swipe-to-delete  
✅ Shimmer loading  
✅ Empty state  
✅ Dark mode support  
✅ Date grouping  
✅ Unread indicator  
✅ Relative timestamps  
✅ Emoji by type  

Just implement your backend notification trigger logic!
