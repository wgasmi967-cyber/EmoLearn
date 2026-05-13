import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/emo_anim_config.dart';

class CharacterAnimator extends StatefulWidget {
  final String state;
  final EmoAnimConfig animConfig;
  final Widget child;

  const CharacterAnimator({
    super.key,
    required this.state,
    required this.animConfig,
    required this.child,
  });

  @override
  State<CharacterAnimator> createState() => _CharacterAnimatorState();
}

class _CharacterAnimatorState extends State<CharacterAnimator> with TickerProviderStateMixin {
  late final AnimationController _idleController;
  late final AnimationController _actionController;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat(reverse: true);
    _actionController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _playForState(widget.state);
  }

  @override
  void didUpdateWidget(covariant CharacterAnimator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state || oldWidget.animConfig != widget.animConfig) {
      _playForState(widget.state);
    }
  }

  void _playForState(String state) {
    if (_isLoopingState(state)) {
      _actionController.stop();
      return;
    }
    _actionController.forward(from: 0);
  }

  bool _isLoopingState(String state) {
    return state == 'idle' || state == 'thinking' || state == 'loading' || state == 'timeWarning' || state == 'thinking_deep';
  }

  @override
  void dispose() {
    _idleController.dispose();
    _actionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_idleController, _actionController]),
      builder: (context, _) {
        final amplitude = widget.animConfig.amplitudeMultiplier;
        final speed = widget.animConfig.speedMultiplier;
        final idlePhase = _idleController.value * math.pi * 2 * speed;
        final idleDy = math.sin(idlePhase) * 3 * amplitude;
        final idleScale = 1.0 + math.sin(idlePhase) * 0.01 * amplitude;

        double dx = 0;
        double dy = idleDy;
        double rotation = 0;
        double scale = idleScale;

        final t = Curves.easeOut.transform(_actionController.value.clamp(0.0, 1.0));
        switch (widget.state) {
          case 'correct':
            dy += -math.sin(t * math.pi) * 46 * amplitude;
            scale = 1.0 + math.sin(t * math.pi) * 0.15 * amplitude;
            break;
          case 'wrong':
            dx += math.sin(t * math.pi * 8) * 12 * amplitude;
            rotation = math.sin(t * math.pi * 2) * 0.06;
            break;
          case 'levelUp':
            dy += -math.sin(t * math.pi) * 38 * amplitude;
            rotation = t * math.pi * 2;
            scale = 1.0 + math.sin(t * math.pi) * 0.3 * amplitude;
            break;
          case 'streak':
            dy += -math.sin(t * math.pi * 4) * 18 * amplitude;
            break;
          case 'greeting':
            rotation = math.sin(t * math.pi * 2) * 0.08;
            dx += math.sin(t * math.pi * 2) * 2;
            break;
          case 'celebrating':
            rotation = math.sin(t * math.pi * 4) * 0.12;
            dy += -math.sin(t * math.pi * 2) * 22 * amplitude;
            scale = 1.0 + math.sin(t * math.pi * 2) * 0.12 * amplitude;
            break;
          case 'loading':
            rotation = _actionController.value * math.pi * 2;
            break;
          case 'timeWarning':
            dx += math.sin(t * math.pi * 12) * 4 * amplitude;
            break;
          case 'thinking_deep':
            rotation = math.sin(t * math.pi * 2) * 0.05;
            dx += math.sin(t * math.pi * 2) * 1.5;
            break;
          case 'thinking':
            rotation = math.sin(idlePhase) * 0.03;
            break;
        }

        return Transform.translate(
          offset: Offset(dx, dy),
          child: Transform.rotate(
            angle: rotation,
            child: Transform.scale(
              scale: scale,
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
