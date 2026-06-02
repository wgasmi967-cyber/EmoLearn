import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:emolearn/services/backend_config.dart';
import 'package:emolearn/services/dashboard_api_service.dart';
import 'package:provider/provider.dart';

import '../../providers/gamification_provider.dart';
import '../Assignment/Card.dart';
import '../Assignment/Correct.dart';
import '../Assignment/incorrect.dart';
import 'package:emolearn/services/session_question_service.dart';

import 'package:emolearn/services/emotion_detection_service.dart';
import 'package:emolearn/services/notification_popup_service.dart';

class QuizScreen extends StatefulWidget {
  final Map<String, dynamic> sessionData;
  final Map<String, dynamic> questionData;

  const QuizScreen({
    super.key,
    required this.sessionData,
    required this.questionData,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const Duration _actionLogTimeout = Duration(seconds: 10);
  static const Duration _sessionEndTimeout = Duration(seconds: 10);
  static const int _maxQuestionsPerSession = 20;

  late Map<String, dynamic> _currentQuestion;
  int _questionKeyVersion = 0;
  int _answeredQuestionCount = 0;
  bool _isSubmitting = false;
  bool _sessionEndRequested = false;
  DateTime _questionShownAt = DateTime.now();
  DateTime? _firstInteractionAt;
  bool _hintUsed = false;
  String? _hint2Text;
  bool _hint2Unlocked = false;
  bool _hint2Loading = false;
  int _hintDisplayIndex = 1;
  final SessionQuestionService _questionService = SessionQuestionService();
  final DashboardApiService _dashboardApi = DashboardApiService();

  String get _backendBaseUrl => BackendConfig.baseUrl;

  @override
  void initState() {
    super.initState();
    _currentQuestion = _extractCurrentQuestion(widget.questionData);
    _questionShownAt = DateTime.now();
    _firstInteractionAt = null;
    _hintUsed = false;
    _hint2Text = null;
    _hint2Unlocked = false;
    _hint2Loading = false;
    _hintDisplayIndex = 1;
  }

  Map<String, dynamic> _extractCurrentQuestion(dynamic payload) {
    if (payload is Map<String, dynamic>) {
      final nestedQuestion = payload['question'];
      if (nestedQuestion is Map<String, dynamic>) {
        return _normalizeQuestion({
          ...Map<String, dynamic>.from(nestedQuestion),
          'hint': payload['hint'] ?? nestedQuestion['hint'],
          'encouragement': payload['encouragement'],
          'current_difficulty': payload['current_difficulty'],
          'course_title': payload['course_title'],
          'course_description': payload['course_description'],
          'course_details': payload['course_details'],
          'starter_question_count': payload['starter_question_count'],
          'question_order': payload['question_order'],
          'is_last_question': payload['is_last_question'],
        });
      }

      final nestedQuiz = payload['quiz'];
      if (nestedQuiz is Map<String, dynamic>) {
        return _extractCurrentQuestion(nestedQuiz);
      }

      final nestedCurrent = payload['current_question'];
      if (nestedCurrent is Map<String, dynamic>) {
        return _normalizeQuestion(nestedCurrent);
      }

      final questions = payload['questions'];
      if (questions is List && questions.isNotEmpty) {
        final first = questions.first;
        if (first is Map<String, dynamic>) {
          return _normalizeQuestion(first);
        }
        if (first is Map) {
          return _normalizeQuestion(Map<String, dynamic>.from(first));
        }
      }

      return _normalizeQuestion(payload);
    }

    if (payload is List && payload.isNotEmpty) {
      final first = payload.first;
      if (first is Map<String, dynamic>) {
        return _normalizeQuestion(first);
      }
      if (first is Map) {
        return _normalizeQuestion(Map<String, dynamic>.from(first));
      }
    }

    return _normalizeQuestion({});
  }

  Map<String, dynamic> _normalizeQuestion(Map<String, dynamic> question) {
    dynamic extract(dynamic value) {
      if (value is Map) {
        for (final key in const [
          'question',
          'text',
          'value',
          'label',
          'answer',
          'title',
          'options',
          'choices',
        ]) {
          final nested = value[key];
          if (nested != null) {
            return nested;
          }
        }
      }
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
          try {
            return jsonDecode(trimmed);
          } catch (_) {}
        }
      }
      return value;
    }

    List<dynamic> normalizeOptions(dynamic value) {
      if (value == null) return const [];
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
          try {
            final decoded = jsonDecode(trimmed);
            if (decoded is List) {
              return decoded.map((item) => extract(item)).toList();
            }
          } catch (_) {}
        }
        return value
            .split(RegExp(r'\r?\n|,'))
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }
      if (value is Map) {
        for (final key in const [
          'options',
          'choices',
          'answers',
          'answer_options',
          'possible_answers',
        ]) {
          final nested = value[key];
          if (nested != null) {
            return normalizeOptions(nested);
          }
        }
        return const [];
      }
      if (value is! List) return const [];
      return value.map((item) => extract(item)).toList();
    }

    String normalizeType(dynamic value) {
      final rawType = extract(value) ?? 'radio';
      final normalizedType = rawType.toString().trim().toLowerCase();
      switch (normalizedType) {
        case 'multiplechoice':
        case 'multi_choice':
        case 'multi-choice':
          return 'multiple_choice';
        case 'true_false':
        case 'true-false':
        case 'boolean':
          return 'truefalse';
        case 'fill_blank':
        case 'fill-blank':
        case 'blank':
        case 'open_ended':
        case 'open-ended':
          return 'prompt';
        default:
          return normalizedType.isEmpty ? 'radio' : normalizedType;
      }
    }

    return {
      'question': extract(question['question']) ?? '',
      'options': normalizeOptions(question['options']),
      'type': normalizeType(question['type']),
      'correct_answer': extract(
        question['correct_answer'] ?? question['answer'],
      ),
      'explanation': extract(question['explanation']) ?? '',
      'hint': extract(question['hint']) ?? '',
      'question_id': extract(question['question_id']) ?? '',
      'is_last_question': question['is_last_question'] == true,
    };
  }

  Future<void> _handleSubmit(Map<String, dynamic> answerData) async {
    if (_isSubmitting) return;

    final isCorrect = answerData['isCorrect'] == true;

    if (isCorrect) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            CorrectPopup(onContinue: () => _proceedToNextQuestion(answerData)),
      );
    } else {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            IncorrectPopup(onSkip: () => _proceedToNextQuestion(answerData)),
      );
    }
  }

  Future<void> _proceedToNextQuestion(Map<String, dynamic> answerData) async {
    final userId = widget.sessionData['user_id'] as String?;
    final sessionId = widget.sessionData['session_id'] as String?;
    final courseId = widget.sessionData['course_id'] as String?;
    final quizId = widget.sessionData['quiz_id'] as String?;

    if (userId == null || sessionId == null) {
      _showError('Session data is invalid.');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final endTime = DateTime.now();
      final questionId = _currentQuestion['question_id']?.toString() ?? '';
      final questionStartTime = _questionShownAt.toIso8601String();
      final questionEndTime = endTime.toIso8601String();

      // ms_first_response: first interaction or end time if no interaction
      final responseTimeMs = _firstInteractionAt != null
          ? _firstInteractionAt!.difference(_questionShownAt).inMilliseconds
          : endTime.difference(_questionShownAt).inMilliseconds;

      // Stop recording and get the final result
      final lastEmotion = await EmotionDetectionService.instance
          .stopAndGetResult();

      final ferVector = {
        'nb_frames': lastEmotion?.framesWithFace ?? 0,
        'frustrated': lastEmotion?.vector['frustrated'] ?? 0.0,
        'happy': lastEmotion?.vector['happy'] ?? 0.0,
        'neutral': lastEmotion?.vector['neutral'] ?? 0.0,
      };

      // Step 1: Log the submission using /affect/log/action
      final actionResponse = await http
          .post(
            Uri.parse('$_backendBaseUrl/affect/log/action'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user_id': userId,
              'question_id': questionId,
              'correct': answerData['isCorrect'] == true ? 1 : 0,
              'hint_count': _hintUsed ? 1 : 0,
              'attempt_count': 0,
              'start_time': questionStartTime,
              'end_time': questionEndTime,
              'ms_first_response': responseTimeMs,
              'fer_vector': ferVector,
            }),
          )
          .timeout(_actionLogTimeout);

      if (!mounted) return;

      if (actionResponse.statusCode != 200 &&
          actionResponse.statusCode != 201) {
        _showError(_extractErrorMessage(actionResponse.body));
        // We still try to get the next question even if logging fails?
        // Usually yes, to not block the user.
      } else {
        _showBadgePopupsFromResponse(actionResponse.body);
      }

      _answeredQuestionCount += 1;

      if (_answeredQuestionCount >= _maxQuestionsPerSession) {
        await _endSessionAndExit(
          userId: userId,
          sessionId: sessionId,
          reason: 'Question limit reached ($_maxQuestionsPerSession).',
        );
        return;
      }

      // Step 2: Wait for /session/next to return next question.
      try {
        final nextQuestionData = await _questionService
            .fetchNextQuestionWithRetry(
              userId: userId,
              sessionId: sessionId,
              documentId: courseId,
              quizId: quizId,
            );

        if (!mounted) return;

        // Replace the current question with the next one so CardWidget remounts cleanly.
        setState(() {
          _currentQuestion = _extractCurrentQuestion(nextQuestionData);
          _questionKeyVersion += 1;
          _questionShownAt = DateTime.now();
          _firstInteractionAt = null;
          _hintUsed = false;
          _hint2Text = null;
          _hint2Unlocked = false;
          _hint2Loading = false;
          _hintDisplayIndex = 1;
        });
      } on SessionQuestionTimeoutException catch (e) {
        _showError(e.toString());
      } catch (e) {
        _showError('Error fetching next question: $e');
      }
    } on TimeoutException {
      _showError('Backend timeout while logging answer.');
    } catch (e) {
      _showError('Error: $e');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<Map<String, dynamic>?> _endSession({
    required String userId,
    required String sessionId,
  }) async {
    if (_sessionEndRequested) {
      return null;
    }
    _sessionEndRequested = true;

    try {
      final uri = Uri.parse(
        '$_backendBaseUrl/session/end',
      ).replace(queryParameters: {'user_id': userId, 'session_id': sessionId});

      final response = await http.post(uri).timeout(_sessionEndTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return _safeParseJson(response.body, {});
      }

      _showError('Session end failed: ${_extractErrorMessage(response.body)}');
      return null;
    } on TimeoutException {
      _showError('Session end timeout.');
      return null;
    } catch (e) {
      _showError('Session end error: $e');
      return null;
    }
  }

  Future<void> _endSessionAndExit({
    required String userId,
    required String sessionId,
    required String reason,
  }) async {
    final result = await _endSession(userId: userId, sessionId: sessionId);
    if (!mounted) return;

    if (result != null && result.isNotEmpty) {
      final xp = result['xp_earned'] ?? 0;
      _showBadgePopupsFromMap(result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Session completed. +$xp XP. $reason')),
      );
    }

    Navigator.of(context).pop();
  }

  Future<bool> _onWillPop() async {
    final userId = widget.sessionData['user_id'] as String?;
    final sessionId = widget.sessionData['session_id'] as String?;

    if (userId != null && sessionId != null) {
      await _endSession(userId: userId, sessionId: sessionId);
    }

    return true;
  }

  void _handleHintPressed() {
    if (!_hintUsed) {
      setState(() {
        _hintUsed = true;
      });
    }

    final hintText = _currentQuestion['hint']?.toString().trim() ?? '';
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final gamification = context.watch<GamificationProvider>();
            final credits = gamification.state?.extraHintCredits ?? 0;
            final showingHint2 = _hint2Unlocked && _hintDisplayIndex == 2;
            final displayText = showingHint2
                ? (_hint2Text ?? '')
                : (hintText.isNotEmpty
                      ? hintText
                      : 'No hint available for this question.');

            Future<void> unlockHint2() async {
              final userId = widget.sessionData['user_id']?.toString() ?? '';
              final sessionId =
                  widget.sessionData['session_id']?.toString() ?? '';
              final questionId =
                  _currentQuestion['question_id']?.toString() ?? '';
              if (userId.isEmpty || sessionId.isEmpty || questionId.isEmpty) {
                _showError('Session data is invalid.');
                return;
              }
              setState(() => _hint2Loading = true);
              setSheetState(() {});
              try {
                final result = await _dashboardApi.unlockHint(
                  userId: userId,
                  sessionId: sessionId,
                  questionId: questionId,
                );
                if (!mounted) return;
                setState(() {
                  _hint2Text = result['hint_2']?.toString() ?? '';
                  _hint2Unlocked = true;
                  _hintDisplayIndex = 2;
                });
                await gamification.refreshFromBackend();
              } catch (e) {
                if (mounted) _showError(e.toString());
              } finally {
                if (mounted) {
                  setState(() => _hint2Loading = false);
                  setSheetState(() {});
                }
              }
            }

            return Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    showingHint2 ? 'Extra Hint' : 'Hint',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    displayText,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 18),
                  if (_hint2Unlocked)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _hintDisplayIndex = _hintDisplayIndex == 1 ? 2 : 1;
                          });
                          setSheetState(() {});
                        },
                        child: Text(
                          _hintDisplayIndex == 1
                              ? 'Show extra hint'
                              : 'Show first hint',
                        ),
                      ),
                    )
                  else if (credits > 0)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _hint2Loading ? null : unlockHint2,
                        child: _hint2Loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Use 1 credit'),
                      ),
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'No credits — buy in store',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Colors.orange,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: const Text('Close'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _handleFirstInteraction() {
    _firstInteractionAt ??= DateTime.now();
  }

  Map<String, dynamic> _safeParseJson(
    String jsonString,
    Map<String, dynamic> fallback,
  ) {
    try {
      final parsed = jsonDecode(jsonString);
      if (parsed is Map<String, dynamic>) {
        return parsed;
      }
      return fallback;
    } catch (_) {
      return fallback;
    }
  }

  String _extractErrorMessage(String responseBody) {
    try {
      final body = _safeParseJson(responseBody, {});
      final detail = body['detail'] ?? body['error'];
      if (detail != null) {
        return detail.toString();
      }
    } catch (_) {}
    return 'Unknown error occurred';
  }

  void _showBadgePopupsFromResponse(String responseBody) {
    final body = _safeParseJson(responseBody, {});
    _showBadgePopupsFromMap(body);
  }

  void _showBadgePopupsFromMap(Map<String, dynamic> body) {
    final rawBadges = body['new_badges'];
    if (rawBadges is! List || rawBadges.isEmpty) return;
    for (final badge in rawBadges) {
      final badgeName = badge.toString().replaceAll('_', ' ');
      NotificationPopupService.instance.show(
        logo: const Icon(
          Icons.emoji_events_rounded,
          color: Color(0xFFF59E0B),
          size: 30,
        ),
        title: 'Badge unlocked',
        description: badgeName,
        label: 'Reward',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final allowPop = await _onWillPop();
        if (!mounted || !allowPop) return;
        navigator.pop();
      },
      child: CardWidget(
        key: ValueKey(_questionKeyVersion),
        quiz: {
          'questions': [_currentQuestion],
          'user_id': widget.sessionData['user_id'],
          'session_id': widget.sessionData['session_id'],
          'quiz_id': widget.sessionData['quiz_id'],
        },
        onHintPressed: _handleHintPressed,
        onFirstInteraction: _handleFirstInteraction,
        submit: _isSubmitting ? null : _handleSubmit,
      ),
    );
  }
}
