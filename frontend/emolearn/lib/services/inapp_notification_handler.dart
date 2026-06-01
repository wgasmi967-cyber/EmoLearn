import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../Mobile/Settings/Dashboard.dart';
import '../utils/app_icons.dart';
import 'app_navigation_service.dart';
import 'backend_config.dart';
import 'notification_popup_service.dart';

class InAppNotificationHandler extends NavigatorObserver
    with WidgetsBindingObserver {
  InAppNotificationHandler._internal();

  static final InAppNotificationHandler instance =
      InAppNotificationHandler._internal();
  static const MethodChannel _focusChannel = MethodChannel(
    'com.emolearn/app_focus',
  );

  bool _initialized = false;
  int _foregroundToken = 0;
  bool _isAppResumed = true;
  bool _pendingBadgeNavigation = false;
  bool _goalReminderInFlight = false;
  String? _lastGoalReminderDate;
  bool _badgeNotificationsPrimed = false;
  final Set<String> _seenBadgeNotificationIds = {};
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _badgeNotificationSubscription;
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
    _focusChannel.setMethodCallHandler(_handleNativeFocusMethod);
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _listenForBadgeNotifications,
    );
    _listenForBadgeNotifications(FirebaseAuth.instance.currentUser);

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
      unawaited(_sendGoalReminderIfNeeded());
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
    if (!_isPopupNotificationType(message.data['type'])) return;

    final token = _foregroundToken;
    final data = message.data;
    final notificationId = _stringValue(data['notificationId']);
    if (notificationId != null &&
        !_seenBadgeNotificationIds.add(notificationId)) {
      return;
    }
    final title =
        _stringValue(data['title']) ??
        _stringValue(message.notification?.title) ??
        'Notification';
    final body =
        _stringValue(data['body']) ??
        _stringValue(message.notification?.body) ??
        '';
    final label =
        _stringValue(data['label']) ?? _notificationLabel(data['type']);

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
    return _isBadgeType(message.data['type']);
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

  void _listenForBadgeNotifications(User? user) {
    _badgeNotificationSubscription?.cancel();
    _badgeNotificationSubscription = null;
    _badgeNotificationsPrimed = false;
    _seenBadgeNotificationIds.clear();

    if (user == null) return;

    _badgeNotificationSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(10)
        .snapshots()
        .listen((snapshot) {
          for (final change in snapshot.docChanges) {
            final id = change.doc.id;
            final data = change.doc.data();
            if (data == null) continue;
            if (change.type != DocumentChangeType.added) continue;
            if (!_isPopupNotificationType(data['type'])) continue;
            if (!_seenBadgeNotificationIds.add(id)) continue;

            if (!_badgeNotificationsPrimed) continue;
            if (!_isAppResumed) continue;

            NotificationPopupService.instance.show(
              logo: AppIcons.logo,
              title: _stringValue(data['title']) ?? 'Notification',
              description: _stringValue(data['body']) ?? '',
              label: _notificationLabel(data['type']),
            );
          }
          _badgeNotificationsPrimed = true;
        });
  }

  bool _isBadgeType(dynamic type) {
    final value = type?.toString();
    return value == 'badge_unlock' || value == 'badge_unlocked';
  }

  bool _isPopupNotificationType(dynamic type) {
    final value = type?.toString();
    return value != null && value.trim().isNotEmpty;
  }

  String _notificationLabel(dynamic type) {
    final value = type?.toString();
    if (value == 'badge_unlock' || value == 'badge_unlocked') {
      return 'Badge unlocked';
    }
    if (value == 'reward') return 'Reward';
    if (value == 'message') return 'Message';
    return 'Notification';
  }

  Future<void> _handleNativeFocusMethod(MethodCall call) async {
    if (call.method != 'focusChanged') return;
    final hasFocus = call.arguments == true;
    _isAppResumed = hasFocus;
    if (!hasFocus) {
      _foregroundToken++;
      unawaited(_sendGoalReminderIfNeeded());
    }
  }

  Future<void> _sendGoalReminderIfNeeded() async {
    if (_goalReminderInFlight) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final todayKey = _todayKey();
    if (_lastGoalReminderDate == todayKey) return;

    _goalReminderInFlight = true;
    try {
      final db = FirebaseFirestore.instance;
      final userDoc = await db.collection('users').doc(user.uid).get();
      final userData = userDoc.data() ?? {};

      if (userData['notifications_enabled'] == false ||
          userData['notificationsEnabled'] == false) {
        return;
      }

      final remoteLastReminder =
          _stringValue(userData['last_goal_reminder_date']) ??
          _stringValue(userData['lastGoalReminderDate']);
      if (remoteLastReminder == todayKey) {
        _lastGoalReminderDate = todayKey;
        return;
      }

      final goalMinutes = _intValue(
        userData['daily_goal_minutes'] ?? userData['dailyGoalMinutes'],
      );
      if (goalMinutes <= 0) return;

      final stateDoc = await db.collection('player_states').doc(user.uid).get();
      final stateData = stateDoc.data() ?? {};
      final studiedMinutes = _intValue(
        stateData['total_study_minutes'] ?? stateData['totalStudyMinutes'],
      );
      if (studiedMinutes >= goalMinutes) return;

      final remaining = goalMinutes - studiedMinutes;
      final response = await http.post(
        Uri.parse('${BackendConfig.baseUrl}/notifications/send'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': user.uid,
          'title': 'Daily goal still waiting',
          'body': 'You still need $remaining min to reach your goal today.',
          'type': 'alert',
          'data': {'screen': 'home', 'reason': 'daily_goal_reminder'},
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        _lastGoalReminderDate = todayKey;
        await db.collection('users').doc(user.uid).set({
          'last_goal_reminder_date': todayKey,
        }, SetOptions(merge: true));
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Goal reminder check failed: $error');
      }
    } finally {
      _goalReminderInFlight = false;
    }
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  int _intValue(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
