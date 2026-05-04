import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../Assignment/Card.dart';
import '../Assignment/Correct.dart';
import '../Assignment/incorrect.dart';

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
  late Map<String, dynamic> _currentQuestion;
  int _questionKeyVersion = 0;
  bool _isSubmitting = false;
  DateTime _questionShownAt = DateTime.now();
  DateTime? _firstInteractionAt;
  bool _hintUsed = false;

  String get _backendBaseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      return 'http://10.208.194.116:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  @override
  void initState() {
    super.initState();
    _currentQuestion = _extractCurrentQuestion(widget.questionData);
    _questionShownAt = DateTime.now();
    _firstInteractionAt = null;
    _hintUsed = false;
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

      final ferVector = {
        'nb_frames': 0,
        'frustrated': 0.0,
        'happy': 0.0,
        'neutral': 0.0,
      };

      // Step 1: Log the submission using /affect/log/action
      final actionResponse = await http.post(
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
      );

      if (!mounted) return;

      if (actionResponse.statusCode != 200 &&
          actionResponse.statusCode != 201) {
        _showError(_extractErrorMessage(actionResponse.body));
        // We still try to get the next question even if logging fails?
        // Usually yes, to not block the user.
      }

      // Step 2: Fetch next question using /session/next
      final nextResponse = await http.get(
        Uri.parse(
          '$_backendBaseUrl/session/next?user_id=$userId&session_id=$sessionId&document_id=${courseId ?? ''}&quiz_id=${quizId ?? ''}',
        ),
        headers: {'Content-Type': 'application/json'},
      );

      if (!mounted) return;

      if (nextResponse.statusCode == 200) {
        final nextQuestionData = _safeParseJson(nextResponse.body, {});

        if (nextQuestionData.isEmpty) {
          // Quiz completed
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Quiz completed!')));
            Navigator.pop(context);
          }
          return;
        }

        // Replace the current question with the next one so CardWidget remounts cleanly.
        setState(() {
          _currentQuestion = _extractCurrentQuestion(nextQuestionData);
          _questionKeyVersion += 1;
          _questionShownAt = DateTime.now();
          _firstInteractionAt = null;
          _hintUsed = false;
        });
      } else {
        _showError(_extractErrorMessage(nextResponse.body));
      }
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
      builder: (context) {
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
              const Text(
                'Hint',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                hintText.isNotEmpty
                    ? hintText
                    : 'No hint available for this question.',
                style: const TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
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

  @override
  Widget build(BuildContext context) {
    return CardWidget(
      key: ValueKey(_questionKeyVersion),
      quiz: {
        'questions': [_currentQuestion],
      },
      onHintPressed: _handleHintPressed,
      onFirstInteraction: _handleFirstInteraction,
      submit: _isSubmitting ? null : _handleSubmit,
    );
  }
}
