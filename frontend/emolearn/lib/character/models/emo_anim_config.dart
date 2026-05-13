import 'package:flutter/material.dart';

class EmoAnimConfig {
  final double speedMultiplier;
  final double amplitudeMultiplier;
  final Curve primaryCurve;
  final bool showConfetti;
  final Color confettiColor;

  const EmoAnimConfig({
    this.speedMultiplier = 1.0,
    this.amplitudeMultiplier = 1.0,
    this.primaryCurve = Curves.easeInOut,
    this.showConfetti = false,
    this.confettiColor = Colors.amber,
  });
}

const Map<String, EmoAnimConfig> builtInEmoAnimConfigs = {
  'classic_pro': EmoAnimConfig(),
  'fired_up': EmoAnimConfig(
    speedMultiplier: 1.4,
    amplitudeMultiplier: 1.3,
    primaryCurve: Curves.bounceOut,
  ),
  'chill_wave': EmoAnimConfig(speedMultiplier: 0.7, amplitudeMultiplier: 0.7),
  'genius_mode': EmoAnimConfig(speedMultiplier: 0.9, amplitudeMultiplier: 0.85),
  'champion': EmoAnimConfig(
    speedMultiplier: 1.1,
    amplitudeMultiplier: 1.5,
    primaryCurve: Curves.elasticOut,
    showConfetti: true,
    confettiColor: Colors.amber,
  ),
  'night_owl': EmoAnimConfig(speedMultiplier: 0.9, amplitudeMultiplier: 0.95),
  'street_style': EmoAnimConfig(
    speedMultiplier: 1.2,
    amplitudeMultiplier: 1.15,
  ),
  'kawaii_soft': EmoAnimConfig(
    speedMultiplier: 0.95,
    amplitudeMultiplier: 1.0,
    showConfetti: true,
    confettiColor: Color(0xFFFFB6C1),
  ),
};
