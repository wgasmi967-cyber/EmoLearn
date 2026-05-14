// ─────────────────────────────────────────────────────────────────────────
// Learning Pulse — Flutter implementation
//
// Deps (pubspec.yaml):
//   flutter:
//     sdk: flutter
//   google_fonts: ^6.2.1
//
// Drop this file at lib/learning_pulse.dart and run `LearningPulseApp()` from
// main.dart, or paste sections into your existing app.
// ─────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ══════════════════════════════════════════════════════════════════════════
// THEME TOKENS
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

// ══════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ══════════════════════════════════════════════════════════════════════════

class LPTopBar extends StatelessWidget {
  final String title;
  final String? eyebrow;
  final IconData trailing;
  final bool showBack;
  final VoidCallback? onBack;
  const LPTopBar({
    super.key,
    required this.title,
    this.eyebrow,
    this.trailing = Icons.more_horiz,
    this.showBack = true,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
      child: Row(
        children: [
          if (showBack)
            _IconButtonBox(
              icon: Icons.arrow_back_ios_new,
              onTap: onBack ?? () => Navigator.maybePop(context),
            ),
          if (showBack) const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null)
                  Text(
                    eyebrow!,
                    style: LPText.base(size: 11, color: LPColors.muted),
                  ),
                Text(
                  title,
                  style: LPText.base(
                    size: 18,
                    w: FontWeight.w600,
                    letter: -0.5,
                  ),
                ),
              ],
            ),
          ),
          _IconButtonBox(icon: trailing, onTap: () {}),
        ],
      ),
    );
  }
}

class _IconButtonBox extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _IconButtonBox({required this.icon, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: LPColors.cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: LPColors.line),
        ),
        child: Icon(icon, size: 18, color: LPColors.ink),
      ),
    );
  }
}

class LPSectionHead extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const LPSectionHead({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: LPText.base(size: 13, w: FontWeight.w600),
            ),
          ),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                action!,
                style: LPText.base(
                  size: 12,
                  color: LPColors.green2,
                  w: FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class LPCard extends StatelessWidget {
  final String title;
  final Widget child;
  final EdgeInsets padding;
  const LPCard({
    super.key,
    required this.title,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: LPColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LPColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                title,
                style: LPText.base(size: 13, w: FontWeight.w600),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

class LPPill extends StatelessWidget {
  final String text;
  final Color? bgColor;
  final Color? textColor;
  const LPPill({super.key, required this.text, this.bgColor, this.textColor});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor ?? LPColors.greenSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: LPText.base(
          size: 11,
          w: FontWeight.w600,
          color: textColor ?? LPColors.greenInk,
        ),
      ),
    );
  }
}

class DottedBorder extends StatelessWidget {
  final Widget child;
  final Color color;
  const DottedBorder({super.key, required this.child, required this.color});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, style: BorderStyle.solid),
      ),
      child: child,
    );
  }
}

// Utility functions
String formatNumber(int num) {
  return num.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
}

String formatTime(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return '$hours:${minutes.toString().padLeft(2, '0')}';
}

final Map<String, List<Color>> tonePairMap = {
  'green': [LPColors.greenSoft, LPColors.greenInk],
  'amber': [LPColors.amberSoft, LPColors.amber],
  'blue': [LPColors.blueSoft, LPColors.blueInk],
  'lilac': [LPColors.lilacSoft, LPColors.lilacInk],
  'rose': [LPColors.roseSoft, LPColors.roseInk],
  'teal': [LPColors.tealSoft, LPColors.tealInk],
};
