import 'package:flutter/material.dart';

class CharacterModel {
  final String skinTone;
  final String hairStyle;
  final Color hairColor;
  final String eyeStyle;
  final String beakColor;
  final String suitStyle;
  final Color suitColor;
  final String tieStyle;
  final Color tieColor;
  final String shoeStyle;
  final Color shoeColor;
  final bool hasSunglasses;
  final String sunglassesStyle;
  final Color sunglassesColor;
  final bool hasHat;
  final String hatStyle;
  final Color hatColor;
  final bool hasBadge;
  final int badgeLevel;
  final String characterName;
  final String emoId;
  final DateTime lastModified;
  final bool isDefault;

  const CharacterModel({
    this.skinTone = 'classic_gray',
    this.hairStyle = 'tuft',
    this.hairColor = const Color(0xFF2F3A4A),
    this.eyeStyle = 'simple_dots',
    this.beakColor = 'yellow',
    this.suitStyle = 'business',
    this.suitColor = const Color(0xFF1E3A8A),
    this.tieStyle = 'classic_tie',
    this.tieColor = const Color(0xFFB91C1C),
    this.shoeStyle = 'classic_yellow',
    this.shoeColor = const Color(0xFFF59E0B),
    this.hasSunglasses = false,
    this.sunglassesStyle = 'aviator',
    this.sunglassesColor = const Color(0xFF111827),
    this.hasHat = false,
    this.hatStyle = 'none',
    this.hatColor = const Color(0xFF111827),
    this.hasBadge = false,
    this.badgeLevel = 1,
    this.characterName = 'Pingo',
    this.emoId = 'classic_pro',
    required this.lastModified,
    this.isDefault = true,
  });

  factory CharacterModel.defaultClassicPro() {
    return CharacterModel(lastModified: DateTime.now(), isDefault: true);
  }

  CharacterModel copyWith({
    String? skinTone,
    String? hairStyle,
    Color? hairColor,
    String? eyeStyle,
    String? beakColor,
    String? suitStyle,
    Color? suitColor,
    String? tieStyle,
    Color? tieColor,
    String? shoeStyle,
    Color? shoeColor,
    bool? hasSunglasses,
    String? sunglassesStyle,
    Color? sunglassesColor,
    bool? hasHat,
    String? hatStyle,
    Color? hatColor,
    bool? hasBadge,
    int? badgeLevel,
    String? characterName,
    String? emoId,
    DateTime? lastModified,
    bool? isDefault,
  }) {
    return CharacterModel(
      skinTone: skinTone ?? this.skinTone,
      hairStyle: hairStyle ?? this.hairStyle,
      hairColor: hairColor ?? this.hairColor,
      eyeStyle: eyeStyle ?? this.eyeStyle,
      beakColor: beakColor ?? this.beakColor,
      suitStyle: suitStyle ?? this.suitStyle,
      suitColor: suitColor ?? this.suitColor,
      tieStyle: tieStyle ?? this.tieStyle,
      tieColor: tieColor ?? this.tieColor,
      shoeStyle: shoeStyle ?? this.shoeStyle,
      shoeColor: shoeColor ?? this.shoeColor,
      hasSunglasses: hasSunglasses ?? this.hasSunglasses,
      sunglassesStyle: sunglassesStyle ?? this.sunglassesStyle,
      sunglassesColor: sunglassesColor ?? this.sunglassesColor,
      hasHat: hasHat ?? this.hasHat,
      hatStyle: hatStyle ?? this.hatStyle,
      hatColor: hatColor ?? this.hatColor,
      hasBadge: hasBadge ?? this.hasBadge,
      badgeLevel: badgeLevel ?? this.badgeLevel,
      characterName: characterName ?? this.characterName,
      emoId: emoId ?? this.emoId,
      lastModified: lastModified ?? this.lastModified,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'skinTone': skinTone,
      'hairStyle': hairStyle,
      'hairColor': hairColor.toARGB32(),
      'eyeStyle': eyeStyle,
      'beakColor': beakColor,
      'suitStyle': suitStyle,
      'suitColor': suitColor.toARGB32(),
      'tieStyle': tieStyle,
      'tieColor': tieColor.toARGB32(),
      'shoeStyle': shoeStyle,
      'shoeColor': shoeColor.toARGB32(),
      'hasSunglasses': hasSunglasses,
      'sunglassesStyle': sunglassesStyle,
      'sunglassesColor': sunglassesColor.toARGB32(),
      'hasHat': hasHat,
      'hatStyle': hatStyle,
      'hatColor': hatColor.toARGB32(),
      'hasBadge': hasBadge,
      'badgeLevel': badgeLevel,
      'characterName': characterName,
      'emoId': emoId,
      'lastModified': lastModified.toIso8601String(),
      'isDefault': isDefault,
    };
  }

  factory CharacterModel.fromJson(Map<String, dynamic> json) {
    Color readColor(String key, Color fallback) {
      final value = json[key];
      if (value is int) return Color(value);
      if (value is String) {
        final parsed = int.tryParse(value);
        if (parsed != null) return Color(parsed);
      }
      return fallback;
    }

    return CharacterModel(
      skinTone: json['skinTone']?.toString() ?? 'classic_gray',
      hairStyle: json['hairStyle']?.toString() ?? 'tuft',
      hairColor: readColor('hairColor', const Color(0xFF2F3A4A)),
      eyeStyle: json['eyeStyle']?.toString() ?? 'simple_dots',
      beakColor: json['beakColor']?.toString() ?? 'yellow',
      suitStyle: json['suitStyle']?.toString() ?? 'business',
      suitColor: readColor('suitColor', const Color(0xFF1E3A8A)),
      tieStyle: json['tieStyle']?.toString() ?? 'classic_tie',
      tieColor: readColor('tieColor', const Color(0xFFB91C1C)),
      shoeStyle: json['shoeStyle']?.toString() ?? 'classic_yellow',
      shoeColor: readColor('shoeColor', const Color(0xFFF59E0B)),
      hasSunglasses: json['hasSunglasses'] == true,
      sunglassesStyle: json['sunglassesStyle']?.toString() ?? 'aviator',
      sunglassesColor: readColor('sunglassesColor', const Color(0xFF111827)),
      hasHat: json['hasHat'] == true,
      hatStyle: json['hatStyle']?.toString() ?? 'none',
      hatColor: readColor('hatColor', const Color(0xFF111827)),
      hasBadge: json['hasBadge'] == true,
      badgeLevel: (json['badgeLevel'] as num?)?.toInt() ?? 1,
      characterName: json['characterName']?.toString() ?? 'Pingo',
      emoId: json['emoId']?.toString() ?? 'classic_pro',
      lastModified:
          DateTime.tryParse(json['lastModified']?.toString() ?? '') ??
          DateTime.now(),
      isDefault: json['isDefault'] == true,
    );
  }
}
