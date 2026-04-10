import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../HomeScreen.dart';

class MyText extends StatelessWidget {
  final Color color;
  final double size;
  final String text;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final double? letterSpacing;
  final TextAlign textAlign;

  const MyText({
    Key? key,
    required this.text,
    this.color = Colors.black,
    this.size = 16.0,
    this.fontWeight,
    this.fontStyle,
    this.letterSpacing,
    this.textAlign = TextAlign.left,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.orbitron(
        fontSize: size,
        fontWeight: fontWeight ?? FontWeight.w700,
        fontStyle: fontStyle ?? FontStyle.italic,
        color: color,
        letterSpacing: letterSpacing ?? 1.5,
      ),
      textAlign: textAlign,
    );
  }
}

// ─────────────────────────────────────────────────────
// Progress indicators
// ─────────────────────────────────────────────────────

class ProgressSection extends StatelessWidget {
  final Color color;
  final Color bgColor;
  final bool label;
  final double progress;

  const ProgressSection({
    required this.progress,
    this.color = Colors.purple,
    this.label = false,
    this.bgColor = Colors.pinkAccent,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Progress', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
              Text('$pct%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
            ],
          )
        else
          const SizedBox(),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: bgColor,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class CircularProgressSection extends StatelessWidget {
  final double progress;
  final Color color;
  final Color bgColor;
  final double size;
  final bool label;

  const CircularProgressSection({
    super.key,
    required this.progress,
    this.color = Colors.purple,
    this.bgColor = Colors.pinkAccent,
    this.size = 100,
    this.label = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (progress * 100).round();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 4,
              backgroundColor: bgColor,
              valueColor: AlwaysStoppedAnimation(color),
              strokeCap: StrokeCap.round,
            ),
          ),
          if (label)
            Text(
              '$pct%',
              style: TextStyle(fontSize: size * 0.20, fontWeight: FontWeight.w800, color: color),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// Course model
// ─────────────────────────────────────────────────────

enum CardAction { progress, button }

class Course {
  final String id;
  final String title;
  final String instructor;
  final String imageUrl;
  final CardAction action;
  final double? progress; // 0–1
  final String? badge;
  final Color? badgeColor;
  final String? buttonLabel;
  final bool buttonFilled;
  final bool isFavorite;

  const Course({
    required this.id,
    required this.title,
    required this.instructor,
    required this.imageUrl,
    required this.action,
    required this.isFavorite,
    this.progress,
    this.badge,
    this.badgeColor,
    this.buttonLabel,
    this.buttonFilled = true,
  });

  // ✅ copyWith is INSIDE the class — it can access all fields
  Course copyWith({bool? isFavorite}) {
    return Course(
      id: id,
      title: title,
      instructor: instructor,
      imageUrl: imageUrl,
      action: action,
      isFavorite: isFavorite ?? this.isFavorite,
      progress: progress,
      badge: badge,
      badgeColor: badgeColor,
      buttonLabel: buttonLabel,
      buttonFilled: buttonFilled,
    );
  }
}

// ─────────────────────────────────────────────────────
// CourseCard widget
// ─────────────────────────────────────────────────────

class CourseCard extends StatefulWidget {
  const CourseCard({required this.course, required this.onFavoriteToggle});

  final Course course;
  final Function(String courseId, bool isFavorite) onFavoriteToggle;

  @override
  State<CourseCard> createState() => CourseCardState();
}

class CourseCardState extends State<CourseCard> {
  bool _hovered = false;
  late bool _isFavorite;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.course.isFavorite;
  }

  // Sync if parent rebuilds with updated course data
  @override
  void didUpdateWidget(covariant CourseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.isFavorite != widget.course.isFavorite) {
      _isFavorite = widget.course.isFavorite;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.course;
    const onSurface = Colors.deepPurple;
    const surfaceContainerHigh = Color(0xFFEFDBFF);
    const primary = Colors.purple;

    return SizedBox(
      width: 300,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: onSurface.withOpacity(0.06),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: _hovered ? 1.08 : 1.0,
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      child: Image.network(
                        c.imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: surfaceContainerHigh),
                      ),
                    ),
                    // Favorite button (shown when badge is set — keep your existing logic)
                    if (c.badge != null)
                      Positioned(
                        top: 12,
                        right: 12,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: GestureDetector(
                                onTap: () {
                                  final newVal = !_isFavorite;
                                  setState(() => _isFavorite = newVal);
                                  widget.onFavoriteToggle(c.id, newVal);
                                },
                                child: Icon(
                                  _isFavorite ? Icons.favorite : Icons.favorite_border,
                                  color: _isFavorite ? Colors.redAccent : Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _hovered ? primary : onSurface,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Instructor: ${c.instructor}',
                        style: const TextStyle(fontSize: 14, color: Color(0xFF67537C)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      /*if (c.action == CardAction.progress && c.progress != null)
                        ProgressSection(progress: c.progress!)
                      else */if (c.action == CardAction.button && c.buttonLabel != null)
                        CardButton(label: c.buttonLabel!, filled: c.buttonFilled),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// CardButton — used inside CourseCard
// TODO: wire onPressed to actual course enrollment action
// ─────────────────────────────────────────────────────
class CardButton extends StatelessWidget {
  final String label;
  final bool filled;

  const CardButton({Key? key, required this.label, required this.filled}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      width: double.infinity,
      child: filled
          ? ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: Text(label),
            )
          : OutlinedButton(
              onPressed: () {},
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.deepPurple,
                side: const BorderSide(color: Colors.deepPurple),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(label),
            ),
    );
  }
}