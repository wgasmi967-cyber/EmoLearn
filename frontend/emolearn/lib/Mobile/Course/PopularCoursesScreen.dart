import 'package:flutter/material.dart';

import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'backend_course_list.dart';
import 'course_search.dart';

class PopularCoursesScreen extends StatelessWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const PopularCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  int _visitorsCount(Map<String, dynamic> data) {
    final raw = data['visitors_count'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  List<Map<String, dynamic>> _topPopularCourses(
    List<Map<String, dynamic>> docs,
  ) {
    final sorted = [...docs]
      ..sort((a, b) => _visitorsCount(b).compareTo(_visitorsCount(a)));
    return sorted.take(3).toList();
  }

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
        final popularDocs = _topPopularCourses(categoryDocs);
        return filterAndRankCourses<Map<String, dynamic>>(
          items: popularDocs,
          query: searchQuery,
          dataOf: (doc) => doc,
        );
      },
      itemBuilder: (context, data, favorites) {
        final docId = courseDocId(data);
        final courseKey = courseFavoriteKey(data);
        final isFavorite = favorites.isFavorite(courseKey);

        return FirebaseCourseCard(
          courseData: {...data, 'show_popular_stats': true},
          docId: docId,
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
        );
      },
    );
  }
}
