import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'emotion_detection_service.dart';

class EmotionService {
  static final EmotionDetectionService _detector =
      EmotionDetectionService.instance;
  static void startSession({
    required String sessionId,
    required String questionId,
    required String trigger,
    String? userId,
  }) {
    final user = FirebaseAuth.instance.currentUser;
    final resolvedUserId = (userId ?? user?.uid ?? '').trim();
    final resolvedSessionId = sessionId.trim();
    final resolvedQuestionId = questionId.trim();
    if (resolvedUserId.isEmpty ||
        resolvedSessionId.isEmpty ||
        resolvedQuestionId.isEmpty) {
      return;
    }

    _detector.startSession(
      userId: resolvedUserId,
      sessionId: resolvedSessionId,
      questionId: resolvedQuestionId,
      trigger: trigger,
    );
  }

  static Future<bool> stopRecording() async {
    try {
      await _detector.stopCurrentSession();
      return true;
    } catch (_) {
      return false;
    }
  }

  static Stream<String> get events => _detector.logs;
}
