import 'package:flutter/material.dart';
import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'FirebaseCourseScreen.dart';
import 'backend_course_list.dart';
import 'course_search.dart';

// ─────────────────────────────────────────────────────
// AllCoursesScreen
// Backend-backed list of all courses (no direct Firestore access).
// ─────────────────────────────────────────────────────

class AllCoursesScreen extends StatelessWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const AllCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  @override
  Widget build(BuildContext context) {
    return BackendCourseList(
      emptyMessage: 'No courses found.',
      transform: (courses) {
        final categoryDocs = filterByCourseCategory<Map<String, dynamic>>(
          items: courses,
          selectedCategory: selectedCategory,
          dataOf: (doc) => doc,
        );
        return filterAndRankCourses<Map<String, dynamic>>(
          items: categoryDocs,
          query: searchQuery,
          dataOf: (doc) => doc,
        );
      },
      itemBuilder: (context, data, favorites) {
        final docId = courseDocId(data);
        final courseKey = courseFavoriteKey(data);
        final details = data['course_details'];
        final starterQuestions = data['starter_questions'];
        final isFavorite = favorites.isFavorite(courseKey);

        return StandardCourseCard(
          title: courseTitle(data),
          instructor: courseInstructor(data),
          description: courseDescription(data),
          topicsCount: details is List ? details.length : 0,
          starterQuestionsCount: starterQuestions is List
              ? starterQuestions.length
              : 0,
          category: resolveCourseCategory(data),
          showFavorite: favorites.signedIn && courseKey.isNotEmpty,
          isFavorite: isFavorite,
          onFavoriteTap: favorites.signedIn && courseKey.isNotEmpty
              ? () => favorites.toggle(
                  courseKey: courseKey,
                  data: data,
                  sourceDocId: docId,
                  isFavorite: isFavorite,
                )
              : null,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => FirebaseCourseDetailScreen(
                  docId: docId,
                  courseData: data,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
