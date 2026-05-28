import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

class MyLearningService {
  MyLearningService._();

  static final MyLearningService instance = MyLearningService._();
  static const Duration _firestoreTimeout = Duration(seconds: 6);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);

  CollectionReference<Map<String, dynamic>> get _collection =>
      FirebaseFirestore.instance.collection('my_learning');

  DocumentReference<Map<String, dynamic>> _docRef(
    String userId,
    String courseId,
  ) {
    return _collection.doc('${userId}_$courseId');
  }

  int _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _stringValue(dynamic value, {String fallback = ''}) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  Map<String, dynamic> _mapValue(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }

  String _firstText(
    Map<String, dynamic> data,
    List<String> keys, {
    String fallback = '',
  }) {
    for (final key in keys) {
      final value = data[key];
      final text = _stringValue(value);
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  Future<Map<String, dynamic>> _resolveCourseMeta({
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    final source = courseData ?? <String, dynamic>{};
    final title = _firstText(source, const [
      'course_title',
      'title',
      'name',
    ], fallback: courseId);
    final thumbnail = _firstText(source, const [
      'course_thumbnail',
      'thumbnail',
      'image_url',
      'image',
      'cover',
      'cover_image',
    ]);
    final category = _firstText(source, const [
      'course_category',
      'category',
      'domain',
      'track',
      'subject',
    ]);
    final sourceDocId = _firstText(source, const [
      'source_doc_id',
      'sourceDocId',
      'docId',
    ], fallback: courseId);

    if (courseData != null && title.isNotEmpty) {
      return {
        'courseTitle': title,
        'courseThumbnail': thumbnail,
        'courseCategory': category,
        'sourceDocId': sourceDocId,
      };
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .doc(courseId)
          .get()
          .timeout(_firestoreTimeout);
      final data = snapshot.data();
      if (data != null) {
        return {
          'courseTitle': _firstText(data, const [
            'course_title',
            'title',
            'name',
          ], fallback: title),
          'courseThumbnail': _firstText(data, const [
            'course_thumbnail',
            'thumbnail',
            'image_url',
            'image',
            'cover',
            'cover_image',
          ], fallback: thumbnail),
          'courseCategory': _firstText(data, const [
            'course_category',
            'category',
            'domain',
            'track',
            'subject',
          ], fallback: category),
          'sourceDocId': _firstText(data, const [
            'source_doc_id',
            'sourceDocId',
            'docId',
          ], fallback: sourceDocId),
        };
      }
    } catch (_) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('courses')
            .doc(courseId)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        final data = snapshot.data();
        if (data != null) {
          return {
            'courseTitle': _firstText(data, const [
              'course_title',
              'title',
              'name',
            ], fallback: title),
            'courseThumbnail': _firstText(data, const [
              'course_thumbnail',
              'thumbnail',
              'image_url',
              'image',
              'cover',
              'cover_image',
            ], fallback: thumbnail),
            'courseCategory': _firstText(data, const [
              'course_category',
              'category',
              'domain',
              'track',
              'subject',
            ], fallback: category),
            'sourceDocId': _firstText(data, const [
              'source_doc_id',
              'sourceDocId',
              'docId',
            ], fallback: sourceDocId),
          };
        }
      } catch (_) {}
    }

    return {
      'courseTitle': title,
      'courseThumbnail': thumbnail,
      'courseCategory': category,
      'sourceDocId': sourceDocId,
    };
  }

  int _quizContribution(int answered) {
    if (answered <= 0) return 0;
    if (answered <= 5) return 11;
    if (answered <= 10) return 22;
    return 33;
  }

  int _flashcardContribution(int seen) {
    if (seen <= 0) return 0;
    if (seen <= 10) return 11;
    if (seen <= 19) return 22;
    return 33;
  }

  int _summaryContribution(int seconds) {
    if (seconds < 60) return 0;
    if (seconds < 120) return 17;
    return 34;
  }

  int _overallProgress(Map<String, dynamic> data) {
    final progress = _mapValue(data['progress']);
    final quiz = _mapValue(progress['quiz']);
    final flashcards = _mapValue(progress['flashcards']);
    final summary = _mapValue(progress['summary']);

    final totalQuestions = _intValue(quiz['total_questions_answered']);
    final totalCardsSeen = _intValue(flashcards['total_cards_seen']);
    final summarySeconds = _intValue(summary['total_time_spent_seconds']);

    final total =
        _quizContribution(totalQuestions) +
        _flashcardContribution(totalCardsSeen) +
        _summaryContribution(summarySeconds);

    return total.clamp(0, 100);
  }

  String _statusFor(Map<String, dynamic> data, int overall) {
    final existingStatus = _stringValue(data['status']);
    if (existingStatus == 'completed' || overall >= 100) return 'completed';
    final progress = _mapValue(data['progress']);
    final quiz = _mapValue(progress['quiz']);
    final flashcards = _mapValue(progress['flashcards']);
    final summary = _mapValue(progress['summary']);
    final hasStarted =
        quiz['started'] == true ||
        flashcards['started'] == true ||
        summary['started'] == true;
    if (overall > 0 || hasStarted) return 'in_progress';
    return 'not_started';
  }

  Map<String, dynamic> _buildBaseRecord({
    required String userId,
    required String courseId,
    required Map<String, dynamic> meta,
    required Map<String, dynamic>? existing,
  }) {
    final now = DateTime.now().toIso8601String();
    final source = existing ?? <String, dynamic>{};
    final progress = _mapValue(source['progress']);
    final quiz = _mapValue(progress['quiz']);
    final flashcards = _mapValue(progress['flashcards']);
    final summary = _mapValue(progress['summary']);

    final merged = <String, dynamic>{
      'id': '${userId}_$courseId',
      'userId': userId,
      'courseId': courseId,
      'courseTitle': meta['courseTitle'] ?? source['courseTitle'] ?? courseId,
      'courseThumbnail':
          meta['courseThumbnail'] ?? source['courseThumbnail'] ?? '',
      'courseCategory':
          meta['courseCategory'] ?? source['courseCategory'] ?? '',
      'source_doc_id':
          meta['sourceDocId'] ?? source['source_doc_id'] ?? courseId,
      'first_accessed_at':
          source['first_accessed_at'] ?? source['firstAccessedAt'] ?? now,
      'last_accessed_at': now,
      'progress': {
        'quiz': {
          'started': quiz['started'] == true,
          'total_questions_answered': _intValue(
            quiz['total_questions_answered'],
          ),
          'total_correct': _intValue(quiz['total_correct']),
          'sessions_completed': _intValue(quiz['sessions_completed']),
          'last_score_percent': _intValue(quiz['last_score_percent']),
        },
        'flashcards': {
          'started': flashcards['started'] == true,
          'total_cards_seen': _intValue(flashcards['total_cards_seen']),
          'sessions_completed': _intValue(flashcards['sessions_completed']),
          'fully_completed_sessions': _intValue(
            flashcards['fully_completed_sessions'],
          ),
        },
        'summary': {
          'started': summary['started'] == true,
          'total_time_spent_seconds': _intValue(
            summary['total_time_spent_seconds'],
          ),
          'times_opened': _intValue(summary['times_opened']),
          'completed': summary['completed'] == true,
        },
      },
    };

    final overall = _overallProgress(merged);
    final status = _statusFor(source, overall);

    merged['overall_progress_percent'] = overall;
    merged['status'] = status;
    return merged;
  }

  Future<void> _upsert({
    required String userId,
    required String courseId,
    required Map<String, dynamic> meta,
    required Map<String, dynamic> Function(Map<String, dynamic>? existing)
    builder,
  }) async {
    final ref = _docRef(userId, courseId);
    await FirebaseFirestore.instance
        .runTransaction((transaction) async {
          final snapshot = await transaction.get(ref);
          final existing = snapshot.data();
          final merged = builder(existing);
          transaction.set(ref, merged, SetOptions(merge: true));
        })
        .timeout(_firestoreTimeout);
  }

  Future<void> ensureCourseTracked({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) => _buildBaseRecord(
        userId: userId,
        courseId: courseId,
        meta: meta,
        existing: existing,
      ),
    );
  }

  Future<void> markModuleStarted({
    required String userId,
    required String courseId,
    required String module,
    Map<String, dynamic>? courseData,
  }) async {
    final trimmed = module.trim().toLowerCase();
    final normalized = trimmed == 'summary'
        ? 'summary'
        : (trimmed == 'flashcard' || trimmed == 'flashcards')
        ? 'flashcards'
        : 'quiz';
    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final moduleProgress = _mapValue(progress[normalized]);
        moduleProgress['started'] = true;
        moduleProgress['started_at'] ??= DateTime.now().toIso8601String();
        progress[normalized] = moduleProgress;
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> recordQuizAnswer({
    required String userId,
    required String courseId,
    required bool isCorrect,
    Map<String, dynamic>? courseData,
  }) async {
    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final quiz = _mapValue(progress['quiz']);

        final totalAnswered = _intValue(quiz['total_questions_answered']) + 1;
        final totalCorrect =
            _intValue(quiz['total_correct']) + (isCorrect ? 1 : 0);
        final sessionsCompleted = _intValue(quiz['sessions_completed']);
        final lastScore = totalAnswered <= 0
            ? 0
            : ((totalCorrect / totalAnswered) * 100).round();

        progress['quiz'] = {
          'total_questions_answered': totalAnswered,
          'total_correct': totalCorrect,
          'sessions_completed': sessionsCompleted,
          'last_score_percent': lastScore,
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> finalizeQuizSession({
    required String userId,
    required String courseId,
    required int answeredQuestions,
    Map<String, dynamic>? courseData,
  }) async {
    if (answeredQuestions <= 0) return;

    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final quiz = _mapValue(progress['quiz']);
        progress['quiz'] = {
          'total_questions_answered': _intValue(
            quiz['total_questions_answered'],
          ),
          'total_correct': _intValue(quiz['total_correct']),
          'sessions_completed': _intValue(quiz['sessions_completed']) + 1,
          'last_score_percent': _intValue(quiz['last_score_percent']),
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> recordFlashcardSwipe({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final flashcards = _mapValue(progress['flashcards']);
        progress['flashcards'] = {
          'total_cards_seen': _intValue(flashcards['total_cards_seen']) + 1,
          'sessions_completed': _intValue(flashcards['sessions_completed']),
          'fully_completed_sessions': _intValue(
            flashcards['fully_completed_sessions'],
          ),
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> finalizeFlashcardSession({
    required String userId,
    required String courseId,
    required int cardsSeenInSession,
    required int totalCardsInDeck,
    Map<String, dynamic>? courseData,
  }) async {
    if (cardsSeenInSession <= 0) return;

    final threshold = totalCardsInDeck <= 0 ? 20 : totalCardsInDeck;
    if (cardsSeenInSession < threshold) return;

    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final flashcards = _mapValue(progress['flashcards']);
        progress['flashcards'] = {
          'total_cards_seen': _intValue(flashcards['total_cards_seen']),
          'sessions_completed': _intValue(flashcards['sessions_completed']) + 1,
          'fully_completed_sessions':
              _intValue(flashcards['fully_completed_sessions']) + 1,
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> recordSummaryOpened({
    required String userId,
    required String courseId,
    Map<String, dynamic>? courseData,
  }) async {
    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final summary = _mapValue(progress['summary']);
        progress['summary'] = {
          'total_time_spent_seconds': _intValue(
            summary['total_time_spent_seconds'],
          ),
          'times_opened': _intValue(summary['times_opened']) + 1,
          'completed': summary['completed'] == true,
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> recordSummaryElapsed({
    required String userId,
    required String courseId,
    required int elapsedSeconds,
    Map<String, dynamic>? courseData,
  }) async {
    if (elapsedSeconds <= 0) return;

    final meta = await _resolveCourseMeta(
      courseId: courseId,
      courseData: courseData,
    );

    await _upsert(
      userId: userId,
      courseId: courseId,
      meta: meta,
      builder: (existing) {
        final merged = _buildBaseRecord(
          userId: userId,
          courseId: courseId,
          meta: meta,
          existing: existing,
        );
        final progress = _mapValue(merged['progress']);
        final summary = _mapValue(progress['summary']);
        final totalSeconds =
            _intValue(summary['total_time_spent_seconds']) + elapsedSeconds;
        progress['summary'] = {
          'total_time_spent_seconds': totalSeconds,
          'times_opened': _intValue(summary['times_opened']),
          'completed': totalSeconds >= 120 || summary['completed'] == true,
        };
        merged['progress'] = progress;
        final overall = _overallProgress(merged);
        merged['overall_progress_percent'] = overall;
        merged['status'] = _statusFor(merged, overall);
        return merged;
      },
    );
  }

  Future<void> deleteCourse({
    required String userId,
    required String courseId,
  }) async {
    await _docRef(userId, courseId).delete().timeout(_firestoreTimeout);
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchUserCourses(String userId) {
    return _collection
        .where('userId', isEqualTo: userId)
        .orderBy('last_accessed_at', descending: true)
        .snapshots()
        .timeout(_firestoreTimeout);
  }
}
