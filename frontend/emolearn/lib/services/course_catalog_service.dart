import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_config.dart';

class CourseCatalogException implements Exception {
  final String message;
  const CourseCatalogException(this.message);

  @override
  String toString() => message;
}

/// Fetches the course catalog from the backend instead of querying Firestore
/// directly from the app.
class CourseCatalogService {
  CourseCatalogService._();

  static final CourseCatalogService instance = CourseCatalogService._();
  static const Duration _timeout = Duration(seconds: 15);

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
    return 'Course request failed (${response.statusCode}).';
  }

  /// Returns every course in the catalog. Each entry carries its Firestore
  /// document id under `docId`.
  Future<List<Map<String, dynamic>>> fetchCourses() async {
    final response = await http
        .get(_uri('/courses'), headers: const {'Accept': 'application/json'})
        .timeout(_timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CourseCatalogException(_messageFromResponse(response));
    }

    final decoded = jsonDecode(response.body);
    final courses = decoded is Map<String, dynamic> ? decoded['courses'] : null;
    if (courses is! List) {
      throw const CourseCatalogException('Unexpected course response.');
    }
    return courses
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  /// Returns a single course by its document id, or `null` if it no longer
  /// exists.
  Future<Map<String, dynamic>?> fetchCourse(String courseId) async {
    if (courseId.isEmpty) return null;
    final response = await http
        .get(
          _uri('/courses/${Uri.encodeComponent(courseId)}'),
          headers: const {'Accept': 'application/json'},
        )
        .timeout(_timeout);

    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CourseCatalogException(_messageFromResponse(response));
    }

    final decoded = jsonDecode(response.body);
    final course = decoded is Map<String, dynamic> ? decoded['course'] : null;
    return course is Map ? Map<String, dynamic>.from(course) : null;
  }

  /// Best-effort increment of a course's visitor counter via the backend.
  Future<void> incrementVisitors(String courseId) async {
    if (courseId.isEmpty) return;
    await http
        .post(_uri('/courses/${Uri.encodeComponent(courseId)}/visitors/increment'))
        .timeout(_timeout);
  }

  /// Best-effort increment of a course's learner counter via the backend.
  Future<void> incrementLearners({
    required String courseId,
    required String userId,
  }) async {
    if (courseId.isEmpty || userId.isEmpty) return;
    await http
        .post(
          _uri(
            '/courses/${Uri.encodeComponent(courseId)}/learners/increment'
            '?user_id=${Uri.encodeComponent(userId)}',
          ),
        )
        .timeout(_timeout);
  }
}
