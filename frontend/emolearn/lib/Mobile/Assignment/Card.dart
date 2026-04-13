import 'package:flutter/material.dart' hide Radio;
import 'package:flutter/services.dart';
import '../Component/Component.dart';
import 'MultiChoice.dart';
import 'dart:convert';
import 'TrueFalse.dart';
import 'Radio.dart';
import 'Prompt.dart';
import 'correct.dart';
import 'incorrect.dart';

class CardWidget extends StatefulWidget {
  final VoidCallback? submit;
  final Map<String, dynamic> quiz;

  const CardWidget({super.key, this.submit, required this.quiz});

  @override
  State<CardWidget> createState() => _CardWidgetState();
}

class _CardWidgetState extends State<CardWidget> {
  int currentQuestionIndex = 0;
  String question = '';
  List<String> options = [];
  String type = '';
  dynamic correctAnswer;
  String errorMsg = '';
  bool isLoading = true;

  // ── Selection state ──
  String? selectedRadioOption;
  Set<String> selectedMultiOptions = {};
  bool? trueFalseAnswer;
  String promptAnswer = '';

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
        question = q['question'] ?? '';
        options = List<String>.from(q['options'] ?? []);
        type = q['type'] ?? 'radio';
        // The backend uses 'correct_answer', not 'answer'
        correctAnswer = q['correct_answer'] ?? q['answer'];
        isLoading = false;
        // Reset selections for new question
        selectedRadioOption = null;
        selectedMultiOptions = {};
        trueFalseAnswer = null;
        promptAnswer = '';
      });
    } catch (e) {
      setState(() {
        errorMsg = 'Failed to load question: $e';
        isLoading = false;
      });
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
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Quiz completed!')));
    }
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
        // For now, we check if the user's answer contains keywords or matches the correct answer partially.
        // A better approach would be semantic similarity, but this is a starting point.
        return promptAnswer.trim().toLowerCase().contains(correctStr) ||
            correctStr.contains(promptAnswer.trim().toLowerCase());

      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    // Show submit button only when something is selected
    final showSubmit =
        selectedRadioOption != null ||
        selectedMultiOptions.isNotEmpty ||
        trueFalseAnswer != null ||
        promptAnswer.trim().isNotEmpty;

    return Scaffold(
      body: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          children: [
            // ── Purple background ──
            Container(
              width: size.width,
              height: size.height,
              color: Colors.purple,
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
                      ? const CircularProgressIndicator(color: Colors.purple)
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
                              MyText(
                                text: question,
                                size: 20,
                                fontWeight: FontWeight.bold,
                              ),
                              const SizedBox(height: 24),
                              CustomPaint(
                                size: const Size(120, 120),
                                painter: BullHeadPainter(),
                              ),
                              const SizedBox(height: 24),

                              // ── Radio ──
                              if (type == 'radio' || type == 'radio')
                                Radio(
                                  options: options,
                                  submit: (val) =>
                                      setState(() => selectedRadioOption = val),
                                ),

                              // ── Multiple choice ──
                              if (type == 'multiple_choice')
                                MultiChoice(
                                  options: options,
                                  onSelectionChanged: (val) => setState(
                                    () => selectedMultiOptions = val,
                                  ),
                                ),

                              // ── True / False ──
                              if (type == 'truefalse')
                                TrueFalse(
                                  onAnswerSelected: (val) =>
                                      setState(() => trueFalseAnswer = val),
                                ),

                              // ── Prompt (Open-ended) ──
                              if (type == 'prompt')
                                Prompt(
                                  onTextChanged: (val) =>
                                      setState(() => promptAnswer = val),
                                ),

                              const SizedBox(height: 30),

                              // ── Submit button ──
                              if (showSubmit)
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    maximumSize: Size(size.width * 0.45, 50),
                                    minimumSize: Size(size.width * 0.45, 50),
                                  ),
                                  onPressed: () {
                                    final isCorrect = checkAnswer();
                                    showDialog(
                                      context: context,
                                      barrierDismissible: false,
                                      builder: (_) => isCorrect
                                          ? CorrectPopup(
                                              onContinue: _nextQuestion,
                                            )
                                          : IncorrectPopup(
                                              onSkip: _nextQuestion,
                                            ),
                                    );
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

// ── Bull head painter ──
class BullHeadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    canvas.drawCircle(
      Offset(cx, cy),
      size.width * 0.38,
      Paint()..color = const Color(0xFF2C2C2C),
    );

    for (final horn in [
      Path()
        ..moveTo(cx - size.width * 0.25, cy - size.height * 0.25)
        ..quadraticBezierTo(
          cx - size.width * 0.45,
          cy - size.height * 0.55,
          cx - size.width * 0.20,
          cy - size.height * 0.50,
        )
        ..quadraticBezierTo(
          cx - size.width * 0.30,
          cy - size.height * 0.35,
          cx - size.width * 0.15,
          cy - size.height * 0.20,
        )
        ..close(),
      Path()
        ..moveTo(cx + size.width * 0.25, cy - size.height * 0.25)
        ..quadraticBezierTo(
          cx + size.width * 0.45,
          cy - size.height * 0.55,
          cx + size.width * 0.20,
          cy - size.height * 0.50,
        )
        ..quadraticBezierTo(
          cx + size.width * 0.30,
          cy - size.height * 0.35,
          cx + size.width * 0.15,
          cy - size.height * 0.20,
        )
        ..close(),
    ]) {
      canvas.drawPath(horn, Paint()..color = const Color(0xFF1A1A1A));
    }

    for (final offset in [
      Offset(cx - size.width * 0.13, cy - size.height * 0.05),
      Offset(cx + size.width * 0.13, cy - size.height * 0.05),
    ]) {
      canvas.drawCircle(offset, 10, Paint()..color = Colors.white);
      canvas.drawCircle(offset, 5, Paint()..color = Colors.black);
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy + size.height * 0.15),
          width: size.width * 0.35,
          height: size.height * 0.20,
        ),
        const Radius.circular(20),
      ),
      Paint()..color = const Color(0xFF3D2B1F),
    );

    for (final nx in [cx - size.width * 0.08, cx + size.width * 0.08]) {
      canvas.drawCircle(
        Offset(nx, cy + size.height * 0.16),
        5,
        Paint()..color = const Color(0xFF1A0A00),
      );
    }
  }

  @override
  bool shouldRepaint(oldDelegate) => false;
}
