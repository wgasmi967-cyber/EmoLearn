import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/character_model.dart';
import '../models/emo_anim_config.dart';
import '../painters/accessories_painter.dart';
import '../painters/body_painter.dart';
import '../painters/face_painter.dart';
import '../painters/hair_painter.dart';
import '../painters/head_painter.dart';
import '../painters/shoes_painter.dart';
import '../painters/suit_painter.dart';
import '../painters/wing_painter.dart';
import 'character_animator.dart';
import '../providers/character_provider.dart';

enum CharacterAnimationState {
  idle,
  thinking,
  correct,
  wrong,
  levelUp,
  streak,
  timeWarning,
  loading,
  greeting,
  celebrating,
  thinkingDeep,
}

class CharacterWidget extends StatefulWidget {
  final CharacterModel model;
  final CharacterAnimationState state;
  final double size;
  final bool showName;
  final VoidCallback? onTap;

  const CharacterWidget({
    super.key,
    required this.model,
    required this.state,
    this.size = 150,
    this.showName = false,
    this.onTap,
  });

  static Widget fromContext({
    required CharacterAnimationState state,
    double size = 150,
    bool showName = false,
    VoidCallback? onTap,
    Key? key,
  }) {
    return _CharacterWidgetFromContext(
      key: key,
      state: state,
      size: size,
      showName: showName,
      onTap: onTap,
    );
  }

  @override
  State<CharacterWidget> createState() => _CharacterWidgetState();
}

class _CharacterWidgetState extends State<CharacterWidget> {
  @override
  Widget build(BuildContext context) {
    final config =
        builtInEmoAnimConfigs[widget.model.emoId] ?? const EmoAnimConfig();
    final animationState = _animationStateName(widget.state);

    final character = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(painter: ShoesPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(painter: BodyPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(painter: SuitPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(painter: HeadPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: FacePainter(widget.model, animationState),
            ),
          ),
          Positioned.fill(
            child: CustomPaint(painter: HairPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(painter: AccessoriesPainter(widget.model)),
          ),
          Positioned.fill(
            child: CustomPaint(
              painter: WingPainter(widget.model, animationState),
            ),
          ),
        ],
      ),
    );

    final wrapped = CharacterAnimator(
      state: animationState,
      animConfig: config,
      child: character,
    );

    return GestureDetector(
      onTap: widget.onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RepaintBoundary(child: wrapped),
          if (widget.showName) ...[
            const SizedBox(height: 8),
            Text(
              widget.model.characterName,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
    );
  }

  String _animationStateName(CharacterAnimationState state) {
    switch (state) {
      case CharacterAnimationState.thinking:
        return 'thinking';
      case CharacterAnimationState.correct:
        return 'correct';
      case CharacterAnimationState.wrong:
        return 'wrong';
      case CharacterAnimationState.levelUp:
        return 'levelUp';
      case CharacterAnimationState.streak:
        return 'streak';
      case CharacterAnimationState.timeWarning:
        return 'timeWarning';
      case CharacterAnimationState.loading:
        return 'loading';
      case CharacterAnimationState.greeting:
        return 'greeting';
      case CharacterAnimationState.celebrating:
        return 'celebrating';
      case CharacterAnimationState.thinkingDeep:
        return 'thinking_deep';
      case CharacterAnimationState.idle:
        return 'idle';
    }
  }
}

class _CharacterWidgetFromContext extends StatelessWidget {
  final CharacterAnimationState state;
  final double size;
  final bool showName;
  final VoidCallback? onTap;

  const _CharacterWidgetFromContext({
    super.key,
    required this.state,
    required this.size,
    required this.showName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<CharacterProvider>(
      builder: (context, provider, child) {
        return CharacterWidget(
          model: provider.model,
          state: state,
          size: size,
          showName: showName,
          onTap: onTap,
        );
      },
    );
  }
}
