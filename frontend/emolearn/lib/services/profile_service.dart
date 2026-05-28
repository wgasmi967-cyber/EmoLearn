import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'backend_config.dart';

class ProfileServiceException implements Exception {
  final String message;
  const ProfileServiceException(this.message);

  @override
  String toString() => message;
}

class ProfileData {
  const ProfileData({
    required this.userId,
    required this.email,
    this.fullName,
    this.name,
    this.surname,
    this.age,
    this.avatarType,
    this.avatarValue,
  });

  final String userId;
  final String email;
  final String? fullName;
  final String? name;
  final String? surname;
  final int? age;
  final String? avatarType;
  final String? avatarValue;

  factory ProfileData.fromJson(Map<String, dynamic> json) {
    final rawAge = json['age'];
    return ProfileData(
      userId: json['userId']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      fullName: json['fullName']?.toString(),
      name: json['name']?.toString(),
      surname: json['surname']?.toString(),
      age: rawAge is num
          ? rawAge.toInt()
          : int.tryParse(rawAge?.toString() ?? ''),
      avatarType: json['avatarType']?.toString(),
      avatarValue: json['avatarValue']?.toString(),
    );
  }

  Map<String, dynamic> get avatarData => {
        'avatarType': avatarType,
        'avatarValue': avatarValue,
      };
}

class ProfileService {
  ProfileService._();

  static final ProfileService instance = ProfileService._();
  static const Duration _timeout = Duration(seconds: 15);

  Uri _uri(String path) => Uri.parse('${BackendConfig.baseUrl}$path');

  Future<User> _currentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const ProfileServiceException(
        'No email/password account is signed in.',
      );
    }
    return user;
  }

  Future<Map<String, String>> _headers({bool json = true}) async {
    final user = await _currentUser();
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const ProfileServiceException(
        'Please sign in again before changing your password.',
      );
    }
    return {
      'Authorization': 'Bearer $token',
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
    };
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

    if (response.statusCode == 401) {
      return 'Please sign in again before changing your password.';
    }
    if (response.statusCode == 503) {
      return 'Network error. Check your connection.';
    }
    return 'Something went wrong. Please try again.';
  }

  Future<Map<String, dynamic>> _decodeObject(http.Response response) async {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProfileServiceException(_messageFromResponse(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const ProfileServiceException('Unexpected profile response.');
    }
    return decoded;
  }

  Future<ProfileData> fetchProfile() async {
    final user = await _currentUser();
    final response = await http
        .get(_uri('/profile/${user.uid}'), headers: await _headers(json: false))
        .timeout(_timeout);
    return ProfileData.fromJson(await _decodeObject(response));
  }

  Future<void> updateProfile({
    required String fullName,
    required int? age,
  }) async {
    final user = await _currentUser();
    final response = await http
        .patch(
          _uri('/profile/${user.uid}'),
          headers: await _headers(),
          body: jsonEncode({'fullName': fullName, 'age': age}),
        )
        .timeout(_timeout);
    await _decodeObject(response);
  }

  Future<void> updateAvatar({
    required String avatarType,
    required String avatarValue,
  }) async {
    final user = await _currentUser();
    final response = await http
        .patch(
          _uri('/profile/${user.uid}/avatar'),
          headers: await _headers(),
          body: jsonEncode({
            'avatarType': avatarType,
            'avatarValue': avatarValue,
          }),
        )
        .timeout(_timeout);
    await _decodeObject(response);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = await _currentUser();
    final response = await http
        .post(
          _uri('/profile/${user.uid}/password'),
          headers: await _headers(),
          body: jsonEncode({
            'currentPassword': currentPassword,
            'newPassword': newPassword,
          }),
        )
        .timeout(_timeout);
    await _decodeObject(response);
  }
}
