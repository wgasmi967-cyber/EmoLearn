import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class FCMTokenService {
  static final FCMTokenService _instance = FCMTokenService._internal();

  factory FCMTokenService() => _instance;

  FCMTokenService._internal();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  bool _tokenRefreshListenerReady = false;
  static const Duration _timeout = Duration(seconds: 10);

  Future<T> _withTimeout<T>(Future<T> future, String label) async {
    try {
      return await future.timeout(_timeout);
    } on TimeoutException {
      if (kDebugMode) {
        print('❌ FCM timeout: $label after ${_timeout.inSeconds}s');
      }
      rethrow;
    }
  }

  /// Initialize FCM for current signed-in user.
  /// If no user is signed in yet, this is a no-op.
  Future<void> initializeNotifications({BuildContext? context}) async {
    try {
      _setupTokenRefreshListener();

      final user = _auth.currentUser;
      if (user == null) {
        if (kDebugMode) {
          print('FCM skipped: no signed-in user yet');
        }
        return;
      }

      await _syncForUser(user, context: context);

      if (kDebugMode) {
        print('✅ FCM initialized');
      }
    } catch (e) {
      if (kDebugMode) {
        print('❌ FCM init error: $e');
      }
    }
  }

  Future<void> _syncForUser(User user, {BuildContext? context}) async {
    final permissionGranted = await _ensureNotificationPermission(
      context: context,
    );

    await _ensureUserTokenField(user.uid);

    if (!permissionGranted) return;

    await _getAndSaveToken(user.uid);
  }

  /// Check permission first. Request only when needed.
  Future<bool> _ensureNotificationPermission({BuildContext? context}) async {
    final settings = await _withTimeout(
      _messaging.getNotificationSettings(),
      'getNotificationSettings',
    );
    final status = settings.authorizationStatus;

    if (status == AuthorizationStatus.authorized ||
        status == AuthorizationStatus.provisional) {
      if (kDebugMode) {
        print('Notification permission already granted: $status');
      }
      return true;
    }

    final requested = await _withTimeout(
      _messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      ),
      'requestPermission',
    );

    final requestedStatus = requested.authorizationStatus;
    final granted =
        requestedStatus == AuthorizationStatus.authorized ||
        requestedStatus == AuthorizationStatus.provisional;

    if (kDebugMode) {
      print('Permission status after request: $requestedStatus');
    }

    if (!granted && context != null && context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Enable notifications'),
          content: const Text(
            'Notifications are off. Please allow them to receive assignment updates, rewards, and alerts.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }

    return granted;
  }

  Future<void> _ensureUserTokenField(String userId) async {
    try {
      await _withTimeout(
        _firestore.collection('users').doc(userId).set({
          'fcmTokens': <String>[],
        }, SetOptions(merge: true)),
        'ensureUserTokenField',
      );
    } catch (e) {
      if (kDebugMode) print('❌ Error ensuring token field: $e');
    }
  }

  /// Get FCM token and save to Firestore.
  Future<String?> _getAndSaveToken(String userId) async {
    try {
      final token = await _withTimeout(_messaging.getToken(), 'getToken');

      if (token == null) {
        await _ensureUserTokenField(userId);
        return null;
      }

      await _withTimeout(
        _firestore.collection('users').doc(userId).set({
          'fcmTokens': FieldValue.arrayUnion([token]),
          'lastTokenUpdate': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)),
        'saveToken',
      );

      if (kDebugMode) {
        print('Token saved: ${token.substring(0, 20)}...');
      }
      return token;
    } catch (e) {
      if (kDebugMode) print('❌ Error getting/saving token: $e');
      return null;
    }
  }

  /// Listen to token refresh and update Firestore.
  void _setupTokenRefreshListener() {
    if (_tokenRefreshListenerReady) return;
    _tokenRefreshListenerReady = true;

    _messaging.onTokenRefresh.listen((newToken) async {
      final user = _auth.currentUser;
      if (user == null) return;

      try {
        await _withTimeout(
          _firestore.collection('users').doc(user.uid).set({
            'fcmTokens': FieldValue.arrayUnion([newToken]),
            'lastTokenUpdate': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true)),
          'tokenRefreshSave',
        );

        if (kDebugMode) {
          print('Token refreshed: ${newToken.substring(0, 20)}...');
        }
      } catch (e) {
        if (kDebugMode) print('❌ Error updating refreshed token: $e');
      }
    });
  }

  /// Remove token on logout.
  Future<void> removeTokenOnLogout() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final token = await _withTimeout(_messaging.getToken(), 'removeTokenGet');
      if (token == null) {
        await _ensureUserTokenField(user.uid);
        return;
      }

      await _withTimeout(
        _firestore.collection('users').doc(user.uid).set({
          'fcmTokens': FieldValue.arrayRemove([token]),
        }, SetOptions(merge: true)),
        'removeTokenSet',
      );

      if (kDebugMode) {
        print('Token removed on logout');
      }
    } catch (e) {
      if (kDebugMode) {
        print('❌ Error removing token: $e');
      }
    }
  }
}
