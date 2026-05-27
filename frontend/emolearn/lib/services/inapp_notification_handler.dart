import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../Mobile/Settings/Dashboard.dart';
import '../utils/app_icons.dart';
import 'app_navigation_service.dart';
import 'notification_popup_service.dart';

class InAppNotificationHandler extends NavigatorObserver
    with WidgetsBindingObserver {
  InAppNotificationHandler._internal();

  static final InAppNotificationHandler instance =
      InAppNotificationHandler._internal();

  bool _initialized = false;
  int _foregroundToken = 0;
  bool _isAppResumed = true;
  bool _pendingBadgeNavigation = false;
  StreamSubscription<RemoteMessage>? _onMessageSubscription;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSubscription;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    WidgetsBinding.instance.addObserver(this);

    _onMessageSubscription = FirebaseMessaging.onMessage.listen(
      _handleForegroundMessage,
    );
    _onMessageOpenedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleMessageOpenedApp,
    );

    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (_isBadgeUnlock(initialMessage)) {
      _pendingBadgeNavigation = true;
    }
  }

  bool consumePendingBadgeNavigation() {
    final shouldNavigate = _pendingBadgeNavigation;
    _pendingBadgeNavigation = false;
    return shouldNavigate;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppResumed = state == AppLifecycleState.resumed;
    if (!_isAppResumed) {
      _foregroundToken++;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _foregroundToken++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _foregroundToken++;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _foregroundToken++;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _foregroundToken++;
  }

  void _handleForegroundMessage(RemoteMessage message) {
    if (!_isBadgeUnlock(message)) return;

    final token = ++_foregroundToken;
    final data = message.data;
    final title = _stringValue(data['title']) ?? 'Notification';
    final body = _stringValue(data['body']) ?? '';
    final label = _stringValue(data['label']) ?? 'Badge unlocked';

    if (kDebugMode) {
      debugPrint('FCM badge unlock foreground message received');
    }

    Future.delayed(const Duration(seconds: 5), () {
      if (token != _foregroundToken) return;
      if (!_isAppResumed) return;
      if (appNavigatorKey.currentState == null) return;

      NotificationPopupService.instance.show(
        logo: AppIcons.logo,
        title: title,
        description: body,
        label: label,
      );
    });
  }

  void _handleMessageOpenedApp(RemoteMessage message) {
    if (!_isBadgeUnlock(message)) return;
    _openBadgeDashboard();
  }

  bool _isBadgeUnlock(RemoteMessage? message) {
    if (message == null) return false;
    return message.data['type']?.toString() == 'badge_unlock';
  }

  String? _stringValue(dynamic value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  void _openBadgeDashboard() {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) {
      _pendingBadgeNavigation = true;
      return;
    }

    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => const Dashboard(initialScreen: 'badges'),
      ),
    );
  }
}
