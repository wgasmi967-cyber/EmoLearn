import 'dart:ui';
import 'package:flutter/material.dart';

/// A full-screen blurred popup shown when the user answers incorrectly.
/// Usage:
///   showDialog(
///     context: context,
///     barrierDismissible: false,
///     builder: (_) => IncorrectPopup(
///       onRetry: () { /* reset question state */ },
///     ),
///   );
class IncorrectPopup extends StatefulWidget {
  final Future<void> Function()? onRetry;
  final Future<void> Function()? onSkip;

  const IncorrectPopup({super.key, this.onRetry, this.onSkip});

  @override
  State<IncorrectPopup> createState() => _IncorrectPopupState();
}

class _IncorrectPopupState extends State<IncorrectPopup>
    with TickerProviderStateMixin {
  late AnimationController _entryController;
  late AnimationController _pulseController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;
  late Animation<double> _shakeAnim;
  late Animation<double> _glowAnim;
  final bool _isWaiting = false;

  @override
  void initState() {
    super.initState();

    // Entry animation
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();

    _scaleAnim = CurvedAnimation(
      parent: _entryController,
      curve: Curves.elasticOut,
    );

    _fadeAnim = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.4, curve: Curves.easeIn),
    );

    // Shake animation on the icon
    _shakeAnim =
        TweenSequence([
          TweenSequenceItem(tween: Tween(begin: 0.0, end: -8.0), weight: 1),
          TweenSequenceItem(tween: Tween(begin: -8.0, end: 8.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: 8.0, end: -6.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: -6.0, end: 6.0), weight: 2),
          TweenSequenceItem(tween: Tween(begin: 6.0, end: 0.0), weight: 1),
        ]).animate(
          CurvedAnimation(
            parent: _entryController,
            curve: const Interval(0.3, 1.0),
          ),
        );

    // Pulse glow
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _glowAnim = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Scaffold(
          backgroundColor: Colors.black.withOpacity(0.45),
          body: Center(
            child: ScaleTransition(
              scale: _scaleAnim,
              child: _IncorrectCard(
                shakeAnim: _shakeAnim,
                glowAnim: _glowAnim,
                onNext: () async {
                  await widget.onSkip?.call();
                  if (mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IncorrectCard extends StatefulWidget {
  final Animation<double> shakeAnim;
  final Animation<double> glowAnim;
  final Future<void> Function() onNext;

  const _IncorrectCard({
    required this.shakeAnim,
    required this.glowAnim,
    required this.onNext,
  });

  @override
  State<_IncorrectCard> createState() => _IncorrectCardState();
}

class _IncorrectCardState extends State<_IncorrectCard> {
  bool _isWaiting = false;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return CustomPaint(
      painter: _CornerRibbonPainter(accentColor: const Color(0xFFDC2626)),
      child: Container(
        width: size.width * 0.85,
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Shaking red icon with glow ──
              AnimatedBuilder(
                animation: Listenable.merge([widget.shakeAnim, widget.glowAnim]),
                builder: (_, _) => Transform.translate(
                  offset: Offset(widget.shakeAnim.value, 0),
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFDC2626).withOpacity(0.10),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFFEF4444,
                          ).withOpacity(widget.glowAnim.value * 0.75),
                          blurRadius: 38 * widget.glowAnim.value,
                          spreadRadius: 6 * widget.glowAnim.value,
                        ),
                        BoxShadow(
                          color: const Color(
                            0xFFFCA5A5,
                          ).withOpacity(widget.glowAnim.value * 0.4),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.cancel_rounded,
                      color: Color(0xFFDC2626),
                      size: 72,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // ── Title ──
              const Text(
                'Incorrect!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFB91C1C),
                  letterSpacing: 0.5,
                ),
              ),

              const SizedBox(height: 12),

              // ── Subtitle ──
              const Text(
                "Oops! That wasn't quite right.\nDon't give up — keep going!",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: Color(0xFF6B7280),
                ),
              ),

              const SizedBox(height: 36),

              // ── Next button ──
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isWaiting
                      ? null
                      : () async {
                          setState(() => _isWaiting = true);
                          try {
                            await widget.onNext();
                          } finally {
                            if (mounted) {
                              setState(() => _isWaiting = false);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    elevation: 4,
                    shadowColor: const Color(0xFFDC2626).withOpacity(0.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isWaiting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Next',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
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

// ── Reusable corner ribbon painter (red theme) ──
class _CornerRibbonPainter extends CustomPainter {
  final Color accentColor;
  _CornerRibbonPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(24),
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..color = Colors.black.withOpacity(0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawRRect(rect, Paint()..color = Colors.white);

    const s1 = 120.0, s2 = 80.0, s3 = 50.0;

    void drawTriangle(Offset a, Offset b, Offset c, Paint p) {
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(c.dx, c.dy)
          ..close(),
        p,
      );
    }

    final light = Paint()..color = accentColor.withOpacity(0.20);
    final mid = Paint()..color = accentColor.withOpacity(0.45);
    final dark = Paint()..color = accentColor;

    drawTriangle(Offset.zero, Offset(s1, 0), Offset(0, s1), light);
    drawTriangle(Offset.zero, Offset(s2, 0), Offset(0, s2), mid);
    drawTriangle(Offset.zero, Offset(s3, 0), Offset(0, s3), dark);

    final br = Offset(size.width, size.height);
    drawTriangle(
      br,
      Offset(size.width - s1, size.height),
      Offset(size.width, size.height - s1),
      light,
    );
    drawTriangle(
      br,
      Offset(size.width - s2, size.height),
      Offset(size.width, size.height - s2),
      mid,
    );
    drawTriangle(
      br,
      Offset(size.width - s3, size.height),
      Offset(size.width, size.height - s3),
      dark,
    );

    canvas.drawRRect(
      rect,
      Paint()
        ..color = accentColor.withOpacity(0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_) => false;
}
