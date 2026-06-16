import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/course_catalog_service.dart';
import '../../services/home_service.dart';

/// Exposes favorite state + toggling to item builders without leaking the
/// underlying transport.
class CourseFavoriteController {
  CourseFavoriteController._(this._keys, this._toggle);

  final Set<String> _keys;
  final Future<void> Function({
    required String courseKey,
    required Map<String, dynamic> data,
    required String sourceDocId,
    required bool isFavorite,
  })
  _toggle;

  bool isFavorite(String courseKey) => _keys.contains(courseKey);

  bool get signedIn => FirebaseAuth.instance.currentUser != null;

  Future<void> toggle({
    required String courseKey,
    required Map<String, dynamic> data,
    required String sourceDocId,
    required bool isFavorite,
  }) {
    return _toggle(
      courseKey: courseKey,
      data: data,
      sourceDocId: sourceDocId,
      isFavorite: isFavorite,
    );
  }
}

typedef CourseListTransform =
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>> courses);

typedef CourseItemBuilder =
    Widget Function(
      BuildContext context,
      Map<String, dynamic> data,
      CourseFavoriteController favorites,
    );

/// A course list backed entirely by the backend (no direct Firestore access).
/// Fetches the catalog once on load with pull-to-refresh, and routes favorite
/// writes through [HomeService].
class BackendCourseList extends StatefulWidget {
  final CourseListTransform transform;
  final CourseItemBuilder itemBuilder;
  final String emptyMessage;

  const BackendCourseList({
    super.key,
    required this.transform,
    required this.itemBuilder,
    this.emptyMessage = 'No courses found.',
  });

  @override
  State<BackendCourseList> createState() => _BackendCourseListState();
}

class _BackendCourseListState extends State<BackendCourseList> {
  List<Map<String, dynamic>> _courses = const [];
  Set<String> _favoriteKeys = <String>{};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final courses = await CourseCatalogService.instance.fetchCourses();
      Set<String> favoriteKeys = const <String>{};
      if (FirebaseAuth.instance.currentUser != null) {
        try {
          favoriteKeys = await HomeService.instance.fetchFavoriteKeys();
        } catch (_) {
          favoriteKeys = const <String>{};
        }
      }
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _favoriteKeys = Set<String>.from(favoriteKeys);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _toggleFavorite({
    required String courseKey,
    required Map<String, dynamic> data,
    required String sourceDocId,
    required bool isFavorite,
  }) async {
    if (FirebaseAuth.instance.currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }
    try {
      final nextKeys = isFavorite
          ? await HomeService.instance.deleteFavorite(courseKey)
          : await HomeService.instance.addFavorite(
              courseKey: courseKey,
              courseData: data,
              sourceDocId: sourceDocId,
            );
      if (!mounted) return;
      setState(() => _favoriteKeys = nextKeys);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 80),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Failed to load courses.\n$_error',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                    const SizedBox(height: 12),
                    TextButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final visible = widget.transform(_courses);
    final controller = CourseFavoriteController._(_favoriteKeys, _toggleFavorite);

    return RefreshIndicator(
      onRefresh: _load,
      child: visible.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 80),
                Center(
                  child: Text(
                    widget.emptyMessage,
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: visible.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) =>
                  widget.itemBuilder(context, visible[i], controller),
            ),
    );
  }
}

/// Returns the Firestore document id for a course map coming from the backend.
String courseDocId(Map<String, dynamic> data) {
  return (data['docId'] ?? data['source_doc_id'] ?? data['course_id'] ?? '')
      .toString();
}

/// Returns the stable favorite/course key for a course map.
String courseFavoriteKey(Map<String, dynamic> data) {
  final docId = courseDocId(data);
  return (data['course_id'] ?? docId).toString();
}
