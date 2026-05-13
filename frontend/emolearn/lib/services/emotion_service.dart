import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'emotion_detection_service.dart';

class EmotionService {
  static final EmotionDetectionService _detector =
      EmotionDetectionService.instance;
  static String? _pendingSessionId;
  static String? _pendingUserId;

  static void configureSession({required String sessionId, String? userId}) {
    _pendingSessionId = sessionId;
    _pendingUserId = userId;
  }

  static Future<bool> startRecording() async {
    if (_detector.isSessionRunning) {
      return false;
    }

    final user = FirebaseAuth.instance.currentUser;
    final userId = (_pendingUserId ?? user?.uid ?? '').trim();
    final sessionId = (_pendingSessionId ?? '').trim();

    if (userId.isEmpty || sessionId.isEmpty) {
      return false;
    }

    unawaited(
      _detector.captureAndSendResult(userId: userId, sessionId: sessionId),
    );
    return true;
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
