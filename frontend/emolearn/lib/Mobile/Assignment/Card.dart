import 'package:flutter/material.dart' hide Radio;
import 'package:provider/provider.dart';
import '../../providers/gamification_provider.dart';
import 'package:emolearn/services/emotion_service.dart';
import 'package:emolearn/services/emotion_detection_service.dart';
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
  QuizEmotionState? _queuedFeedbackEmotion;
  Timer? _idleTimer;
  Timer? _feedbackTimer;
  StreamSubscription<String>? _emotionSub;
  String? _lastQuestionShownTriggerKey;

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
    // Start session time tracking
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).startQuizSession();
    });
  }

  Future<void> _startEmotionRecordingForQuestion({
    required String trigger,
  }) async {
    await _emotionSub?.cancel();

    _emotionSub = EmotionService.events.listen((line) {
      debugPrint('LIVE_EMOTION[$questionId]: $line');
    });

    EmotionService.startSession(
      sessionId: _resolveEmotionSessionId(),
      questionId: questionId,
      trigger: trigger,
      userId: _resolveEmotionUserId(),
    );
    debugPrint('EMOTION[$questionId]: trigger=$trigger fired');
  }

  String _resolveEmotionUserId() {
    final dynamic userId = widget.quiz['user_id'];
    if (userId is String && userId.trim().isNotEmpty) {
      return userId.trim();
    }
    return '';
  }

  String _resolveEmotionSessionId() {
    final dynamic quizSessionId = widget.quiz['quiz_id'];
    if (quizSessionId is String && quizSessionId.trim().isNotEmpty) {
      return quizSessionId.trim();
    }

    final dynamic sessionId = widget.quiz['session_id'];
    if (sessionId is String && sessionId.trim().isNotEmpty) {
      return sessionId.trim();
    }

    if (questionId.trim().isNotEmpty) {
      return questionId.trim();
    }

    return 'quiz_${DateTime.now().millisecondsSinceEpoch}';
  }

  void _loadQuestion() {
    try {
      final List questions = widget.quiz['questions'] ?? [];

      if (questions.isEmpty) {
        _feedbackTimer?.cancel();
        setState(() {
          question = 'question 1';
          options = const ['opt1', 'opt2', 'opt3', 'opt4'];
          type = 'radio';
          correctAnswer = null;
          explanation = '';
          hint = '';
          questionId = 'placeholder_1';
          isLastQuestion = true;
          isLoading = false;
          selectedRadioOption = null;
          selectedMultiOptions = {};
          trueFalseAnswer = null;
          promptAnswer = '';
          _firstInteractionRecorded = false;
          _emotion = QuizEmotionState.thinking;
        });
        _startIdleTimer();
        return;
      }

      if (currentQuestionIndex >= questions.length) {
        setState(() {
          errorMsg = 'No more questions';
          isLoading = false;
        });
        return;
      }

      final q = questions[currentQuestionIndex];
      final queuedEmotion = _queuedFeedbackEmotion;
      _queuedFeedbackEmotion = null;

      _feedbackTimer?.cancel();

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
        _emotion = queuedEmotion ?? QuizEmotionState.thinking;
      });

      // ── DEBUG: Print question details for testing ──
      debugPrint('═' * 80);
      debugPrint('📝 QUESTION LOADED [Index: $currentQuestionIndex]');
      debugPrint('═' * 80);
      debugPrint('Question ID: $questionId');
      debugPrint('Question Type: $type');
      debugPrint('Question Text: $question');
      debugPrint('─' * 80);
      debugPrint('✅ CORRECT ANSWER (Raw): $correctAnswer');
      debugPrint('✅ CORRECT ANSWER (Type): ${correctAnswer.runtimeType}');
      debugPrint(
        '✅ CORRECT ANSWER (Normalized): ${correctAnswer.toString().trim().toLowerCase()}',
      );
      debugPrint('─' * 80);
      if (options.isNotEmpty) {
        debugPrint('Options (${options.length}):');
        for (int i = 0; i < options.length; i++) {
          debugPrint('  [$i] ${options[i]}');
        }
      }
      debugPrint('─' * 80);
      debugPrint('Explanation: $explanation');
      debugPrint('Hint: $hint');
      debugPrint('Is Last Question: $isLastQuestion');
      debugPrint('═' * 80);

      if (queuedEmotion != null) {
        _startFeedbackTimer();
      }

      _startIdleTimer();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final key = '${currentQuestionIndex}_$questionId';
        if (_lastQuestionShownTriggerKey == key) return;
        _lastQuestionShownTriggerKey = key;
        unawaited(
          _startEmotionRecordingForQuestion(
            trigger: EmotionDetectionService.triggerQuestionShown,
          ),
        );
      });
    } catch (e) {
      setState(() {
        errorMsg = 'Failed to load question: $e';
        isLoading = false;
      });
      debugPrint('❌ ERROR loading question: $e');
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
    _feedbackTimer?.cancel();
    _queuedFeedbackEmotion = isCorrect
        ? QuizEmotionState.happy
        : QuizEmotionState.angry;
    _nextQuestion();
  }

  void _startFeedbackTimer() {
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      setState(() {
        _emotion = QuizEmotionState.thinking;
      });
    });
  }

  bool checkAnswer() {
    if (correctAnswer == null) {
      debugPrint('❌ VALIDATION FAILED: correctAnswer is null');
      return false;
    }

    final String correctStr = correctAnswer.toString().trim().toUpperCase();
    final String userAnswer = _getSelectedAnswer();

    // Helper to map index to A, B, C, D...
    String getLabel(int index) {
      if (index < 0) return '';
      return String.fromCharCode(65 + index); // 65 is 'A'
    }

    debugPrint('');
    debugPrint('═' * 80);
    debugPrint('🔍 ANSWER VALIDATION [Question ID: $questionId]');
    debugPrint('═' * 80);
    debugPrint('Question Type: $type');
    debugPrint('Correct Answer (normalized): $correctStr');
    debugPrint('User Answer (raw): $userAnswer');
    debugPrint('─' * 80);

    bool isCorrect = false;

    switch (type) {
      case 'radio':
        if (selectedRadioOption == null) {
          debugPrint('❌ Radio: No option selected');
          return false;
        }
        final index = options.indexOf(selectedRadioOption!);
        final userLabel = getLabel(index);
        final userSelection = selectedRadioOption!.trim().toLowerCase();
        final userSelectionUpper = selectedRadioOption!.trim().toUpperCase();

        isCorrect =
            (userLabel == correctStr) ||
            (userSelection == correctStr.toLowerCase()) ||
            (userSelectionUpper == correctStr);

        debugPrint(
          'Radio Option Selected: $selectedRadioOption (Index: $index, Label: $userLabel)',
        );
        debugPrint('Expected: $correctStr');
        debugPrint('Match: ${isCorrect ? '✅ YES' : '❌ NO'}');
        break;

      case 'multiple_choice':
        if (selectedMultiOptions.isEmpty) {
          debugPrint('❌ Multiple Choice: No options selected');
          return false;
        }

        final Set<String> userLabels = selectedMultiOptions
            .map((opt) => getLabel(options.indexOf(opt)))
            .where((label) => label.isNotEmpty)
            .toSet();

        final Set<String> userSelections = selectedMultiOptions
            .map((e) => e.trim().toLowerCase())
            .toSet();

        final Set<String> userSelectionsUpper = selectedMultiOptions
            .map((e) => e.trim().toUpperCase())
            .toSet();

        // Handle comma-separated string or list from backend
        final List<String> correctItems =
            (correctAnswer is List
                    ? List<String>.from(correctAnswer)
                    : correctAnswer.toString().split(','))
                .map((e) => e.trim().toUpperCase())
                .toList();

        final Set<String> correctLabels = correctItems.toSet();
        final Set<String> correctTextsLower = correctItems
            .map((e) => e.toLowerCase())
            .toSet();
        final Set<String> correctTextsUpper = correctItems.toSet();

        debugPrint('User Selected Labels: $userLabels');
        debugPrint('Expected Labels: $correctLabels');

        bool labelsMatch =
            userLabels.length == correctLabels.length &&
            userLabels.difference(correctLabels).isEmpty;

        bool textsMatch =
            (userSelections.length == correctTextsLower.length &&
                userSelections.difference(correctTextsLower).isEmpty) ||
            (userSelectionsUpper.length == correctTextsUpper.length &&
                userSelectionsUpper.difference(correctTextsUpper).isEmpty);

        isCorrect = labelsMatch || textsMatch;

        debugPrint('Match: ${isCorrect ? '✅ YES' : '❌ NO'}');
        break;

      case 'truefalse':
        if (trueFalseAnswer == null) {
          debugPrint('❌ True/False: No answer selected');
          return false;
        }
        final bool isCorrectTrue = correctStr == 'TRUE';
        isCorrect = trueFalseAnswer == isCorrectTrue;
        debugPrint('Expected: ${isCorrectTrue ? 'TRUE' : 'FALSE'}');
        debugPrint('User Selected: ${trueFalseAnswer! ? 'TRUE' : 'FALSE'}');
        debugPrint('Match: ${isCorrect ? '✅ YES' : '❌ NO'}');
        break;

      case 'prompt':
        if (promptAnswer.trim().isEmpty) {
          debugPrint('❌ Prompt: No text entered');
          return false;
        }
        final userText = promptAnswer.trim().toLowerCase();
        final targetText = correctStr.toLowerCase();
        // Prompt answers are open-ended (substring match)
        isCorrect =
            userText.contains(targetText) || targetText.contains(userText);
        debugPrint('Expected (normalized): $targetText');
        debugPrint('User Answer (normalized): $userText');
        debugPrint('Match: ${isCorrect ? '✅ YES' : '❌ NO'}');
        break;

      default:
        debugPrint('❌ Unknown question type: $type');
        return false;
    }

    debugPrint('─' * 80);
    debugPrint('📊 RESULT: ${isCorrect ? '✅ CORRECT' : '❌ INCORRECT'}');
    debugPrint('═' * 80);
    debugPrint('');

    return isCorrect;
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

  late GamificationProvider _gamificationProvider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gamificationProvider = Provider.of<GamificationProvider>(
      context,
      listen: false,
    );
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _feedbackTimer?.cancel();
    _emotionSub?.cancel();
    unawaited(EmotionService.stopRecording());
    _gamificationProvider.stopQuizSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;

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
            Container(
              width: size.width,
              height: size.height,
              color: appColors.primary,
            ),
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
                              AnimatedMascotWidget(
                                state: _emotion,
                                size: 120,
                                floatingDuration: const Duration(seconds: 3),
                                floatingDistance: 12,
                              ),
                              const SizedBox(height: 24),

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

                              if (showSubmit)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: appColors.primary,
                                    foregroundColor: Colors.white,
                                    maximumSize: Size(size.width * 0.45, 50),
                                    minimumSize: Size(size.width * 0.45, 50),
                                  ),
                                  onPressed: () async {
                                    final isCorrect = checkAnswer();

                                    unawaited(
                                      _startEmotionRecordingForQuestion(
                                        trigger: EmotionDetectionService
                                            .triggerAnswerSubmitted,
                                      ),
                                    );

                                    if (widget.submit != null) {
                                      final answerData = {
                                        'answer': _getSelectedAnswer(),
                                        'isCorrect': isCorrect,
                                        'explanation': explanation,
                                      };
                                      widget.submit!(answerData);
                                      return;
                                    }

                                    // Update gamification stats
                                    Provider.of<GamificationProvider>(
                                      context,
                                      listen: false,
                                    ).updatePostQuizStats(
                                      correctCount: isCorrect ? 1 : 0,
                                      totalQuestions: 1,
                                      xpEarned: isCorrect ? 10 : 0,
                                    );

                                    // Local feedback UI
                                    showDialog(
                                      context: context,
                                      barrierDismissible: false,
                                      builder: (_) => isCorrect
                                          ? CorrectPopup(
                                              onContinue: () async {
                                                Navigator.of(context).pop();
                                              },
                                            )
                                          : IncorrectPopup(
                                              onSkip: () async {
                                                Navigator.of(context).pop();
                                              },
                                            ),
                                    ).then((_) {
                                      _showFeedbackThenNext(
                                        isCorrect: isCorrect,
                                      );
                                    });
                                  },
                                  child: const Text(
                                    'Submit',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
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
