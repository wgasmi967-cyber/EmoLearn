import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_navigation_service.dart';

class NotificationPopupService extends ChangeNotifier {
  NotificationPopupService._();

  static final NotificationPopupService instance = NotificationPopupService._();

  OverlayEntry? _currentEntry;
  final List<_QueuedNotificationPopup> _queue = [];
  bool _isShowing = false;

  bool get isShowing => _isShowing;

  void show({
    required Widget logo,
    required String title,
    required String description,
    String? label,
  }) {
    if (_isShowing) {
      _queue.add(
        _QueuedNotificationPopup(
          logo: logo,
          title: title,
          description: description,
          label: label,
        ),
      );
      return;
    }

    final navigatorState = appNavigatorKey.currentState;
    final context = appNavigatorKey.currentContext;
    final overlay =
        navigatorState?.overlay ??
        (context != null ? Overlay.of(context, rootOverlay: true) : null);
    if (overlay == null) return;

    _isShowing = true;
    notifyListeners();

    _currentEntry = OverlayEntry(
      builder: (_) => _NotificationPopupOverlay(
        logo: logo,
        title: title,
        description: description,
        label: label,
        onDismissed: _dismissCurrent,
      ),
    );

    overlay.insert(_currentEntry!);
  }

  void _dismissCurrent() {
    _currentEntry?.remove();
    _currentEntry = null;
    _isShowing = false;
    notifyListeners();

    if (_queue.isEmpty) return;
    final next = _queue.removeAt(0);
    Future.microtask(() {
      show(
        logo: next.logo,
        title: next.title,
        description: next.description,
        label: next.label,
      );
    });
  }
}

class _QueuedNotificationPopup {
  final Widget logo;
  final String title;
  final String description;
  final String? label;

  const _QueuedNotificationPopup({
    required this.logo,
    required this.title,
    required this.description,
    required this.label,
  });
}

class _NotificationPopupOverlay extends StatefulWidget {
  final Widget logo;
  final String title;
  final String description;
  final String? label;
  final VoidCallback onDismissed;

  const _NotificationPopupOverlay({
    required this.logo,
    required this.title,
    required this.description,
    required this.label,
    required this.onDismissed,
  });

  @override
  State<_NotificationPopupOverlay> createState() =>
      _NotificationPopupOverlayState();
}

class _NotificationPopupOverlayState extends State<_NotificationPopupOverlay>
    with TickerProviderStateMixin {
  static const Duration _displayDuration = Duration(seconds: 10);
  static const double _dragDismissThreshold = -40;

  late final AnimationController _slideController;
  late final AnimationController _countdownController;
  Timer? _dismissTimer;
  Timer? _secondTimer;
  int _remainingSeconds = 10;
  double _dragOffset = 0;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _countdownController = AnimationController(
      vsync: this,
      duration: _displayDuration,
    );

    _slideController.forward();
    _countdownController.forward();
    _dismissTimer = Timer(_displayDuration, _dismiss);
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _dismissed) {
        timer.cancel();
        return;
      }

      if (_remainingSeconds <= 1) {
        setState(() => _remainingSeconds = 0);
        timer.cancel();
        return;
      }

      setState(() => _remainingSeconds -= 1);
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _secondTimer?.cancel();
    _slideController.dispose();
    _countdownController.dispose();
    super.dispose();
  }

  Future<void> _dismiss() async {
    if (_dismissed) return;
    _dismissed = true;
    if (mounted) {
      await _slideController.reverse();
    }
    widget.onDismissed();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_dismissed) return;
    if (details.delta.dy >= 0) return;

    setState(() {
      _dragOffset = (_dragOffset + details.delta.dy).clamp(-120.0, 0.0);
    });

    if (_dragOffset <= _dragDismissThreshold) {
      _dismiss();
    }
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_dismissed) return;
    if (_dragOffset <= _dragDismissThreshold) {
      _dismiss();
      return;
    }

    setState(() => _dragOffset = 0);
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final topInset = mediaQuery.padding.top + 8;

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          Positioned(
            top: topInset,
            left: 12,
            right: 12,
            child: AnimatedBuilder(
              animation: _slideController,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(
                    0,
                    -96 * (1 - _slideController.value) + _dragOffset,
                  ),
                  child: child,
                );
              },
              child: GestureDetector(
                onVerticalDragUpdate: _handleDragUpdate,
                onVerticalDragEnd: _handleDragEnd,
                child: Transform.translate(
                  offset: Offset(0, _dragOffset),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(
                              color: const Color(0xFFEAEBF2),
                              width: 0.5,
                            ),
                          ),
                          child: _PopupContent(
                            logo: widget.logo,
                            title: widget.title,
                            description: widget.description,
                            label: widget.label,
                            countdown: _countdownController,
                            remainingSeconds: _remainingSeconds,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PopupContent extends StatelessWidget {
  final Widget logo;
  final String title;
  final String description;
  final String? label;
  final AnimationController countdown;
  final int remainingSeconds;

  const _PopupContent({
    required this.logo,
    required this.title,
    required this.description,
    required this.label,
    required this.countdown,
    required this.remainingSeconds,
  });

  @override
  Widget build(BuildContext context) {
    const primaryPurple = Color(0xFF7F77DD);
    const tintedPurple = Color(0xFFEEEDFE);
    const lightGrey = Color(0xFFF1F2F7);
    const darkText = Color(0xFF1A1A2E);
    const mutedText = Color(0xFF8C90A8);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 1,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                Color(0x667F77DD),
                Colors.transparent,
              ],
              stops: [0.0, 0.4, 1.0],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: tintedPurple,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    alignment: Alignment.center,
                    child: SizedBox(width: 24, height: 24, child: logo),
                  ),
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD4537E),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label?.toUpperCase() ?? 'NOTIFICATION',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF8E8FA4),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: darkText,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: mutedText,
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
                    child: AnimatedBuilder(
                      animation: countdown,
                      builder: (context, child) {
                        final progress = 1 - countdown.value;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size.square(30),
                              painter: _RingPainter(
                                progress: progress,
                                trackColor: const Color(0xFFF0EFF9),
                                activeColor: primaryPurple,
                              ),
                            ),
                            Text(
                              '$remainingSeconds',
                              style: const TextStyle(
                                color: darkText,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tintedPurple,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'New',
                      style: TextStyle(
                        color: primaryPurple,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color activeColor;

  _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 2;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = trackColor;
    final activePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = activeColor;

    canvas.drawCircle(center, radius, trackPaint);

    final rect = Rect.fromCircle(center: center, radius: radius);
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(rect, startAngle, sweepAngle, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.activeColor != activeColor;
  }
}
