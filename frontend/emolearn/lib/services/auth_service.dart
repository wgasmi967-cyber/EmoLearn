import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
  static const Duration _timeout = Duration(seconds: 10);
  static const String _googleRegisterFirstMessage =
      'No account found for this Google email. Please register first.';

  Uri _uri(String path) => Uri.parse('${BackendConfig.baseUrl}$path');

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
    try {
      final response = await http
          .post(
            _uri(path),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      return _decodeObject(response);
    } on TimeoutException {
      throw const AuthServiceException('Network error. Check your connection.');
    } catch (error) {
      if (error is AuthServiceException) {
        rethrow;
      }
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

  Future<void> login({
    required String email,
    required String password,
  }) async {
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
      final idToken = await _obtainGoogleIdToken();
      if (idToken == null || idToken.isEmpty) {
        return;
      }

      final json = await _post('/auth/google', {'idToken': idToken});
      final customToken = json['customToken'];
      if (customToken is! String || customToken.isEmpty) {
        throw const AuthServiceException('Unexpected auth response.');
      }
      await FirebaseAuth.instance.signInWithCustomToken(customToken);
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
      throw AuthServiceException(
        error.code == 'network_error'
            ? 'A network error occurred. Check your connection.'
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

    final googleSignIn = GoogleSignIn(scopes: ['email']);
    await googleSignIn.signOut();
    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) {
      return null;
    }

    final googleAuth = await googleUser.authentication;
    return googleAuth.idToken;
  }

  Future<void> _clearGoogleSession() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    if (kIsWeb) {
      return;
    }

    final googleSignIn = GoogleSignIn(scopes: ['email']);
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
