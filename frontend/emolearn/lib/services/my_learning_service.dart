import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;

import 'backend_config.dart';

class MyLearningService {
  MyLearningService._();

  static final MyLearningService instance = MyLearningService._();
  static const Duration _backendTimeout = Duration(seconds: 8);
  static const Duration _firestoreTimeout = Duration(seconds: 6);

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance.collection('my_learning');

  Uri _uri(String path) => Uri.parse('${BackendConfig.baseUrl}$path');

  Future<void> _post(String path, Map<String, dynamic> body) async {
    final response = await http
        .post(
          _uri(path),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(_backendTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Learning progress request failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  Map<String, dynamic> _payload({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
    Map<String, dynamic> extra = const {},
  }) {
    return {
      'userId': userId,
      'courseId': courseId,
      if (courseData != null) 'courseData': courseData,
      ...extra,
    };
  }

  Future<void> ensureCourseTracked({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    await markModuleStarted(
      userId: userId,
      courseId: courseId,
      module: 'quiz',
      courseData: courseData,
    );
  }

  Future<void> markModuleStarted({
    required String userId,
    required String courseId,
    required String module,
    Map<String, dynamic>? courseData,
  }) async {
    await _post(
      '/learning/progress/start',
      _payload(
        userId: userId,
        courseId: courseId,
        courseData: courseData,
        extra: {'module': module},
      ),
    );
  }

  Future<void> recordQuizAnswer({
    required String userId,
    required String courseId,
    required bool isCorrect,
    Map<String, dynamic>? courseData,
  }) async {}

  Future<void> finalizeQuizSession({
    required String userId,
    required String courseId,
    required int answeredQuestions,
    Map<String, dynamic>? courseData,
  }) async {}

  Future<void> recordFlashcardSwipe({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    await _post(
      '/learning/progress/flashcards/swipe',
      _payload(userId: userId, courseId: courseId, courseData: courseData),
    );
  }

  Future<void> finalizeFlashcardSession({
    required String userId,
    required String courseId,
    required int cardsSeenInSession,
    required int totalCardsInDeck,
    Map<String, dynamic>? courseData,
  }) async {
    await _post(
      '/learning/progress/flashcards/session',
      _payload(
        userId: userId,
        courseId: courseId,
        courseData: courseData,
        extra: {
          'cardsSeenInSession': cardsSeenInSession,
          'totalCardsInDeck': totalCardsInDeck,
        },
      ),
    );
  }

  Future<void> recordSummaryOpened({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    await _post(
      '/learning/progress/summary/opened',
      _payload(userId: userId, courseId: courseId, courseData: courseData),
    );
  }

  Future<void> recordSummaryElapsed({
    required String userId,
    required String courseId,
    required int elapsedSeconds,
    Map<String, dynamic>? courseData,
  }) async {
    await _post(
      '/learning/progress/summary/elapsed',
      _payload(
        userId: userId,
        courseId: courseId,
        courseData: courseData,
        extra: {'elapsedSeconds': elapsedSeconds},
      ),
    );
  }

  Future<void> deleteCourse({
    required String userId,
    required String courseId,
  }) async {
    final response = await http
        .delete(
          _uri('/learning/progress/$userId/$courseId'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(_backendTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Learning progress delete failed (${response.statusCode}): ${response.body}',
      );
    }
  }

  Future<List<Map<String, dynamic>>> fetchUserCourses(String userId) async {
    final response = await http
        .get(
          _uri('/learning/progress/$userId'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(_backendTimeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Learning progress list failed (${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return const [];

    final courses = decoded['courses'];
    if (courses is! List) return const [];

    return courses
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchUserCourses(String userId) {
    return _collection
        .where('userId', isEqualTo: userId)
        .orderBy('last_accessed_at', descending: true)
        .snapshots()
        .timeout(_firestoreTimeout);
  }
}
