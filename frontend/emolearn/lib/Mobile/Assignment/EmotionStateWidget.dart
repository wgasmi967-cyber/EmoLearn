import 'package:flutter/material.dart';

enum QuizEmotionState { thinking, hint, happy, angry }

class EmotionStateWidget extends StatefulWidget {
  final QuizEmotionState state;
  final double size;

  const EmotionStateWidget({super.key, required this.state, this.size = 120});

  @override
  State<EmotionStateWidget> createState() => _EmotionStateWidgetState();
}

class _EmotionStateWidgetState extends State<EmotionStateWidget> {
  static const _assetMap = {
    QuizEmotionState.thinking: 'assets/images/emo/thinkingemo.png',
    QuizEmotionState.hint: 'assets/images/emo/hintemo.png',
    QuizEmotionState.happy: 'assets/images/emo/happyemo.png',
    QuizEmotionState.angry: 'assets/images/emo/angryemo.png',
  };

  bool _assetsPrecached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_assetsPrecached) return;

    for (final asset in _assetMap.values) {
      precacheImage(AssetImage(asset), context);
    }
    _assetsPrecached = true;
  }

  @override
  Widget build(BuildContext context) {
    final asset = _assetMap[widget.state]!;

    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) {
            return FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.0).animate(animation),
                child: child,
              ),
            );
          },
          child: Image.asset(
            asset,
            key: ValueKey<QuizEmotionState>(widget.state),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
    );
  }
}
