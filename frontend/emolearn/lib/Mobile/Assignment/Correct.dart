import 'dart:ui';
import 'package:flutter/material.dart';

/// A full-screen blurred popup shown when the user answers correctly.
/// Usage:
///   showDialog(
///     context: context,
///     barrierDismissible: false,
///     builder: (_) => const CorrectPopup(),
///   );
class CorrectPopup extends StatefulWidget {
  final Future<void> Function()? onContinue;

  const CorrectPopup({super.key, this.onContinue});

  @override
  State<CorrectPopup> createState() => _CorrectPopupState();
}

class _CorrectPopupState extends State<CorrectPopup>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _glowController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;
  late Animation<double> _glowAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _scaleAnim = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);

    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.5, curve: Curves.easeIn),
    );

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _glowAnim = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.6, end: 1.0), weight: 1),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.6), weight: 1),
    ]).animate(_glowController);
  }

  @override
  void dispose() {
    _controller.dispose();
    _glowController.dispose();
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
              child: _PopupCard(
                glowAnim: _glowAnim,
                onContinue: () async {
                  await widget.onContinue?.call();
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

class _PopupCard extends StatefulWidget {
  final Animation<double> glowAnim;
  final Future<void> Function() onContinue;

  const _PopupCard({required this.glowAnim, required this.onContinue});

  @override
  State<_PopupCard> createState() => _PopupCardState();
}

class _PopupCardState extends State<_PopupCard> {
  bool _isWaiting = false;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return CustomPaint(
      painter: _CornerRibbonPainter(accentColor: const Color(0xFF16A34A)),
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
              // ── Shining green icon ──
              AnimatedBuilder(
                animation: widget.glowAnim,
                builder: (_, _) => Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF16A34A).withOpacity(0.12),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(
                          0xFF22C55E,
                        ).withOpacity(widget.glowAnim.value * 0.8),
                        blurRadius: 40 * widget.glowAnim.value,
                        spreadRadius: 8 * widget.glowAnim.value,
                      ),
                      BoxShadow(
                        color: const Color(
                          0xFF86EFAC,
                        ).withOpacity(widget.glowAnim.value * 0.5),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF22C55E),
                    size: 72,
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // ── Title ──
              const Text(
                'Correct!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF15803D),
                  letterSpacing: 0.5,
                ),
              ),

              const SizedBox(height: 12),

              // ── Subtitle ──
              Text(
                'Great job! You answered\nthe question correctly.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Colors.grey.shade700,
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
                            await widget.onContinue();
                          } finally {
                            if (mounted) {
                              setState(() => _isWaiting = false);
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 4,
                    shadowColor: const Color(0xFF16A34A).withOpacity(0.5),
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

// ── Reusable corner ribbon painter (green theme) ──
class _CornerRibbonPainter extends CustomPainter {
  final Color accentColor;
  _CornerRibbonPainter({required this.accentColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(24),
    );

    // Shadow
    canvas.drawRRect(
      rect,
      Paint()
        ..color = Colors.black.withOpacity(0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    // White card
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

    // Top-left
    drawTriangle(Offset.zero, Offset(s1, 0), Offset(0, s1), light);
    drawTriangle(Offset.zero, Offset(s2, 0), Offset(0, s2), mid);
    drawTriangle(Offset.zero, Offset(s3, 0), Offset(0, s3), dark);

    // Bottom-right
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

    // Border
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
