import 'package:flutter/material.dart' hide Radio;
import 'package:provider/provider.dart';
import 'package:emolearn/services/emotion_service.dart';
import 'dart:async';
import '../Component/Component.dart';
import 'MultiChoice.dart';
import 'dart:convert';
import 'TrueFalse.dart';
import 'Radio.dart';
import 'Prompt.dart';
import 'Correct.dart';
import 'incorrect.dart';
import 'EmotionStateWidget.dart';

class CardWidget extends StatefulWidget {
  final Function(Map<String, dynamic> answerData)? submit;
  final VoidCallback? onHintPressed;
  final VoidCallback? onFirstInteraction;
  final Map<String, dynamic> quiz;

  const CardWidget({
    super.key,
    this.submit,
    this.onHintPressed,
    this.onFirstInteraction,
    required this.quiz,
  });

  @override
  State<CardWidget> createState() => _CardWidgetState();
}

class _CardWidgetState extends State<CardWidget> {
  static const _idleTimeout = Duration(seconds: 60);

  int currentQuestionIndex = 0;
  String question = '';
  List<String> options = [];
  String type = '';
  dynamic correctAnswer;
  String errorMsg = '';
  bool isLoading = true;
  String explanation = '';
  String hint = '';

  // ── Selection state ──
  String? selectedRadioOption;
  Set<String> selectedMultiOptions = {};
  bool? trueFalseAnswer;
  String promptAnswer = '';
  String questionId = '';
  bool isLastQuestion = false;
  bool _firstInteractionRecorded = false;
  QuizEmotionState _emotion = QuizEmotionState.thinking;
  Timer? _idleTimer;

  String _stringValue(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    if (value is String) return value;
    if (value is List) {
      return value
          .map((item) => _stringValue(item))
          .where((item) => item.isNotEmpty)
          .join(', ');
    }
    if (value is num || value is bool) return value.toString();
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
        if (nested != null) return _stringValue(nested, fallback: fallback);
      }
    }
    return value.toString();
  }

  List<String> _stringList(dynamic value) {
    if (value == null) return const [];
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is List) {
            return decoded
                .map((item) => _stringValue(item))
                .where((item) => item.isNotEmpty)
                .toList();
          }
        } catch (_) {}
      }

      return trimmed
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
        if (nested != null) return _stringList(nested);
      }
      return const [];
    }
    if (value is! List) return const [];
    return value
        .map((item) => _stringValue(item))
        .where((item) => item.isNotEmpty)
        .toList();
  }

  String _normalizeType(dynamic value) {
    final raw = _stringValue(value, fallback: 'radio').trim().toLowerCase();
    switch (raw) {
      case 'multiplechoice':
      case 'multi_choice':
      case 'multi-choice':
      case 'multiple_choice':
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
        return raw.isEmpty ? 'radio' : raw;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadQuestion();
  }

  void _loadQuestion() {
    try {
      final List questions = widget.quiz['questions'] ?? [];

      if (currentQuestionIndex >= questions.length) {
        setState(() {
          errorMsg = 'No more questions';
          isLoading = false;
        });
        return;
      }

      final q = questions[currentQuestionIndex];

      setState(() {
        question = _stringValue(
          q['question'] ?? q['text'] ?? q['prompt'],
          fallback: '',
        );
        options = _stringList(
          q['options'] ??
              q['choices'] ??
              q['answers'] ??
              q['answer_options'] ??
              q['possible_answers'] ??
              q['answerChoices'],
        );
        type = _normalizeType(q['type']);
        // The backend uses 'correct_answer', not 'answer'
        correctAnswer = q['correct_answer'] ?? q['answer'];
        if (correctAnswer is Map) {
          correctAnswer = _stringValue(correctAnswer, fallback: '');
        }
        explanation = _stringValue(q['explanation'], fallback: '');
        hint = _stringValue(q['hint'], fallback: '');

        questionId = _stringValue(q['question_id'], fallback: '');
        isLastQuestion = q['is_last_question'] == true;
        isLoading = false;
        // Reset selections for new question
        selectedRadioOption = null;
        selectedMultiOptions = {};
        trueFalseAnswer = null;
        promptAnswer = '';
        _firstInteractionRecorded = false;
        _emotion = QuizEmotionState.thinking;
      });
      _startIdleTimer();
    } catch (e) {
      setState(() {
        errorMsg = 'Failed to load question: $e';
        isLoading = false;
      });
      _idleTimer?.cancel();
    }
  }

  void _nextQuestion() {
    final List questions = widget.quiz['questions'] ?? [];
    if (currentQuestionIndex < questions.length - 1) {
      setState(() {
        currentQuestionIndex++;
        isLoading = true;
      });
      _loadQuestion();
    } else {
      // Quiz finished
      _idleTimer?.cancel();
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Quiz completed!')));
    }
  }

  bool _hasAnyAnswer() {
    return selectedRadioOption != null ||
        selectedMultiOptions.isNotEmpty ||
        trueFalseAnswer != null ||
        promptAnswer.trim().isNotEmpty;
  }

  void _startIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () {
      if (!mounted) return;
      if (_hasAnyAnswer()) return;
      setState(() => _emotion = QuizEmotionState.hint);
    });
  }

  void _handleUserActivity(VoidCallback update) {
    if (!mounted) return;
    setState(() {
      update();
      _emotion = QuizEmotionState.thinking;
    });
    _startIdleTimer();
  }

  Future<void> _showFeedbackThenNext({required bool isCorrect}) async {
    _idleTimer?.cancel();
    if (mounted) {
      setState(() {
        _emotion = isCorrect ? QuizEmotionState.happy : QuizEmotionState.angry;
      });
    }

    await Future.delayed(const Duration(milliseconds: 850));
    if (!mounted) return;
    _nextQuestion();
  }

  bool checkAnswer() {
    if (correctAnswer == null) return false;
    final String correctStr = correctAnswer.toString().trim().toLowerCase();

    switch (type) {
      case 'radio':
        if (selectedRadioOption == null) return false;
        return selectedRadioOption!.trim().toLowerCase() == correctStr;

      case 'multiple_choice':
        if (selectedMultiOptions.isEmpty) return false;
        // Handle comma-separated string or list from backend
        final Set<String> correctSet =
            (correctAnswer is List
                    ? List<String>.from(correctAnswer)
                    : correctAnswer.toString().split(','))
                .map((e) => e.trim().toLowerCase())
                .toSet();

        final Set<String> selectedSet = selectedMultiOptions
            .map((e) => e.trim().toLowerCase())
            .toSet();

        return selectedSet.length == correctSet.length &&
            selectedSet.difference(correctSet).isEmpty;
      case 'truefalse':
        if (trueFalseAnswer == null) return false;
        final bool isCorrectTrue = correctStr == 'true';
        return trueFalseAnswer == isCorrectTrue;

      case 'prompt':
        if (promptAnswer.trim().isEmpty) return false;
        // Prompt answers are open-ended.
        // A better approach would be semantic similarity, but this is a starting point.
        return promptAnswer.trim().toLowerCase().contains(correctStr) ||
            correctStr.contains(promptAnswer.trim().toLowerCase());

      default:
        return false;
    }
  }

  String _getSelectedAnswer() {
    switch (type) {
      case 'radio':
        return selectedRadioOption ?? '';
      case 'multiple_choice':
        return selectedMultiOptions.join(',');
      case 'truefalse':
        return trueFalseAnswer?.toString() ?? '';
      case 'prompt':
        return promptAnswer;
      default:
        return '';
    }
  }

  void _markFirstInteraction() {
    if (_firstInteractionRecorded) return;
    _firstInteractionRecorded = true;
    widget.onFirstInteraction?.call();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    EmotionService.stopRecording();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;

    // Show submit button only when something is selected
    final showSubmit =
        selectedRadioOption != null ||
        selectedMultiOptions.isNotEmpty ||
        trueFalseAnswer != null ||
        promptAnswer.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        title: const Text(
          'Quiz',
          style: TextStyle(
            color: Colors.black87,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Hint',
            onPressed: widget.onHintPressed,
            icon: const Icon(Icons.lightbulb_outline, color: Colors.amber),
          ),
        ],
      ),
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          children: [
            // ── Theme primary background ──
            Container(
              width: size.width,
              height: size.height,
              color: appColors.primary,
            ),

            // ── White wave section ──
            Positioned.fill(
              child: ClipPath(
                clipper: TopWaveClipper(),
                child: ClipPath(
                  clipper: BottomWaveClipper(),
                  child: Container(
                    width: size.width,
                    height: size.height,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

            // ── Content ──
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Center(
                  child: isLoading
                      ? CircularProgressIndicator(color: appColors.primary)
                      : errorMsg.isNotEmpty
                      ? Text(
                          'Error: $errorMsg',
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 14,
                          ),
                          textAlign: TextAlign.center,
                        )
                      : SingleChildScrollView(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 40),
                              MyText(
                                text: question,
                                size: 14,
                                fontWeight: FontWeight.bold,
                              ),
                              const SizedBox(height: 24),
                              EmotionStateWidget(state: _emotion, size: 120),
                              const SizedBox(height: 24),

                              // ── Radio ──
                              if (type == 'radio')
                                Radio(
                                  options: options,
                                  hint: hint,
                                  submit: (val) {
                                    if (val != null) _markFirstInteraction();
                                    _handleUserActivity(
                                      () => selectedRadioOption = val,
                                    );
                                  },
                                ),

                              // ── Multiple choice ──
                              if (type == 'multiple_choice')
                                MultiChoice(
                                  options: options,
                                  hint: hint,
                                  onSelectionChanged: (val) {
                                    if (val.isNotEmpty) _markFirstInteraction();
                                    _handleUserActivity(
                                      () => selectedMultiOptions = val,
                                    );
                                  },
                                ),

                              // ── True / False ──
                              if (type == 'truefalse')
                                TrueFalse(
                                  hint: hint,
                                  onAnswerSelected: (val) {
                                    if (val != null) _markFirstInteraction();
                                    _handleUserActivity(
                                      () => trueFalseAnswer = val,
                                    );
                                  },
                                ),

                              // ── Prompt (Open-ended) ──
                              if (type == 'prompt' || type == 'fill_blank')
                                Prompt(
                                  hint: hint,
                                  onTextChanged: (val) {
                                    if (val.isNotEmpty) _markFirstInteraction();
                                    _handleUserActivity(
                                      () => promptAnswer = val,
                                    );
                                  },
                                ),

                              const SizedBox(height: 30),

                              // ── Submit button ──
                              if (showSubmit)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.grey,
                                    foregroundColor: Colors.white,
                                    maximumSize: Size(size.width * 0.45, 50),
                                    minimumSize: Size(size.width * 0.45, 50),
                                  ),
                                  onPressed: () {
                                    final isCorrect = checkAnswer();

                                    // Call submit callback if provided (for backend integration)
                                    if (widget.submit != null) {
                                      final answerData = {
                                        'answer': _getSelectedAnswer(),
                                        'isCorrect': isCorrect,
                                        'explanation': explanation,
                                      };
                                      widget.submit?.call(answerData);
                                      return;
                                    }

                                    // Default local behavior
                                    showDialog(
                                      context: context,
                                      barrierDismissible: false,
                                      builder: (_) => isCorrect
                                          ? CorrectPopup(
                                              onContinue: () async {
                                                // Dialog closes first. Transition runs on quiz screen.
                                              },
                                            )
                                          : IncorrectPopup(
                                              onSkip: () async {
                                                // Dialog closes first. Transition runs on quiz screen.
                                              },
                                            ),
                                    ).then((_) async {
                                      if (!mounted) return;
                                      await _showFeedbackThenNext(
                                        isCorrect: isCorrect,
                                      );
                                    });
                                  },
                                  child: MyText(text: 'Submit'),
                                )
                              else
                                const SizedBox(height: 50),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── TOP wave clipper ──
class TopWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    List<Offset> points = [
      Offset(0, 120),
      Offset(size.width * 0.20, 70),
      Offset(size.width * 0.70, 130),
      Offset(size.width, 70),
    ];
    double tension = 0.2;
    path.moveTo(points[0].dx, points[0].dy);
    for (int i = 0; i < points.length - 1; i++) {
      Offset prev = points[(i - 1).clamp(0, points.length - 1)];
      Offset curr = points[i];
      Offset next = points[i + 1];
      Offset after = points[(i + 2).clamp(0, points.length - 1)];
      path.cubicTo(
        curr.dx + tension * (next.dx - prev.dx),
        curr.dy + tension * (next.dy - prev.dy),
        next.dx - tension * (after.dx - curr.dx),
        next.dy - tension * (after.dy - curr.dy),
        next.dx,
        next.dy,
      );
    }
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(oldClipper) => false;
}

// ── BOTTOM wave clipper ──
class BottomWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path();
    List<Offset> points = [
      Offset(0, size.height - 120),
      Offset(size.width * 0.20, size.height - 70),
      Offset(size.width * 0.70, size.height - 130),
      Offset(size.width, size.height - 70),
    ];
    double tension = 0.2;
    path.moveTo(0, 0);
    path.lineTo(size.width, 0);
    path.lineTo(points.last.dx, points.last.dy);
    for (int i = points.length - 2; i >= 0; i--) {
      Offset prev = points[(i + 2).clamp(0, points.length - 1)];
      Offset curr = points[i + 1];
      Offset next = points[i];
      Offset after = points[(i - 1).clamp(0, points.length - 1)];
      path.cubicTo(
        curr.dx + tension * (next.dx - prev.dx),
        curr.dy + tension * (next.dy - prev.dy),
        next.dx - tension * (after.dx - curr.dx),
        next.dy - tension * (after.dy - curr.dy),
        next.dx,
        next.dy,
      );
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(oldClipper) => false;
}
