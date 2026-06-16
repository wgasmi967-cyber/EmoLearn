import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/course_category.dart';
import '../../services/home_service.dart';
import '../Component/Component.dart';
import 'FirebaseCourseScreen.dart';
import 'course_search.dart';

// ─────────────────────────────────────────────────────
// FavoriteCoursesScreen
// Backend-backed list of user favorites (no direct Firestore access).
// ─────────────────────────────────────────────────────

class FavoriteCoursesScreen extends StatefulWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const FavoriteCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  @override
  State<FavoriteCoursesScreen> createState() => _FavoriteCoursesScreenState();
}

class _FavoriteCoursesScreenState extends State<FavoriteCoursesScreen> {
  List<Map<String, dynamic>> _favorites = const [];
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
      final favorites = await HomeService.instance.fetchFavoriteCourses();
      if (!mounted) return;
      setState(() {
        _favorites = favorites;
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

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return const Center(
        child: Text(
          'Please sign in to view favorite courses.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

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
                      'Failed to load favorites.\n$_error',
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

    final categoryDocs = filterByCourseCategory<Map<String, dynamic>>(
      items: _favorites,
      selectedCategory: widget.selectedCategory,
      dataOf: (doc) => doc,
    );
    final filteredDocs = filterAndRankCourses<Map<String, dynamic>>(
      items: categoryDocs,
      query: widget.searchQuery,
      dataOf: (doc) => doc,
    );

    if (_favorites.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.favorite_border, size: 48, color: Colors.grey),
                SizedBox(height: 12),
                Text(
                  'No favorites yet',
                  style: TextStyle(color: Colors.grey, fontSize: 16),
                ),
                SizedBox(height: 4),
                Text(
                  'Tap the heart on any course to save it here.',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (filteredDocs.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 80),
            Center(
              child: Text(
                'No results found',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: filteredDocs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final data = filteredDocs[i];
          final details = data['course_details'];
          final starterQuestions = data['starter_questions'];

          return StandardCourseCard(
            title: courseTitle(data),
            instructor: courseInstructor(data),
            description: courseDescription(data),
            topicsCount: details is List ? details.length : 0,
            starterQuestionsCount: starterQuestions is List
                ? starterQuestions.length
                : 0,
            category: resolveCourseCategory(data),
            isFavorite: true,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FirebaseCourseDetailScreen(
                    docId:
                        (data['source_doc_id'] ??
                                data['course_id'] ??
                                data['docId'] ??
                                '')
                            .toString(),
                    courseData: data,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
