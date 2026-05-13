import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_config.dart';

class SessionQuestionTimeoutException implements Exception {
  final String message;

  const SessionQuestionTimeoutException(this.message);

  @override
  String toString() => message;
}

class SessionQuestionService {
  static const Duration _requestTimeout = Duration(seconds: 10);

  SessionQuestionService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  Uri _sessionNextUri({
    required String userId,
    required String sessionId,
    String? documentId,
    String? quizId,
  }) {
    return Uri.parse('${BackendConfig.baseUrl}/session/next').replace(
      queryParameters: {
        'user_id': userId,
        'session_id': sessionId,
        if (documentId != null && documentId.isNotEmpty)
          'document_id': documentId,
        if (quizId != null && quizId.isNotEmpty) 'quiz_id': quizId,
      },
    );
  }

  Future<Map<String, dynamic>> fetchNextQuestionWithRetry({
    required String userId,
    required String sessionId,
    String? documentId,
    String? quizId,
    Duration timeout = const Duration(minutes: 1),
    Duration pollInterval = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    Object? lastError;

    while (true) {
      try {
        final response = await _client
            .get(
              _sessionNextUri(
                userId: userId,
                sessionId: sessionId,
                documentId: documentId,
                quizId: quizId,
              ),
              headers: const {'Accept': 'application/json'},
            )
            .timeout(_requestTimeout);

        if (response.statusCode >= 200 && response.statusCode < 300) {
          final parsed = _parseQuestionPayload(response.body);
          if (parsed != null) {
            return parsed;
          }
        } else {
          lastError = 'HTTP ${response.statusCode}: ${response.body}';
        }
      } catch (e) {
        lastError = e;
      }

      if (DateTime.now().isAfter(deadline)) {
        throw SessionQuestionTimeoutException(
          'No question available after waiting 1 minute for session $sessionId. '
          'Last error: ${lastError ?? 'empty queue'}',
        );
      }

      final remaining = deadline.difference(DateTime.now());
      await Future.delayed(remaining < pollInterval ? remaining : pollInterval);
    }
  }

  Map<String, dynamic>? _parseQuestionPayload(String body) {
    final dynamic decoded = jsonDecode(body);

    if (decoded is Map<String, dynamic>) {
      if (_looksLikeQuestionPayload(decoded)) {
        return decoded;
      }

      final nestedQuestion = decoded['question'];
      if (nestedQuestion is Map<String, dynamic> && nestedQuestion.isNotEmpty) {
        return decoded;
      }

      final nestedCurrent = decoded['current_question'];
      if (nestedCurrent is Map<String, dynamic> && nestedCurrent.isNotEmpty) {
        return decoded;
      }
    }

    if (decoded is List && decoded.isNotEmpty) {
      return {'questions': decoded};
    }

    return null;
  }

  bool _looksLikeQuestionPayload(Map<String, dynamic> payload) {
    final question = payload['question'];
    if (question is Map && question.isNotEmpty) {
      return true;
    }

    final questions = payload['questions'];
    if (questions is List && questions.isNotEmpty) {
      return true;
    }

    final currentQuestion = payload['current_question'];
    if (currentQuestion is Map && currentQuestion.isNotEmpty) {
      return true;
    }

    return false;
  }
}
