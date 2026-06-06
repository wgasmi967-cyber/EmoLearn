// Onboarding user profile data model
class OnboardingData {
  String? name;
  String? learningEmotion;
  List<String> preferredCategories;
  String? learningStyle;
  List<String> focusKeywords;
  int? dailyGoalMinutes;
  bool notificationsEnabled;
  bool onboardingCompleted;
  DateTime? completedAt;

  OnboardingData({
    this.name,
    this.learningEmotion,
    this.preferredCategories = const [],
    this.learningStyle,
    this.focusKeywords = const [],
    this.dailyGoalMinutes = 10,
    this.notificationsEnabled = true,
    this.onboardingCompleted = false,
    this.completedAt,
  });

  // Convert to JSON for Firebase storage
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'learning_emotion': learningEmotion,
      'preferred_categories': preferredCategories,
      'learning_style': learningStyle,
      'focus_keywords': focusKeywords,
      'daily_goal_minutes': dailyGoalMinutes,
      'notifications_enabled': notificationsEnabled,
      'onboarding_completed': onboardingCompleted,
      'completed_at': completedAt?.toIso8601String(),
    };
  }

  // Create from JSON
  factory OnboardingData.fromJson(Map<String, dynamic> json) {
    return OnboardingData(
      name: json['name'],
      learningEmotion: json['learning_emotion'],
      preferredCategories: List<String>.from(
        json['preferred_categories'] ?? [],
      ),
      learningStyle: json['learning_style'],
      focusKeywords: List<String>.from(json['focus_keywords'] ?? []),
      dailyGoalMinutes: json['daily_goal_minutes'] ?? 10,
      notificationsEnabled: json['notifications_enabled'] ?? true,
      onboardingCompleted: json['onboarding_completed'] ?? false,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'])
          : null,
    );
  }

  // Copy constructor for immutability patterns
  OnboardingData copyWith({
    String? name,
    String? learningEmotion,
    List<String>? preferredCategories,
    String? learningStyle,
    List<String>? focusKeywords,
    int? dailyGoalMinutes,
    bool? notificationsEnabled,
    bool? onboardingCompleted,
    DateTime? completedAt,
  }) {
    return OnboardingData(
      name: name ?? this.name,
      learningEmotion: learningEmotion ?? this.learningEmotion,
      preferredCategories: preferredCategories ?? this.preferredCategories,
      learningStyle: learningStyle ?? this.learningStyle,
      focusKeywords: focusKeywords ?? this.focusKeywords,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      completedAt: completedAt ?? this.completedAt,
    );
  }
}

// Constants for onboarding UI
class OnboardingConstants {
  static const List<String> emotions = ['😴', '😰', '😐', '😊', '🤩'];
  static const List<String> emotionLabels = [
    'Boring',
    'Stressful',
    'Meh',
    'Fun',
    'Exciting',
  ];

  static const List<String> categories = [
    '🔬',
    '🎨',
    '💻',
    '📖',
    '🎵',
    '🧠',
    '💰',
    '🌍',
  ];
  static const List<String> categoryLabels = [
    'Science',
    'Art',
    'Tech',
    'Language',
    'Music',
    'Psychology',
    'Finance',
    'Culture',
  ];

  static const List<String> learningStyles = [
    '⚡ Quick Bites',
    '📚 Deep Dives',
    '🎮 Challenges',
    '🔀 Mixed',
  ];
  static const List<String> learningStyleValues = [
    'quick_bites',
    'deep_dives',
    'challenges',
    'mixed',
  ];
  static const List<String> learningStyleDescriptions = [
    'Short lessons under 5 min',
    'Detailed long-form content',
    'Assignments and games only',
    'Surprise me!',
  ];

  static const List<String> keywords = [
    'Focus',
    'Confidence',
    'Creativity',
    'Discipline',
    'Growth',
    'Memory',
    'Motivation',
    'Calm',
    'Problem Solving',
    'Empathy',
    'Leadership',
    'Mindfulness',
    'Curiosity',
    'Resilience',
    'Communication',
    'Passion',
    'Innovation',
    'Persistence',
    'Wisdom',
    'Balance',
  ];

  static const List<int> dailyGoals = [5, 10, 20, 30];
}
