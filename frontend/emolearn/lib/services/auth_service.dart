import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../globals.dart';
import 'backend_config.dart';

class AuthServiceException implements Exception {
  final String message;
  const AuthServiceException(this.message);

  @override
  String toString() => message;
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();
  static const Duration _timeout = Duration(minutes: 1);
  static const String _googleRegisterFirstMessage =
      'No account found for this Google email. Please register first.';
  static const String _googleAndroidConfigMessage =
      'Google sign-in is not configured correctly for this Android app. Check the Firebase OAuth clients/SHA fingerprints, then rebuild the app.';
  static const String _defaultGoogleServerClientId =
      '31770317433-f2ppp6av49lr27tdf791hquor5givfn6.apps.googleusercontent.com';
  static const String _googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  Uri _uri(String path) => Uri.parse('${BackendConfig.baseUrl}$path');

  void _log(String message) {
    if (kDebugMode) {
      debugPrint('AUTH_SERVICE: $message');
    }
  }

  GoogleSignIn _googleSignIn() {
    final configuredServerClientId = _googleServerClientId.trim();
    final serverClientId = configuredServerClientId.isEmpty
        ? _defaultGoogleServerClientId
        : configuredServerClientId;
    return GoogleSignIn(scopes: ['email'], serverClientId: serverClientId);
  }

  String _messageFromResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final detail =
            decoded['detail'] ?? decoded['message'] ?? decoded['error'];
        if (detail is String && detail.trim().isNotEmpty) {
          return detail;
        }
      }
    } catch (_) {}
    return 'Auth request failed (${response.statusCode}).';
  }

  Future<Map<String, dynamic>> _decodeObject(http.Response response) async {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthServiceException(_messageFromResponse(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AuthServiceException('Unexpected auth response.');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final uri = _uri(path);
    final watch = Stopwatch()..start();
    _log('POST $uri start');
    try {
      final response = await http
          .post(
            uri,
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      _log(
        'POST $uri completed in ${watch.elapsedMilliseconds}ms status=${response.statusCode}',
      );
      return _decodeObject(response);
    } on TimeoutException {
      _log('POST $uri timed out after ${watch.elapsedMilliseconds}ms');
      throw const AuthServiceException(
        'The authentication request took too long. Check your connection and try again.',
      );
    } catch (error) {
      if (error is AuthServiceException) {
        rethrow;
      }
      _log('POST $uri failed after ${watch.elapsedMilliseconds}ms: $error');
      throw const AuthServiceException('Network error. Check your connection.');
    }
  }

  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required int age,
  }) async {
    await _post('/auth/register', {
      'email': email,
      'password': password,
      'fullName': fullName,
      'age': age,
    });
  }

  Future<void> login({required String email, required String password}) async {
    final json = await _post('/auth/login', {
      'email': email,
      'password': password,
    });
    final customToken = json['customToken'];
    if (customToken is! String || customToken.isEmpty) {
      throw const AuthServiceException('Unexpected auth response.');
    }
    await FirebaseAuth.instance.signInWithCustomToken(customToken);
  }

  Future<void> signInWithGoogle() async {
    try {
      _log('Google sign-in start');
      final idToken = await _obtainGoogleIdToken();
      if (idToken == null || idToken.isEmpty) {
        _log('Google sign-in canceled before backend request');
        return;
      }

      _log('Google ID token received; calling backend');
      final json = await _post('/auth/google', {'idToken': idToken});
      final customToken = json['customToken'];
      if (customToken is! String || customToken.isEmpty) {
        throw const AuthServiceException('Unexpected auth response.');
      }
      _log('Firebase custom token received; signing into Firebase');
      await FirebaseAuth.instance.signInWithCustomToken(customToken);
      _log('Google sign-in completed');
    } on AuthServiceException catch (error) {
      if (error.message == _googleRegisterFirstMessage) {
        pendingAuthError = error.message;
        await _clearGoogleSession();
        return;
      }
      rethrow;
    } on FirebaseAuthException catch (error) {
      throw AuthServiceException(_friendlyFirebaseError(error.code));
    } on PlatformException catch (error) {
      _log(
        'Google PlatformException code=${error.code} message=${error.message} details=${error.details}',
      );
      final details = '${error.code} ${error.message ?? ''}'.toLowerCase();
      throw AuthServiceException(
        error.code == 'network_error'
            ? 'Google sign-in could not reach Google services. Please try again.'
            : details.contains('developer_error') ||
                  details.contains('12500') ||
                  details.contains('10')
            ? _googleAndroidConfigMessage
            : 'Sign in failed. Please try again.',
      );
    } catch (error) {
      final message = error.toString().toLowerCase();
      if (message.contains('canceled') || message.contains('cancelled')) {
        return;
      }
      if (message.contains('network') || message.contains('api exception: 7')) {
        throw const AuthServiceException(
          'A network error occurred. Check your connection.',
        );
      }
      if (message.contains('developer_error') ||
          message.contains('api exception: 10') ||
          message.contains('12500')) {
        throw const AuthServiceException(_googleAndroidConfigMessage);
      }
      throw const AuthServiceException(
        'An unexpected error occurred. Please try again.',
      );
    }
  }

  Future<void> sendPasswordReset(String email) async {
    await _post('/auth/password-reset', {'email': email});
  }

  Future<String?> _obtainGoogleIdToken() async {
    if (kIsWeb) {
      _log('Opening Google sign-in popup');
      final provider = GoogleAuthProvider()
        ..setCustomParameters({'prompt': 'select_account'});
      final credential = await FirebaseAuth.instance.signInWithPopup(provider);
      final authCredential = credential.credential;
      await FirebaseAuth.instance.signOut();
      if (authCredential is OAuthCredential) {
        return authCredential.idToken;
      }
      return null;
    }

    final googleSignIn = _googleSignIn();
    _log('Clearing cached Google account before picker');
    await googleSignIn.signOut();
    _log('Opening Google account picker');
    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) {
      return null;
    }

    _log('Google account selected; requesting auth tokens');
    final googleAuth = await googleUser.authentication.timeout(_timeout);
    final idToken = googleAuth.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthServiceException(_googleAndroidConfigMessage);
    }
    return idToken;
  }

  Future<void> _clearGoogleSession() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    if (kIsWeb) {
      return;
    }

    final googleSignIn = _googleSignIn();
    try {
      await googleSignIn.disconnect();
    } catch (_) {
      try {
        await googleSignIn.signOut();
      } catch (_) {}
    }
  }

  String _friendlyFirebaseError(String code) {
    switch (code) {
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait and try again.';
      case 'network-request-failed':
        return 'Network error. Check your connection.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}
