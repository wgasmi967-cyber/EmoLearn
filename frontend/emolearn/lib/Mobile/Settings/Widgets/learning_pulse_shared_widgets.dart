import 'package:flutter/material.dart';
import '../../../themes/learning_pulse_theme.dart';

// ══════════════════════════════════════════════════════════════════════════
// SHARED WIDGETS — Top Bar, Section Headers, Buttons
// ══════════════════════════════════════════════════════════════════════════

class LPTopBar extends StatelessWidget {
  final String title;
  final String? eyebrow;
  final IconData trailing;
  final bool showBack;
  final VoidCallback? onTrailing;

  const LPTopBar({
    super.key,
    required this.title,
    this.eyebrow,
    this.trailing = Icons.more_horiz,
    this.showBack = true,
    this.onTrailing,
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
              onTap: () => Navigator.maybePop(context),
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
                if (eyebrow != null) const SizedBox(height: 2),
                Text(
                  title,
                  style: LPText.base(
                    size: 22,
                    w: FontWeight.w700,
                    letter: -0.5,
                  ),
                ),
              ],
            ),
          ),
          _IconButtonBox(icon: trailing, onTap: onTrailing ?? () {}),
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
                  w: FontWeight.w600,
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
  final EdgeInsetsGeometry padding;

  const LPCard({
    super.key,
    required this.title,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: LPColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LPColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: LPText.base(
              size: 11,
              w: FontWeight.w700,
              letter: 0.8,
              color: LPColors.muted,
            ),
          ),
          const SizedBox(height: 10),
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
        borderRadius: BorderRadius.circular(999),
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
