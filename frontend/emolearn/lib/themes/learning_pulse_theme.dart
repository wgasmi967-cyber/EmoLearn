import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ══════════════════════════════════════════════════════════════════════════
// LEARNING PULSE THEME — Colors, Typography, Tokens
// ══════════════════════════════════════════════════════════════════════════

class LPColors {
  static const paper = Color(0xFFFAF8F3);
  static const cardBg = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1A1916);
  static const ink2 = Color(0xFF3D3B36);
  static const muted = Color(0xFF7A786F);
  static const line = Color(0xFFEBE6D8);

  static const greenDeep = Color(0xFF163722);
  static const green = Color(0xFF1F4A2E);
  static const green2 = Color(0xFF2D6A41);
  static const greenSoft = Color(0xFFE8EFE6);
  static const greenInk = Color(0xFF0F2A1B);
  static const greenAccent = Color(0xFFA8D89C);

  static const amber = Color(0xFFB8631A);
  static const amberSoft = Color(0xFFF6E7D2);
  static const blueSoft = Color(0xFFDBE6EE);
  static const blueInk = Color(0xFF2F4A63);
  static const roseSoft = Color(0xFFF1DCDB);
  static const roseInk = Color(0xFF7A3F3E);
  static const lilacSoft = Color(0xFFE7E2EF);
  static const lilacInk = Color(0xFF4C3F6B);
  static const tealSoft = Color(0xFFD9E8E5);
  static const tealInk = Color(0xFF2C5A52);
}

class LPText {
  static TextStyle base({
    double size = 14,
    FontWeight w = FontWeight.w400,
    Color color = LPColors.ink,
    double? letter,
    double? height,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: w,
      color: color,
      letterSpacing: letter,
      height: height,
    );
  }

  static TextStyle mono({
    double size = 11,
    FontWeight w = FontWeight.w400,
    Color color = LPColors.muted,
    double letter = 1.4,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      fontWeight: w,
      color: color,
      letterSpacing: letter,
    );
  }
}

// Utility for number formatting
String formatNumber(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
}

// Utility for time formatting
String formatTime(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$hh:$mm:$ss';
}

// Tone color mapping
const tonePairMap = {
  'green': [LPColors.greenSoft, LPColors.greenInk],
  'amber': [LPColors.amberSoft, LPColors.amber],
  'blue': [LPColors.blueSoft, LPColors.blueInk],
  'lilac': [LPColors.lilacSoft, LPColors.lilacInk],
  'rose': [LPColors.roseSoft, LPColors.roseInk],
  'teal': [LPColors.tealSoft, LPColors.tealInk],
};
