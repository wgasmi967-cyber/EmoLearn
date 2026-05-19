# EmoLearn Onboarding Flow 🚀

A complete, gamified onboarding experience that welcomes new users to EmoLearn with smooth animations, micro-interactions, and personalized learning setup.

## 📋 Overview

The onboarding flow consists of **8 interactive screens** that guide users through setting up their learning profile:

1. **Welcome** - Animated intro with brand identity
2. **Name Input** - Personalization with emoji reactions
3. **Emotion Check-in** - Learning baseline assessment (5 emotions)
4. **Category Selection** - Multi-select learning interests (up to 4)
5. **Learning Style** - Single-select learning preference
6. **Keywords** - Floating tag cloud selection (up to 5 keywords)
7. **Daily Goal** - Learning commitment & notification setup
8. **Summary** - Profile preview with confetti celebration

## 🎨 Features

- ✨ **Smooth Transitions** - Slide and fade animations between steps
- 🎯 **Micro-interactions** - Scale, glow, and bounce effects on interactions
- 🎊 **Celebration** - Confetti animation on completion
- 📱 **Responsive** - Works on all screen sizes
- 🌙 **Dark Mode** - Automatic adaptation to system theme
- 🔥 **Firebase Sync** - Persists data to Firestore + local cache
- ⏪ **Skip Support** - Users can go back/forward through steps
- 🚀 **One-time Flow** - Runs only once per user account

## 📁 File Structure

```
lib/
├── models/
│   └── onboarding_model.dart          # Data models & constants
├── providers/
│   └── onboarding_provider.dart       # State management
├── Mobile/
│   ├── OnboardingScreen.dart          # Main flow coordinator
│   ├── OnboardingGate.dart            # Gate check (completed?)
│   └── Onboarding/
│       ├── onboarding_step1_welcome.dart
│       ├── onboarding_step2_name.dart
│       ├── onboarding_step3_emotion.dart
│       ├── onboarding_step4_categories.dart
│       ├── onboarding_step5_learning_style.dart
│       ├── onboarding_step6_keywords.dart
│       ├── onboarding_step7_daily_goal.dart
│       └── onboarding_step8_summary.dart
```

## 🔄 Data Flow

### Onboarding Data Model
```dart
OnboardingData {
  String? name;                          // User's display name
  String? learningEmotion;               // Current emotion about learning
  List<String> preferredCategories;      // Topics (up to 4)
  String? learningStyle;                 // Learning preference value
  List<String> focusKeywords;            // Focus areas (up to 5)
  int? dailyGoalMinutes;                 // Daily commitment time
  bool notificationsEnabled;             // Push notifications
  bool onboardingCompleted;              // Completed flag
  DateTime? completedAt;                 // Completion timestamp
}
```

### Storage

**Local (SharedPreferences)**
- Key: `onboarding_data` (JSON string)
- Purpose: Offline access, immediate persistence

**Firebase (Firestore)**
- Collection: `users/{uid}`
- Merged with existing user document
- Purpose: Cross-device sync, backend personalization

## 🎮 Usage

### Automatic Flow (Recommended)

The onboarding runs automatically on first app launch:

```dart
// main.dart already configured - just run the app
// OnboardingGate checks completion status automatically
```

### Manual Integration

If you need to show onboarding manually (e.g., skip onboarding button):

```dart
// In any screen
final onboardingProvider = context.read<OnboardingProvider>();
await onboardingProvider.reset();  // Clear completed flag

Navigator.of(context).pushReplacement(
  MaterialPageRoute(
    builder: (_) => OnboardingScreen(
      onOnboardingComplete: () {
        Navigator.pop(context);
      },
    ),
  ),
);
```

## 💾 Accessing Onboarding Data

### In Providers
```dart
final onboarding = context.read<OnboardingProvider>();
print(onboarding.data.name);              // "Sarah"
print(onboarding.data.learningEmotion);   // "Fun"
print(onboarding.data.preferredCategories); // ["Science", "Tech"]
```

### In Widgets
```dart
Consumer<OnboardingProvider>(
  builder: (context, onboarding, _) {
    return Text('Welcome back, ${onboarding.data.name}!');
  },
)
```

### Persisting Changes
```dart
final provider = context.read<OnboardingProvider>();
provider.setName("Alex");
provider.setDailyGoal(20);
await provider.saveLocal();      // Local only
await provider.saveToFirebase(); // Firebase + local
```

## 🎨 Customization

### Colors
Brand colors are defined in each step widget:
- **Primary**: `Color(0xFF6C63FF)` (Deep Purple)
- **Accent**: `Color(0xFF43E6C5)` (Cyan)

Update the `LinearGradient` values in each step file to change colors.

### Content/Text
All text strings are inline. Update them in each step widget:
```dart
Text("How do you like to learn?")  // Edit directly
```

### Animations
Adjust animation durations in step files:
```dart
AnimationController(
  duration: const Duration(milliseconds: 600),  // ← Change here
  vsync: this,
)
```

### Icons/Emojis
Update emoji arrays in `onboarding_model.dart`:
```dart
static const List<String> emotions = ['😴', '😰', '😐', '😊', '🤩'];
// Add/change emojis here
```

### Keywords
Edit the keyword list in `onboarding_model.dart`:
```dart
static const List<String> keywords = [
  'Focus', 'Confidence', 'Creativity',  // Edit this list
  // ... add more keywords
];
```

## 🚀 Integration with App Features

### Using Onboarding Data for Personalization

**1. Adapt Home Feed**
```dart
final onboarding = context.read<OnboardingProvider>().data;
// Filter courses based on preferredCategories
final courses = allCourses
    .where((c) => onboarding.preferredCategories.contains(c.category))
    .toList();
```

**2. Set Daily Reminder**
```dart
// Use dailyGoalMinutes in notification scheduling
scheduleDaily Reminder(
  duration: onboarding.data.dailyGoalMinutes ?? 10,
);
```

**3. Adapt Content Tone**
```dart
// Adjust app tone based on learningEmotion
if (onboarding.data.learningEmotion == "Exciting") {
  // Show motivational content
} else if (onboarding.data.learningEmotion == "Stressful") {
  // Show calming, supportive content
}
```

**4. Learning Style Filtering**
```dart
final style = onboarding.data.learningStyle;
switch (style) {
  case 'quick_bites':
    return shortLessons;  // < 5 min
  case 'deep_dives':
    return longLessons;   // Detailed
  case 'challenges':
    return quizzes;       // Only quizzes
  case 'mixed':
    return allContent;    // Mixed
}
```

## 🔧 Troubleshooting

### Onboarding Shows Every Time
- Check that `onboarding_completed` is saved to Firebase
- Verify local SharedPreferences is working
- Check Firestore rules allow write to `users/{uid}`

### Data Not Persisting
- Enable Firestore database
- Check Firebase rules:
```firestore
match /users/{uid} {
  allow write: if request.auth.uid == uid;
}
```

### Theme Issues
- Ensure `AppThemeProvider` is in MultiProvider context
- Check if dark mode is properly detected

### Animations Not Smooth
- Increase `vsync` animation duration
- Reduce number of confetti pieces in step 8
- Check device performance (lower-end devices)

## 📊 Analytics Integration

To track onboarding completion:

```dart
// In onboarding_provider.dart -> saveToFirebase()
FirebaseAnalytics.instance.logEvent(
  name: 'onboarding_completed',
  parameters: {
    'user_id': user.uid,
    'categories': data.preferredCategories.length,
    'learning_style': data.learningStyle,
  },
);
```

## 🔐 Privacy & GDPR

- Onboarding data is encrypted in transit (Firebase SSL)
- User can delete onboarding data via Settings
- No third-party tracking
- All data stored in EU/compliant regions

## 🎓 Best Practices

1. **Keep it short** - Avg completion time: <1 min
2. **Show progress** - Progress bar visible from step 2
3. **Allow back** - Users can review previous answers
4. **Optional fields** - Name can be skipped (uses "Friend")
5. **Celebration** - Confetti reinforces completion
6. **Personalization** - Use data immediately after completion

## 📝 Future Enhancements

- [ ] A/B testing for different flow variants
- [ ] Onboarding re-engagement (optional refresh)
- [ ] Multi-language support
- [ ] Video tutorials in steps
- [ ] Social sharing on completion
- [ ] Accessibility improvements (screen reader optimization)

## 🤝 Contributing

To add new steps or modify the flow:

1. Create new step file in `Onboarding/`
2. Follow the same animation pattern as other steps
3. Add to `OnboardingConstants` if adding new data
4. Update `OnboardingScreen._buildStep()` switch statement
5. Test on multiple screen sizes
6. Verify Firebase persistence works

---

**Last Updated**: May 2026  
**Maintainer**: EmoLearn Development Team
