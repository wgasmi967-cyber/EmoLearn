import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_config.dart';

class FlashcardData {
  final int id;
  final String type;
  final String front;
  final String back;
  final String? hint;
  final String difficulty;
  final String emoji;

  const FlashcardData({
    required this.id,
    required this.type,
    required this.front,
    required this.back,
    required this.hint,
    required this.difficulty,
    required this.emoji,
  });

  factory FlashcardData.fromJson(Map<String, dynamic> json) {
    return FlashcardData(
      id: int.tryParse((json['id'] ?? 0).toString()) ?? 0,
      type: (json['type'] ?? 'definition').toString(),
      front: (json['front'] ?? '').toString(),
      back: (json['back'] ?? '').toString(),
      hint: _optionalString(json['hint']),
      difficulty: (json['difficulty'] ?? 'medium').toString(),
      emoji: (json['emoji'] ?? '🃏').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'front': front,
    'back': back,
    'hint': hint,
    'difficulty': difficulty,
    'emoji': emoji,
  };

  static String? _optionalString(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }
}

class FlashcardDeckData {
  final String courseId;
  final String title;
  final DateTime generatedAt;
  final int totalCards;
  final List<FlashcardData> flashcards;
  final int estimatedStudyTimeSeconds;
  final List<String> topicsCovered;
  final String language;
  final String difficulty;

  const FlashcardDeckData({
    required this.courseId,
    required this.title,
    required this.generatedAt,
    required this.totalCards,
    required this.flashcards,
    required this.estimatedStudyTimeSeconds,
    required this.topicsCovered,
    required this.language,
    required this.difficulty,
  });

  factory FlashcardDeckData.fromJson(Map<String, dynamic> json) {
    return FlashcardDeckData(
      courseId: (json['courseId'] ?? json['course_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      generatedAt:
          DateTime.tryParse((json['generated_at'] ?? '').toString()) ??
          DateTime.now(),
      totalCards: int.tryParse((json['total_cards'] ?? 0).toString()) ?? 0,
      flashcards: (json['flashcards'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => FlashcardData.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      estimatedStudyTimeSeconds:
          int.tryParse(
            (json['estimated_study_time_seconds'] ?? 0).toString(),
          ) ??
          0,
      topicsCovered: (json['topics_covered'] as List? ?? const [])
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList(),
      language: (json['language'] ?? 'en').toString(),
      difficulty: (json['difficulty'] ?? 'medium').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'courseId': courseId,
    'title': title,
    'generated_at': generatedAt.toUtc().toIso8601String(),
    'total_cards': totalCards,
    'flashcards': flashcards.map((item) => item.toJson()).toList(),
    'estimated_study_time_seconds': estimatedStudyTimeSeconds,
    'topics_covered': topicsCovered,
    'language': language,
    'difficulty': difficulty,
  };
}

class FlashcardServiceException implements Exception {
  final String message;

  const FlashcardServiceException(this.message);

  @override
  String toString() => message;
}

class FlashcardProgressPayload {
  final List<int> knownCards;
  final List<int> learningCards;
  final bool sessionCompleted;
  final int totalCardsReviewed;
  final int totalCards;

  const FlashcardProgressPayload({
    required this.knownCards,
    required this.learningCards,
    required this.sessionCompleted,
    required this.totalCardsReviewed,
    required this.totalCards,
  });

  Map<String, dynamic> toJson({
    required String courseId,
    required String userId,
  }) {
    return {
      'courseId': courseId,
      'userId': userId,
      'knownCards': knownCards,
      'learningCards': learningCards,
      'sessionCompleted': sessionCompleted,
      'totalCardsReviewed': totalCardsReviewed,
      'totalCards': totalCards,
    };
  }
}

class CourseFlashcardService {
  CourseFlashcardService._();

  static final CourseFlashcardService instance = CourseFlashcardService._();

  static const Duration _flashcardTimeout = Duration(minutes: 2);

  final Map<String, FlashcardDeckData> _cache = {};
  final Map<String, Future<FlashcardDeckData>> _inFlight = {};

  FlashcardDeckData? getCachedDeck(String courseId) => _cache[courseId];

  Future<FlashcardDeckData> fetchFlashcards({
    required String courseId,
    required String userId,
    String language = 'en',
    String difficulty = 'medium',
    bool forceRegenerate = false,
  }) {
    final cached = _cache[courseId];
    if (cached != null && !forceRegenerate) {
      return Future.value(cached);
    }

    final existing = _inFlight[courseId];
    if (existing != null && !forceRegenerate) {
      return existing;
    }

    final future = _fetchFlashcards(
      courseId: courseId,
      userId: userId,
      language: language,
      difficulty: difficulty,
      forceRegenerate: forceRegenerate,
    );
    _inFlight[courseId] = future;
    return future.whenComplete(() => _inFlight.remove(courseId));
  }

  Future<FlashcardDeckData> _fetchFlashcards({
    required String courseId,
    required String userId,
    required String language,
    required String difficulty,
    required bool forceRegenerate,
  }) async {
    final uri = Uri.parse(
      '${BackendConfig.baseUrl}/api/courses/$courseId/flashcards',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'courseId': courseId,
            'userId': userId,
            'language': language,
            'difficulty': difficulty,
            'forceRegenerate': forceRegenerate,
          }),
        )
        .timeout(
          _flashcardTimeout,
          onTimeout: () => throw TimeoutException(
            'Flashcards generation timed out after 2 minutes. Please try again.',
          ),
        );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FlashcardServiceException(_extractMessage(response.body));
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FlashcardServiceException('Invalid flashcard response.');
    }

    final deck = FlashcardDeckData.fromJson(decoded);
    _cache[courseId] = deck;
    return deck;
  }

  Future<Map<String, dynamic>> saveProgress({
    required String courseId,
    required String userId,
    required FlashcardProgressPayload payload,
  }) async {
    final uri = Uri.parse(
      '${BackendConfig.baseUrl}/api/courses/$courseId/flashcards/progress',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(payload.toJson(courseId: courseId, userId: userId)),
        )
        .timeout(const Duration(seconds: 20));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FlashcardServiceException(_extractMessage(response.body));
    }

    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return const {};
  }

  String _extractMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'] ?? decoded['error'];
        if (detail != null) {
          return detail.toString();
        }
      }
    } catch (_) {}
    return 'Could not generate flashcards.';
  }
}
