import 'package:flutter/material.dart';
import 'character_model.dart';
import 'emo_anim_config.dart';

class EmoPreset {
  final String id;
  final String name;
  final String description;
  final CharacterModel model;
  final EmoAnimConfig animConfig;
  final bool isBuiltIn;

  const EmoPreset({
    required this.id,
    required this.name,
    required this.description,
    required this.model,
    required this.animConfig,
    this.isBuiltIn = true,
  });

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'description': description,
      'isBuiltIn': isBuiltIn,
      'modelJson': model.toJson(),
      'createdAt': DateTime.now().toIso8601String(),
      'lastUsedAt': DateTime.now().toIso8601String(),
    };
  }
}

final List<EmoPreset> builtInEmos = [
  EmoPreset(
    id: 'classic_pro',
    name: 'Classic Pro',
    description: 'Default calm professional.',
    model: CharacterModel(
      hairStyle: 'tuft',
      eyeStyle: 'simple_dots',
      suitStyle: 'business',
      suitColor: Color(0xFF1E3A8A),
      beakColor: 'yellow',
      emoId: 'classic_pro',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(),
  ),
  EmoPreset(
    id: 'fired_up',
    name: 'Fired Up',
    description: 'Fast, bold, intense.',
    model: CharacterModel(
      hairStyle: 'spiky',
      eyeStyle: 'cool_squint',
      suitStyle: 'business',
      suitColor: Color(0xFFB91C1C),
      tieColor: Color(0xFFF97316),
      beakColor: 'orange',
      emoId: 'fired_up',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(
      speedMultiplier: 1.4,
      amplitudeMultiplier: 1.3,
      primaryCurve: Curves.bounceOut,
    ),
  ),
  EmoPreset(
    id: 'chill_wave',
    name: 'Chill Wave',
    description: 'Slow, lazy, laid-back.',
    model: CharacterModel(
      hairStyle: 'none',
      eyeStyle: 'sleepy',
      suitStyle: 'hoodie',
      suitColor: Color(0xFF0F766E),
      hasHat: true,
      hatStyle: 'beanie',
      hatColor: Color(0xFF115E59),
      emoId: 'chill_wave',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(speedMultiplier: 0.7, amplitudeMultiplier: 0.7),
  ),
  EmoPreset(
    id: 'genius_mode',
    name: 'Genius Mode',
    description: 'Thoughtful and sharp.',
    model: CharacterModel(
      hairStyle: 'side_part',
      eyeStyle: 'glasses_nerd',
      suitStyle: 'tuxedo',
      suitColor: Color(0xFF4B5563),
      hasBadge: true,
      badgeLevel: 3,
      emoId: 'genius_mode',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(speedMultiplier: 0.9, amplitudeMultiplier: 0.85),
  ),
  EmoPreset(
    id: 'champion',
    name: 'Champion',
    description: 'Big win energy.',
    model: CharacterModel(
      hairStyle: 'tuft',
      eyeStyle: 'star_eyes',
      suitStyle: 'tuxedo',
      suitColor: Color(0xFFD4AF37),
      hatStyle: 'crown',
      hasHat: true,
      hasBadge: true,
      badgeLevel: 5,
      emoId: 'champion',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(
      speedMultiplier: 1.1,
      amplitudeMultiplier: 1.5,
      primaryCurve: Curves.elasticOut,
      showConfetti: true,
      confettiColor: Color(0xFFFFD700),
    ),
  ),
  EmoPreset(
    id: 'night_owl',
    name: 'Night Owl',
    description: 'Dark-mode friendly.',
    model: CharacterModel(
      hairStyle: 'long_back',
      eyeStyle: 'heart_eyes',
      suitStyle: 'business',
      suitColor: Color(0xFF111827),
      hasSunglasses: true,
      sunglassesStyle: 'star',
      emoId: 'night_owl',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(speedMultiplier: 0.9, amplitudeMultiplier: 0.95),
  ),
  EmoPreset(
    id: 'street_style',
    name: 'Street Style',
    description: 'Bouncy and energetic.',
    model: CharacterModel(
      hairStyle: 'mohawk',
      eyeStyle: 'big_round',
      suitStyle: 'sporty',
      shoeStyle: 'sneakers',
      hasSunglasses: true,
      sunglassesStyle: 'aviator',
      emoId: 'street_style',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(speedMultiplier: 1.2, amplitudeMultiplier: 1.15),
  ),
  EmoPreset(
    id: 'kawaii_soft',
    name: 'Kawaii Soft',
    description: 'Cute and soft.',
    model: CharacterModel(
      hairStyle: 'curly',
      eyeStyle: 'heart_eyes',
      suitStyle: 'casual_open',
      suitColor: Color(0xFFF9A8D4),
      tieStyle: 'bow_tie',
      hasHat: true,
      hatStyle: 'crown',
      emoId: 'kawaii_soft',
      lastModified: DateTime.fromMillisecondsSinceEpoch(0),
    ),
    animConfig: EmoAnimConfig(
      speedMultiplier: 0.95,
      amplitudeMultiplier: 1.0,
      showConfetti: true,
      confettiColor: Color(0xFFFFB6C1),
    ),
  ),
];
