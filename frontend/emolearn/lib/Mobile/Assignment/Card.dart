import 'package:flutter/material.dart' hide Radio;
import 'package:provider/provider.dart';
import '../../providers/gamification_provider.dart';
import 'package:emolearn/services/emotion_service.dart';
import 'package:emolearn/services/emotion_detection_service.dart';
import 'dart:async';
import 'dart:math' as math;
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
  static const _idleTimeout = Duration(seconds: 30);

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
  bool _isPreparingNextQuestion = false;
  QuizEmotionState _emotion = QuizEmotionState.thinking;
  QuizEmotionState? _pendingFeedbackEmotion;
  Timer? _idleTimer;
  Timer? _feedbackTimer;
  StreamSubscription<String>? _emotionSub;
  String? _lastQuestionShownTriggerKey;
  DateTime? _feedbackLockedUntil;
  final math.Random _random = math.Random();
  final Map<String, String> _lastBubbleByAction = {};
  String _bubbleMessage = '';

  bool get _isFeedbackLocked {
    final lockedUntil = _feedbackLockedUntil;
    return lockedUntil != null && DateTime.now().isBefore(lockedUntil);
  }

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
    _bubbleMessage = _pickBubbleMessage('quiz_start');
    _loadQuestion();
    // Start session time tracking
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).startQuizSession(sessionId: widget.quiz['session_id']?.toString());
    });
  }

  static const Map<String, Map<String, List<String>>> _messagePacks = {
    'classic_coach': {
      'thinking': [
        'I am thinking with you. Small steps first.',
        'Read it once for meaning, once for traps.',
        'The answer is hiding in the wording.',
      ],
      'happy': [
        'Yes! That answer landed cleanly.',
        'Nice hit. Your brain is collecting receipts.',
        'Correct. I saw that confidence.',
      ],
      'angry': [
        'Not quite. The question got sneaky for a second.',
        'Wrong turn, not a dead end. We keep moving.',
        'Missed it, learned from it. Fair trade.',
      ],
      'hint': [
        'Need a nudge? Start by removing the impossible choices.',
        'Try explaining the question in your own words.',
        'The hint button is legal. I checked.',
      ],
      'streak': [
        'Three in a row. Now we are cooking.',
        'Momentum unlocked. Keep your hands on the wheel.',
        'Streak mode active. Stay precise.',
      ],
      'quiz_start': [
        'I am here. Let us make this assignment behave.',
        'First question, clean mind. Go.',
        'Let us collect correct answers like evidence.',
      ],
      'quiz_complete': [
        'Session done. Your brain has receipts.',
        'Assignment complete. Progress has been recorded.',
        'Nice run. Go hydrate your neurons.',
      ],
      'idle': [
        'Still here. The question is not going anywhere.',
        'Pick the least wrong option if you are stuck.',
        'A pause is fine. A plan is better.',
      ],
    },
    'focus_pulse': {
      'thinking': [
        'Find the keyword, then choose calmly.',
        'One focused scan before you answer.',
        'Precision first. Speed can wait.',
      ],
      'happy': [
        'Focused and correct. Keep that rhythm.',
        'Clean answer. Your attention paid off.',
        'Good focus. Next question, same control.',
      ],
      'angry': [
        'Reset your focus. One miss is just data.',
        'Slow the next one down and recover.',
        'Refocus. The next answer is still yours.',
      ],
      'hint': [
        'Use the hint as a compass, not a shortcut.',
        'Look for the smallest useful clue.',
        'Break it into one focused step.',
      ],
      'streak': [
        'Focus streak online.',
        'Your attention is stacking wins.',
        'Steady focus, strong streak.',
      ],
      'quiz_start': [
        'Focus mode ready.',
        'Quiet mind. Clear choices.',
        'Let us lock in and begin.',
      ],
      'quiz_complete': [
        'Focused session complete.',
        'Your attention did real work today.',
        'Done. Focus banked.',
      ],
      'idle': [
        'Come back to one clue.',
        'Refocus on the verb in the question.',
        'Small pause. Clear next step.',
      ],
    },
    'streak_sparks': {
      'thinking': [
        'Spark the next answer.',
        'Momentum likes careful choices.',
        'Charge up, then choose.',
      ],
      'happy': [
        'That one sparked perfectly.',
        'Correct. The streak approves.',
        'Nice. Fire stays lit.',
      ],
      'angry': [
        'Tiny spark lost, bigger one incoming.',
        'Missed it. Reignite on the next one.',
        'The streak can restart fast.',
      ],
      'hint': [
        'A clue can restart the fire.',
        'Use one hint and keep moving.',
        'Look for the spark in the wording.',
      ],
      'streak': [
        'Streak sparks flying.',
        'You are heating up now.',
        'Another one for the streak fire.',
      ],
      'quiz_start': [
        'Streak sparks ready.',
        'Let us light this assignment up.',
        'First spark starts now.',
      ],
      'quiz_complete': [
        'Session complete. Sparks banked.',
        'Nice run. The streak remembers.',
        'Finished with fuel for tomorrow.',
      ],
      'idle': [
        'One spark is enough to restart.',
        'Pick a clue and relight it.',
        'Momentum is waiting for your move.',
      ],
    },
    'calm_reset': {
      'thinking': [
        'Breathe once. Read once. Choose once.',
        'Calm is allowed here.',
        'The answer can wait for clarity.',
      ],
      'happy': [
        'Correct. Calm worked.',
        'A peaceful win.',
        'Good answer. Stay soft and steady.',
      ],
      'angry': [
        'It is okay. Reset gently.',
        'One miss, one breath, next step.',
        'No panic. Just information.',
      ],
      'hint': [
        'A gentle clue may help.',
        'Use the hint and keep breathing.',
        'Make the question smaller.',
      ],
      'streak': [
        'Steady streak, calm pace.',
        'Consistency is quiet power.',
        'Calm wins are still wins.',
      ],
      'quiz_start': [
        'Calm reset ready.',
        'No pressure. Just practice.',
        'Begin with one easy breath.',
      ],
      'quiz_complete': [
        'Session complete. Well done.',
        'You practiced with care.',
        'Done. Let the progress settle.',
      ],
      'idle': [
        'Pause is fine. Return softly.',
        'Try one small clue.',
        'Take a breath and continue.',
      ],
    },
  };

  String _activePackId() {
    if (!mounted) return 'classic_coach';
    try {
      return Provider.of<GamificationProvider>(
            context,
            listen: false,
          ).state?.activeEncouragementPackId ??
          'classic_coach';
    } catch (_) {
      return 'classic_coach';
    }
  }

  String _pickBubbleMessage(String action) {
    final messages =
        _messagePacks[_activePackId()] ?? _messagePacks['classic_coach']!;
    final fallbackMessages = _messagePacks['classic_coach']!;
    final pool =
        messages[action] ??
        fallbackMessages[action] ??
        fallbackMessages['thinking']!;
    final previous = _lastBubbleByAction[action];
    var next = pool[_random.nextInt(pool.length)];
    if (pool.length > 1) {
      var guard = 0;
      while (next == previous && guard < 8) {
        next = pool[_random.nextInt(pool.length)];
        guard += 1;
      }
    }
    _lastBubbleByAction[action] = next;
    return next;
  }

  String _actionForEmotion(QuizEmotionState state) {
    switch (state) {
      case QuizEmotionState.happy:
        return 'happy';
      case QuizEmotionState.angry:
        return 'angry';
      case QuizEmotionState.hint:
        return 'hint';
      case QuizEmotionState.thinking:
        return 'thinking';
    }
  }

  Future<void> _startEmotionRecordingForQuestion({
    required String trigger,
  }) async {
    await _emotionSub?.cancel();

    _emotionSub = EmotionService.events.listen((line) {
      debugPrint('LIVE_EMOTION[$questionId]: $line');
    });

    debugPrint(
      'EMOTION[$questionId]: trigger=$trigger fired — opening camera for 5s...',
    );

    final result = await EmotionService.startSession(
      sessionId: _resolveEmotionSessionId(),
      questionId: questionId,
      trigger: trigger,
      userId: _resolveEmotionUserId(),
    );

    if (result == null) {
      debugPrint(
        'EMOTION[$questionId]: capture skipped (missing user/session/question id).',
      );
      return;
    }

    final happy = result.vector['happy'];
    final neutral = result.vector['neutral'];
    final frustrated = result.vector['frustrated'];
    debugPrint('═' * 80);
    debugPrint('🎭 FER RESULT [trigger=$trigger | question=$questionId]');
    debugPrint('   Dominant emotion : ${result.dominantEmotion}');
    debugPrint(
      '   Vector           : happy=$happy neutral=$neutral frustrated=$frustrated',
    );
    debugPrint(
      '   Faces detected   : ${result.framesWithFace}/${result.totalFramesProcessed} frames'
      ' | noFace=${result.noFaceDetected}',
    );
    debugPrint('   → Sent to backend to adapt next question difficulty.');
    debugPrint('═' * 80);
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
          _isPreparingNextQuestion = false;
          _emotion = QuizEmotionState.thinking;
          _bubbleMessage = _pickBubbleMessage('thinking');
        });
        _startIdleTimer();
        return;
      }

      if (currentQuestionIndex >= questions.length) {
        setState(() {
          errorMsg = 'No more questions';
          isLoading = false;
          _isPreparingNextQuestion = false;
        });
        return;
      }

      final q = questions[currentQuestionIndex];
      _feedbackTimer?.cancel();
      _feedbackLockedUntil = null;
      _pendingFeedbackEmotion = null;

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
        _isPreparingNextQuestion = false;
        _emotion = QuizEmotionState.thinking;
        _bubbleMessage = currentQuestionIndex == 0
            ? _bubbleMessage
            : _pickBubbleMessage('thinking');
      });

      final loadedQuestionIndex = currentQuestionIndex;
      final loadedQuestionId = questionId;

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

      _startIdleTimer();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (currentQuestionIndex != loadedQuestionIndex ||
            questionId != loadedQuestionId) {
          return;
        }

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
        _isPreparingNextQuestion = false;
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
      ).showSnackBar(const SnackBar(content: Text('Assignment completed!')));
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
      if (_isPreparingNextQuestion) return;
      if (_hasAnyAnswer()) return;
      if (_isFeedbackLocked) return;
      setState(() {
        _emotion = QuizEmotionState.hint;
        _bubbleMessage = _pickBubbleMessage('hint');
      });
    });
  }

  void _handleUserActivity(VoidCallback update) {
    if (!mounted) return;
    if (_isPreparingNextQuestion) return;
    setState(() {
      update();
      if (!_isFeedbackLocked && !_isPreparingNextQuestion) {
        _emotion = QuizEmotionState.thinking;
        _bubbleMessage = _pickBubbleMessage('thinking');
      }
    });
    _startIdleTimer();
  }

  Future<void> _showFeedbackThenNext({required bool isCorrect}) async {
    final List questions = widget.quiz['questions'] ?? [];

    if (currentQuestionIndex >= questions.length - 1) {
      _nextQuestion();
      return;
    }

    _idleTimer?.cancel();
    _feedbackTimer?.cancel();
    final feedbackEmotion = isCorrect
        ? QuizEmotionState.happy
        : QuizEmotionState.angry;
    _pendingFeedbackEmotion = feedbackEmotion;
    _feedbackLockedUntil = DateTime.now().add(const Duration(seconds: 5));

    setState(() {
      _isPreparingNextQuestion = true;
      _emotion = feedbackEmotion;
      _bubbleMessage = _pickBubbleMessage(_actionForEmotion(feedbackEmotion));
    });

    _startFeedbackTimer(currentQuestionIndex, questionId);
  }

  void _startFeedbackTimer(
    int feedbackQuestionIndex,
    String feedbackQuestionId,
  ) {
    _feedbackTimer?.cancel();
    _feedbackTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      if (currentQuestionIndex != feedbackQuestionIndex ||
          questionId != feedbackQuestionId) {
        return;
      }
      final pendingEmotion = _pendingFeedbackEmotion;
      if (pendingEmotion != null) {
        _pendingFeedbackEmotion = null;
        _feedbackLockedUntil = null;
        _nextQuestion();
      } else {
        setState(() {
          _isPreparingNextQuestion = false;
          _feedbackLockedUntil = null;
          _emotion = QuizEmotionState.thinking;
          _bubbleMessage = _pickBubbleMessage('thinking');
        });
        _startIdleTimer();
      }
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
    final gamification = Provider.of<GamificationProvider>(context);

    final showSubmit =
        selectedRadioOption != null ||
        selectedMultiOptions.isNotEmpty ||
        trueFalseAnswer != null ||
        promptAnswer.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        title: const Text(
          'Assignment',
          style: TextStyle(
            color: Colors.black87,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          _CoinBalancePill(coins: gamification.state?.coinBalance ?? 0),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Hint',
            onPressed: widget.onHintPressed,
            icon: const Icon(
              Icons.lightbulb_outline,
              color: Colors.amber,
              size: 28,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Expanded(
                child: isLoading
                    ? Center(
                        child: CircularProgressIndicator(
                          color: appColors.primary,
                        ),
                      )
                    : errorMsg.isNotEmpty
                    ? Center(
                        child: Text(
                          'Error: $errorMsg',
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 16,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.03),
                                    blurRadius: 20,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    question,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF2D3142),
                                      height: 1.4,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildMascotCoach(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 32),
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
                                  _handleUserActivity(() => promptAnswer = val);
                                },
                              ),
                            const SizedBox(height: 40),
                            if (showSubmit)
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: appColors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 18,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 4,
                                  shadowColor: appColors.primary.withOpacity(
                                    0.4,
                                  ),
                                ),
                                onPressed: _isPreparingNextQuestion
                                    ? null
                                    : () async {
                                        final isCorrect = checkAnswer();
                                        gamification.onAnswerSubmitted(
                                          isCorrect,
                                          questionId,
                                        );

                                        unawaited(
                                          _startEmotionRecordingForQuestion(
                                            trigger: isCorrect
                                                ? EmotionDetectionService
                                                      .triggerResultShownCorrect
                                                : EmotionDetectionService
                                                      .triggerResultShownIncorrect,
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
                                              ? const CorrectPopup()
                                              : const IncorrectPopup(),
                                        ).then((_) async {
                                          if (!mounted) return;
                                          await _showFeedbackThenNext(
                                            isCorrect: isCorrect,
                                          );
                                        });
                                      },
                                child: _isPreparingNextQuestion
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text(
                                        'Submit Answer',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 18,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                              ),
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMascotCoach() {
    final gamification = Provider.of<GamificationProvider>(context);
    var message = _bubbleMessage.isEmpty
        ? _pickBubbleMessage('thinking')
        : _bubbleMessage;
    var color = const Color(0xFF6C63FF);

    if (_emotion == QuizEmotionState.happy) {
      color = const Color(0xFF16A34A);
    } else if (_emotion == QuizEmotionState.angry) {
      color = const Color(0xFFEF4444);
    } else if (_emotion == QuizEmotionState.hint) {
      color = const Color(0xFF2563EB);
    } else if (gamification.currentStreak >= 3) {
      message = _pickBubbleMessage('streak');
      color = const Color(0xFFF59E0B);
    }

    return Column(
      children: [
        _MascotSpeechBubble(message: message, color: color),
        const SizedBox(height: 10),
        AnimatedMascotWidget(
          state: _emotion,
          size: 104,
          floatingDuration: const Duration(seconds: 3),
          floatingDistance: 10,
        ),
      ],
    );
  }
}

class _MascotSpeechBubble extends StatelessWidget {
  final String message;
  final Color color;

  const _MascotSpeechBubble({required this.message, required this.color});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      child: Container(
        key: ValueKey(message),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.10),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.18)),
        ),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: color,
            fontSize: 13,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CoinBalancePill extends StatelessWidget {
  final int coins;

  const _CoinBalancePill({required this.coins});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.amber.withOpacity(0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.monetization_on_rounded,
            color: Colors.amber.shade700,
            size: 19,
          ),
          const SizedBox(width: 5),
          Text(
            coins.toString(),
            style: TextStyle(
              color: Colors.amber.shade800,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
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
