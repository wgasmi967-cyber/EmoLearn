import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class InAppNotificationHandler {
  static final InAppNotificationHandler _instance =
      InAppNotificationHandler._internal();

  factory InAppNotificationHandler() {
    return _instance;
  }

  InAppNotificationHandler._internal();

  final _messaging = FirebaseMessaging.instance;
  OverlayEntry? _currentOverlayEntry;

  /// Setup foreground notification listener
  void setupForegroundNotificationListener({required BuildContext context}) {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (kDebugMode) {
        print('🔔 Foreground message received:');
        print('Title: ${message.notification?.title}');
        print('Body: ${message.notification?.body}');
      }

      _showCustomBanner(
        context: context,
        title: message.notification?.title ?? 'Notification',
        body: message.notification?.body ?? '',
        data: message.data,
      );
    });
  }

  /// Display custom animated in-app banner
  void _showCustomBanner({
    required BuildContext context,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    // Remove existing banner if present
    _currentOverlayEntry?.remove();

    final overlay = Overlay.of(context);
    _currentOverlayEntry = OverlayEntry(
      builder: (_) => _BannerWidget(
        title: title,
        body: body,
        data: data,
        onDismiss: () {
          _currentOverlayEntry?.remove();
          _currentOverlayEntry = null;
        },
      ),
    );

    overlay.insert(_currentOverlayEntry!);

    // Auto-dismiss after 3 seconds
    Future.delayed(const Duration(seconds: 3), () {
      _currentOverlayEntry?.remove();
      _currentOverlayEntry = null;
    });
  }

  /// Dismiss current banner manually
  void dismissBanner() {
    _currentOverlayEntry?.remove();
    _currentOverlayEntry = null;
  }
}

/// Custom banner widget with slide animations
class _BannerWidget extends StatefulWidget {
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final VoidCallback onDismiss;

  const _BannerWidget({
    required this.title,
    required this.body,
    required this.data,
    required this.onDismiss,
  });

  @override
  State<_BannerWidget> createState() => _BannerWidgetState();
}

class _BannerWidgetState extends State<_BannerWidget>
    with TickerProviderStateMixin {
  late AnimationController _slideInController;
  late AnimationController _slideOutController;
  late Animation<Offset> _slideInAnimation;
  late Animation<Offset> _slideOutAnimation;
  bool _isShowing = true;

  @override
  void initState() {
    super.initState();

    // Slide in animation
    _slideInController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _slideInAnimation =
        Tween<Offset>(begin: const Offset(0, -1), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideInController, curve: Curves.easeOut),
        );

    // Slide out animation
    _slideOutController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _slideOutAnimation =
        Tween<Offset>(begin: Offset.zero, end: const Offset(0, -1)).animate(
          CurvedAnimation(parent: _slideOutController, curve: Curves.easeIn),
        );

    // Start slide in
    _slideInController.forward();
  }

  @override
  void dispose() {
    _slideInController.dispose();
    _slideOutController.dispose();
    super.dispose();
  }

  void _dismiss() {
    if (!_isShowing) return;
    _isShowing = false;

    _slideOutController.forward().then((_) {
      widget.onDismiss();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: _isShowing ? _slideInAnimation : _slideOutAnimation,
        child: GestureDetector(
          onTap: _dismiss,
          child: SafeArea(
            bottom: false,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 12,
                    spreadRadius: 2,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Icon with gradient background
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.blue.shade400, Colors.blue.shade600],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.notifications_active,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Text content
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.body,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: isDarkMode
                                    ? Colors.grey.shade300
                                    : Colors.grey.shade700,
                              ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Close button
                  GestureDetector(
                    onTap: _dismiss,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.close,
                        size: 20,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
