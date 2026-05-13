import 'package:flutter/material.dart';
import '../../character/models/character_model.dart';
import '../../character/widgets/character_widget.dart';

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
  CharacterAnimationState _mapState(QuizEmotionState state) {
    switch (state) {
      case QuizEmotionState.thinking:
        return CharacterAnimationState.thinking;
      case QuizEmotionState.hint:
        return CharacterAnimationState.greeting;
      case QuizEmotionState.happy:
        return CharacterAnimationState.correct;
      case QuizEmotionState.angry:
        return CharacterAnimationState.wrong;
    }
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return CharacterWidget(
      model: CharacterModel.defaultClassicPro(),
      state: _mapState(widget.state),
      size: widget.size,
    );
  }
}

// Legacy alias for backward compatibility
@Deprecated('Use AnimatedMascotWidget instead')
class EmotionStateWidget extends AnimatedMascotWidget {
  const EmotionStateWidget({super.key, required super.state, super.size = 120});
}
