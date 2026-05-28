import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

class HomeBootstrapProvider extends ChangeNotifier {
  static const Duration _timeout = Duration(seconds: 2);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);

  Future<DocumentSnapshot<Map<String, dynamic>>> _getDocWithTimeout(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    try {
      return await ref.get().timeout(_timeout);
    } on TimeoutException {
      return ref
          .get(const GetOptions(source: Source.cache))
          .timeout(_cacheTimeout);
    }
  }

  String? _userId;
  Map<String, dynamic>? _userData;
  Map<String, dynamic>? _recentCourse;
  List<Map<String, dynamic>> _exploreCourses = const [];
  bool _isLoading = false;

  String? get userId => _userId;
  Map<String, dynamic>? get userData => _userData;
  Map<String, dynamic>? get recentCourse => _recentCourse;
  List<Map<String, dynamic>> get exploreCourses => _exploreCourses;
  bool get isLoading => _isLoading;
  bool get hasBootstrapData =>
      _userData != null || _recentCourse != null || _exploreCourses.isNotEmpty;

  Future<void> preloadForUser(String uid) async {
    if (_userId == uid && hasBootstrapData) return;

    _userId = uid;
    _isLoading = true;
    notifyListeners();

    try {
      final results = await Future.wait([
        _loadUserData(uid),
        _loadRecentCourse(uid),
        _loadExploreCourses(),
      ]);

      _userData = results[0] as Map<String, dynamic>?;
      _recentCourse = results[1] as Map<String, dynamic>?;
      _exploreCourses = results[2] as List<Map<String, dynamic>>;
    } catch (_) {
      _userData ??= null;
      _recentCourse ??= null;
      _exploreCourses = _exploreCourses.isEmpty ? const [] : _exploreCourses;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void clear() {
    _userId = null;
    _userData = null;
    _recentCourse = null;
    _exploreCourses = const [];
    _isLoading = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>?> _loadUserData(String uid) async {
    try {
      final doc = await _getDocWithTimeout(
        FirebaseFirestore.instance.collection('users').doc(uid),
      );
      return doc.data();
    } on TimeoutException {
      return null;
    } catch (_) {
      try {
        final cached = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        return cached.data();
      } catch (_) {
        return null;
      }
    }
  }

  Future<Map<String, dynamic>?> _loadRecentCourse(String uid) async {
    try {
      final userDoc = await _getDocWithTimeout(
        FirebaseFirestore.instance.collection('users').doc(uid),
      );

      final recent = (userDoc.data()?['Recent_Course'] is Map)
          ? Map<String, dynamic>.from(userDoc.data()!['Recent_Course'] as Map)
          : null;
      if (recent == null) return null;

      final sourceDocId = (recent['source_doc_id'] ?? recent['course_id'] ?? '')
          .toString();
      if (sourceDocId.isEmpty) return recent;

      final courseDoc = await _getDocWithTimeout(
        FirebaseFirestore.instance.collection('courses').doc(sourceDocId),
      );

      final courseData = courseDoc.data();
      if (courseData == null) return recent;

      final merged = Map<String, dynamic>.from(recent);
      merged['course_details'] = courseData['course_details'] is List
          ? courseData['course_details']
          : courseData['details'] is List
          ? courseData['details']
          : recent['course_details'] is List
          ? recent['course_details']
          : const [];
      merged['starter_questions'] = courseData['starter_questions'] is List
          ? courseData['starter_questions']
          : recent['starter_questions'] is List
          ? recent['starter_questions']
          : const [];
      merged['course_title'] ??=
          courseData['course_title'] ?? courseData['title'];
      merged['course_instructor'] ??=
          courseData['course_instructor'] ?? courseData['instructor'];
      merged['course_description'] ??=
          courseData['course_description'] ?? courseData['description'];
      return merged;
    } on TimeoutException {
      try {
        final cachedUserDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        final recent = (cachedUserDoc.data()?['Recent_Course'] is Map)
            ? Map<String, dynamic>.from(
                cachedUserDoc.data()!['Recent_Course'] as Map,
              )
            : null;
        if (recent == null) return null;

        final sourceDocId =
            (recent['source_doc_id'] ?? recent['course_id'] ?? '').toString();
        if (sourceDocId.isEmpty) return recent;

        final cachedCourseDoc = await FirebaseFirestore.instance
            .collection('courses')
            .doc(sourceDocId)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);

        final courseData = cachedCourseDoc.data();
        if (courseData == null) return recent;

        final merged = Map<String, dynamic>.from(recent);
        merged['course_details'] = courseData['course_details'] is List
            ? courseData['course_details']
            : courseData['details'] is List
            ? courseData['details']
            : recent['course_details'] is List
            ? recent['course_details']
            : const [];
        merged['starter_questions'] = courseData['starter_questions'] is List
            ? courseData['starter_questions']
            : recent['starter_questions'] is List
            ? recent['starter_questions']
            : const [];
        merged['course_title'] ??=
            courseData['course_title'] ?? courseData['title'];
        merged['course_instructor'] ??=
            courseData['course_instructor'] ?? courseData['instructor'];
        merged['course_description'] ??=
            courseData['course_description'] ?? courseData['description'];
        return merged;
      } catch (_) {
        return null;
      }
    } catch (_) {
      try {
        final cachedUserDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        final recent = (cachedUserDoc.data()?['Recent_Course'] is Map)
            ? Map<String, dynamic>.from(
                cachedUserDoc.data()!['Recent_Course'] as Map,
              )
            : null;
        return recent;
      } catch (_) {
        return null;
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadExploreCourses() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .limit(10)
          .get()
          .timeout(_timeout);
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return <String, dynamic>{...data, 'docId': doc.id};
      }).toList();
    } on TimeoutException {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .limit(10)
          .get(const GetOptions(source: Source.cache))
          .timeout(_cacheTimeout);
      return snapshot.docs.map((doc) {
        final data = doc.data();
        return <String, dynamic>{...data, 'docId': doc.id};
      }).toList();
    } catch (_) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('courses')
            .limit(10)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        return snapshot.docs.map((doc) {
          final data = doc.data();
          return <String, dynamic>{...data, 'docId': doc.id};
        }).toList();
      } catch (_) {
        return const [];
      }
    }
  }
}
