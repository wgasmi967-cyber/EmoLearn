import 'dart:async';
import 'package:flutter/material.dart';

enum QuizEmotionState { thinking, hint, happy, angry }

// ── Enhanced Animated Mascot Widget ──────────────────────────────────
class AnimatedMascotWidget extends StatefulWidget {
  final QuizEmotionState state;
  final double size;
  final Duration floatingDuration;
  final double floatingDistance;

  const AnimatedMascotWidget({
    super.key,
    required this.state,
    this.size = 120,
    this.floatingDuration = const Duration(seconds: 3),
    this.floatingDistance = 12,
  });

  @override
  State<AnimatedMascotWidget> createState() => _AnimatedMascotWidgetState();
}

class _AnimatedMascotWidgetState extends State<AnimatedMascotWidget> {
  late QuizEmotionState _displayState;
  Timer? _stateTimer;

  @override
  void initState() {
    super.initState();
    _displayState = widget.state;
    _checkAndStartTimer();
  }

  @override
  void didUpdateWidget(AnimatedMascotWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) {
      setState(() {
        _displayState = widget.state;
      });
      _checkAndStartTimer();
    }
  }

  void _checkAndStartTimer() {
    _stateTimer?.cancel();
    if (_displayState == QuizEmotionState.angry) {
      _stateTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) {
          setState(() {
            _displayState = QuizEmotionState.thinking;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _stateTimer?.cancel();
    super.dispose();
  }

  String _getImagePath(QuizEmotionState state) {
    switch (state) {
      case QuizEmotionState.thinking:
        return 'assets/images/emo/thinkingemo.png';
      case QuizEmotionState.hint:
        return 'assets/images/emo/hintemo.png';
      case QuizEmotionState.happy:
        return 'assets/images/emo/happyemo.png';
      case QuizEmotionState.angry:
        return 'assets/images/emo/angryemo.png';
      default:
        return 'assets/images/emo/thinkingemo.png';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _getImagePath(_displayState),
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
    );
  }
}

// Legacy alias for backward compatibility
@Deprecated('Use AnimatedMascotWidget instead')
class EmotionStateWidget extends AnimatedMascotWidget {
  const EmotionStateWidget({super.key, required super.state, super.size = 120});
}
