import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_config.dart';

class CourseSummaryConcept {
  final String term;
  final String definition;

  const CourseSummaryConcept({required this.term, required this.definition});

  factory CourseSummaryConcept.fromJson(Map<String, dynamic> json) {
    return CourseSummaryConcept(
      term: (json['term'] ?? '').toString(),
      definition: (json['definition'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'term': term, 'definition': definition};
}

class CourseSummaryFormula {
  final String label;
  final String value;

  const CourseSummaryFormula({required this.label, required this.value});

  factory CourseSummaryFormula.fromJson(Map<String, dynamic> json) {
    return CourseSummaryFormula(
      label: (json['label'] ?? '').toString(),
      value: (json['value'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
}

class CourseSummaryCheatsheet {
  final List<CourseSummaryConcept> keyConcepts;
  final List<String> mustKnowRules;
  final List<String> quickTips;
  final List<CourseSummaryFormula> keyFormulaOrSyntax;
  final String takeaway;

  const CourseSummaryCheatsheet({
    required this.keyConcepts,
    required this.mustKnowRules,
    required this.quickTips,
    required this.keyFormulaOrSyntax,
    required this.takeaway,
  });

  factory CourseSummaryCheatsheet.fromJson(Map<String, dynamic> json) {
    return CourseSummaryCheatsheet(
      keyConcepts: (json['key_concepts'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                CourseSummaryConcept.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      mustKnowRules: (json['must_know_rules'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      quickTips: (json['quick_tips'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      keyFormulaOrSyntax: (json['key_formula_or_syntax'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                CourseSummaryFormula.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      takeaway: (json['takeaway'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'key_concepts': keyConcepts.map((item) => item.toJson()).toList(),
    'must_know_rules': mustKnowRules,
    'quick_tips': quickTips,
    'key_formula_or_syntax': keyFormulaOrSyntax
        .map((item) => item.toJson())
        .toList(),
    'takeaway': takeaway,
  };
}

class CourseSummaryData {
  final String courseId;
  final String title;
  final String emoji;
  final DateTime generatedAt;
  final CourseSummaryCheatsheet cheatsheet;
  final String difficultyColor;
  final int estimatedReadTimeSeconds;
  final List<String> sectionsCovered;

  const CourseSummaryData({
    required this.courseId,
    required this.title,
    required this.emoji,
    required this.generatedAt,
    required this.cheatsheet,
    required this.difficultyColor,
    required this.estimatedReadTimeSeconds,
    required this.sectionsCovered,
  });

  factory CourseSummaryData.fromJson(Map<String, dynamic> json) {
    return CourseSummaryData(
      courseId: (json['courseId'] ?? json['course_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      emoji: (json['emoji'] ?? '📚').toString(),
      generatedAt:
          DateTime.tryParse((json['generated_at'] ?? '').toString()) ??
          DateTime.now(),
      cheatsheet: CourseSummaryCheatsheet.fromJson(
        Map<String, dynamic>.from(json['cheatsheet'] as Map? ?? const {}),
      ),
      difficultyColor: (json['difficulty_color'] ?? 'yellow').toString(),
      estimatedReadTimeSeconds:
          int.tryParse((json['estimated_read_time_seconds'] ?? 0).toString()) ??
          0,
      sectionsCovered: (json['sections_covered'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'courseId': courseId,
    'title': title,
    'emoji': emoji,
    'generated_at': generatedAt.toUtc().toIso8601String(),
    'cheatsheet': cheatsheet.toJson(),
    'difficulty_color': difficultyColor,
    'estimated_read_time_seconds': estimatedReadTimeSeconds,
    'sections_covered': sectionsCovered,
  };
}

class CourseSummaryException implements Exception {
  final String message;

  const CourseSummaryException(this.message);

  @override
  String toString() => message;
}

class CourseSummaryService {
  CourseSummaryService._();

  static final CourseSummaryService instance = CourseSummaryService._();
  static const Duration _summaryTimeout = Duration(minutes: 1);

  final Map<String, CourseSummaryData> _cache = {};
  final Map<String, Future<CourseSummaryData>> _inFlight = {};

  CourseSummaryData? getCachedSummary(String courseId) => _cache[courseId];

  bool hasCachedSummary(String courseId) => _cache.containsKey(courseId);

  Future<CourseSummaryData> fetchSummary({
    required String courseId,
    required String userId,
    String language = 'en',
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

    final future = _fetchSummary(
      courseId: courseId,
      userId: userId,
      language: language,
      forceRegenerate: forceRegenerate,
    );
    _inFlight[courseId] = future;
    return future.whenComplete(() => _inFlight.remove(courseId));
  }

  Future<CourseSummaryData> _fetchSummary({
    required String courseId,
    required String userId,
    required String language,
    required bool forceRegenerate,
  }) async {
    final uri = Uri.parse(
      '${BackendConfig.baseUrl}/api/courses/$courseId/summary',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'courseId': courseId,
            'userId': userId,
            'language': language,
            'forceRegenerate': forceRegenerate,
          }),
        )
        .timeout(_summaryTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CourseSummaryException(_extractMessage(response.body));
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const CourseSummaryException('Invalid summary response.');
    }

    final summary = CourseSummaryData.fromJson(decoded);
    _cache[courseId] = summary;
    return summary;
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
    return 'Could not generate summary.';
  }
}
