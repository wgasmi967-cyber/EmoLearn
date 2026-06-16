import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../models/course_category.dart';
import 'backend_config.dart';

class HomeServiceException implements Exception {
  final String message;
  const HomeServiceException(this.message);

  @override
  String toString() => message;
}

class HomeSnapshot {
  const HomeSnapshot({
    this.user,
    this.recentCourse,
    this.exploreCourses = const [],
    this.favoriteCourseKeys = const <String>{},
  });

  final Map<String, dynamic>? user;
  final Map<String, dynamic>? recentCourse;
  final List<Map<String, dynamic>> exploreCourses;
  final Set<String> favoriteCourseKeys;

  factory HomeSnapshot.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    final recent = json['recentCourse'];
    final courses = json['exploreCourses'];
    final favorites = json['favoriteCourseKeys'];

    return HomeSnapshot(
      user: user is Map ? Map<String, dynamic>.from(user) : null,
      recentCourse: recent is Map ? Map<String, dynamic>.from(recent) : null,
      exploreCourses: courses is List
          ? courses
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : const [],
      favoriteCourseKeys: favorites is List
          ? favorites.map((item) => item.toString()).toSet()
          : const <String>{},
    );
  }
}

class HomeService {
  HomeService._();

  static final HomeService instance = HomeService._();
  static const Duration _timeout = Duration(seconds: 10);

  Uri _uri(String path) => Uri.parse('${BackendConfig.baseUrl}$path');

  Future<User> _currentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const HomeServiceException('Please log in.');
    }
    return user;
  }

  Future<Map<String, String>> _headers({bool json = true}) async {
    final user = await _currentUser();
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const HomeServiceException('Please sign in again.');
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
    return 'Home request failed (${response.statusCode}).';
  }

  Future<Map<String, dynamic>> _decodeObject(http.Response response) async {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HomeServiceException(_messageFromResponse(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const HomeServiceException('Unexpected home response.');
    }
    return decoded;
  }

  Future<HomeSnapshot> fetchHomeSnapshot() async {
    final user = await _currentUser();
    final response = await http
        .get(_uri('/home/${user.uid}'), headers: await _headers(json: false))
        .timeout(_timeout);
    return HomeSnapshot.fromJson(await _decodeObject(response));
  }

  Future<Set<String>> fetchFavoriteKeys() async {
    final user = await _currentUser();
    final response = await http
        .get(
          _uri('/home/${user.uid}/favorites'),
          headers: await _headers(json: false),
        )
        .timeout(_timeout);
    final json = await _decodeObject(response);
    final favorites = json['favoriteCourseKeys'];
    return favorites is List
        ? favorites.map((item) => item.toString()).toSet()
        : const <String>{};
  }

  Future<void> saveRecentCourse({
    required Map<String, dynamic> courseData,
    required String sourceDocId,
  }) async {
    final user = await _currentUser();
    await http
        .put(
          _uri('/home/${user.uid}/recent'),
          headers: await _headers(),
          body: jsonEncode(_favoritePayload(courseData, sourceDocId)),
        )
        .timeout(_timeout);
  }

  Future<List<Map<String, dynamic>>> fetchFavoriteCourses() async {
    final user = await _currentUser();
    final response = await http
        .get(
          _uri('/home/${user.uid}/favorites/details'),
          headers: await _headers(json: false),
        )
        .timeout(_timeout);
    final json = await _decodeObject(response);
    final courses = json['favoriteCourses'];
    return courses is List
        ? courses
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
        : const <Map<String, dynamic>>[];
  }

  Future<Set<String>> addFavorite({
    required String courseKey,
    required Map<String, dynamic> courseData,
    required String sourceDocId,
  }) async {
    final user = await _currentUser();
    final encodedCourseKey = Uri.encodeComponent(courseKey);
    final response = await http
        .put(
          _uri('/home/${user.uid}/favorites/$encodedCourseKey'),
          headers: await _headers(),
          body: jsonEncode(_favoritePayload(courseData, sourceDocId)),
        )
        .timeout(_timeout);
    final json = await _decodeObject(response);
    final favorites = json['favoriteCourseKeys'];
    return favorites is List
        ? favorites.map((item) => item.toString()).toSet()
        : const <String>{};
  }

  Future<Set<String>> deleteFavorite(String courseKey) async {
    final user = await _currentUser();
    final encodedCourseKey = Uri.encodeComponent(courseKey);
    final response = await http
        .delete(
          _uri('/home/${user.uid}/favorites/$encodedCourseKey'),
          headers: await _headers(json: false),
        )
        .timeout(_timeout);
    final json = await _decodeObject(response);
    final favorites = json['favoriteCourseKeys'];
    return favorites is List
        ? favorites.map((item) => item.toString()).toSet()
        : const <String>{};
  }

  Map<String, dynamic> _favoritePayload(
    Map<String, dynamic> data,
    String sourceDocId,
  ) {
    return {
      'courseId': (data['course_id'] ?? sourceDocId).toString(),
      'sourceDocId': sourceDocId,
      'courseTitle':
          (data['course_title'] ?? data['title'] ?? 'Untitled course')
              .toString(),
      'courseInstructor': (data['course_instructor'] ?? 'Unknown instructor')
          .toString(),
      'courseDescription': (data['course_description'] ?? '').toString(),
      'courseDetails': data['course_details'] is List
          ? data['course_details']
          : const [],
      'starterQuestions': data['starter_questions'] is List
          ? data['starter_questions']
          : const [],
      'category': courseCategoryKey(data),
      'extractedAt': (data['extracted_at'] ?? '').toString(),
    };
  }
}
