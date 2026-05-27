import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_config.dart';
import 'course_flashcard_service.dart';
import 'course_summary_service.dart';

class ClassroomPdfFlashcardService {
  ClassroomPdfFlashcardService._();

  static final ClassroomPdfFlashcardService instance =
      ClassroomPdfFlashcardService._();

  static const Duration _timeout = Duration(seconds: 30);

  final Map<String, FlashcardDeckData> _cache = {};
  final Map<String, Future<FlashcardDeckData>> _inFlight = {};

  FlashcardDeckData? getCached(String pdfId) => _cache[pdfId];

  Future<FlashcardDeckData> fetchFlashcards({
    required String classroomId,
    required String pdfId,
    required String userId,
    bool forceRegenerate = false,
    Map<String, dynamic>? courseData,
  }) {
    final cached = _cache[pdfId];
    if (cached != null && !forceRegenerate) {
      return Future.value(cached);
    }

    final existing = _inFlight[pdfId];
    if (existing != null && !forceRegenerate) {
      return existing;
    }

    final future = _fetchFlashcards(
      classroomId: classroomId,
      pdfId: pdfId,
      userId: userId,
      forceRegenerate: forceRegenerate,
      courseData: courseData,
    );
    _inFlight[pdfId] = future;
    return future.whenComplete(() => _inFlight.remove(pdfId));
  }

  Future<FlashcardDeckData> _fetchFlashcards({
    required String classroomId,
    required String pdfId,
    required String userId,
    required bool forceRegenerate,
    Map<String, dynamic>? courseData,
  }) async {
    final uri = Uri.parse(
      '${BackendConfig.baseUrl}/api/classroom/$classroomId/pdf/$pdfId/flashcards/generate',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': userId,
            'force_regenerate': forceRegenerate,
            if (courseData != null) ...{
              'courseTitle': courseData['course_title'] ?? courseData['title'],
              'courseDescription':
                  courseData['course_description'] ?? courseData['description'],
              'courseDetails': courseData['course_details'] ?? const [],
            },
          }),
        )
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response.body));
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid flashcard response.');
    }

    final deck = FlashcardDeckData.fromJson(decoded);
    _cache[pdfId] = deck;
    return deck;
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

class ClassroomPdfSummaryService {
  ClassroomPdfSummaryService._();

  static final ClassroomPdfSummaryService instance =
      ClassroomPdfSummaryService._();

  static const Duration _timeout = Duration(seconds: 30);

  final Map<String, CourseSummaryData> _cache = {};
  final Map<String, Future<CourseSummaryData>> _inFlight = {};

  CourseSummaryData? getCached(String pdfId) => _cache[pdfId];

  Future<CourseSummaryData> fetchSummary({
    required String classroomId,
    required String pdfId,
    required String userId,
    bool forceRegenerate = false,
    Map<String, dynamic>? courseData,
  }) {
    final cached = _cache[pdfId];
    if (cached != null && !forceRegenerate) {
      return Future.value(cached);
    }

    final existing = _inFlight[pdfId];
    if (existing != null && !forceRegenerate) {
      return existing;
    }

    final future = _fetchSummary(
      classroomId: classroomId,
      pdfId: pdfId,
      userId: userId,
      forceRegenerate: forceRegenerate,
      courseData: courseData,
    );
    _inFlight[pdfId] = future;
    return future.whenComplete(() => _inFlight.remove(pdfId));
  }

  Future<CourseSummaryData> _fetchSummary({
    required String classroomId,
    required String pdfId,
    required String userId,
    required bool forceRegenerate,
    Map<String, dynamic>? courseData,
  }) async {
    final uri = Uri.parse(
      '${BackendConfig.baseUrl}/api/classroom/$classroomId/pdf/$pdfId/summary/generate',
    );
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': userId,
            'force_regenerate': forceRegenerate,
            if (courseData != null) ...{
              'courseTitle': courseData['course_title'] ?? courseData['title'],
              'courseDescription':
                  courseData['course_description'] ?? courseData['description'],
              'courseDetails': courseData['course_details'] ?? const [],
            },
          }),
        )
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_extractMessage(response.body));
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid summary response.');
    }

    final summary = CourseSummaryData.fromJson(decoded);
    _cache[pdfId] = summary;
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
