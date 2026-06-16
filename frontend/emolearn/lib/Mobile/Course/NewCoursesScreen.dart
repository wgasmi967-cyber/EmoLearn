import 'package:flutter/material.dart';

import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'backend_course_list.dart';
import 'course_search.dart';

class NewCoursesScreen extends StatelessWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const NewCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  DateTime? _tryParseDate(dynamic value) {
    if (value == null) return null;

    if (value is DateTime) return value;

    if (value is int) {
      if (value > 1000000000000) {
        return DateTime.fromMillisecondsSinceEpoch(value);
      }
      if (value > 1000000000) {
        return DateTime.fromMillisecondsSinceEpoch(value * 1000);
      }
    }

    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;

      final asInt = int.tryParse(trimmed);
      if (asInt != null) {
        return _tryParseDate(asInt);
      }

      return DateTime.tryParse(trimmed);
    }

    return null;
  }

  DateTime? _extractUploadedDate(Map<String, dynamic> data) {
    for (final key in const [
      'uploaded_at',
      'created_at',
      'createdAt',
      'timestamp',
      'extracted_at',
    ]) {
      final parsed = _tryParseDate(data[key]);
      if (parsed != null) return parsed;
    }
    return null;
  }

  List<Map<String, dynamic>> _filterRecentCourses(
    List<Map<String, dynamic>> docs,
  ) {
    final dated = docs
        .map((doc) => MapEntry(doc, _extractUploadedDate(doc)))
        .where((entry) => entry.value != null)
        .map((entry) => MapEntry(entry.key, entry.value!))
        .toList();

    if (dated.isEmpty) return const [];

    dated.sort((a, b) => b.value.compareTo(a.value));

    final latestUploadedAt = dated.first.value;
    final latestDay = DateTime(
      latestUploadedAt.year,
      latestUploadedAt.month,
      latestUploadedAt.day,
    );

    final recent = dated
        .where((entry) {
          final day = DateTime(
            entry.value.year,
            entry.value.month,
            entry.value.day,
          );
          return day == latestDay;
        })
        .map((entry) => entry.key)
        .toList();

    recent.sort((a, b) {
      final da =
          _extractUploadedDate(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          _extractUploadedDate(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });

    return recent;
  }

  @override
  Widget build(BuildContext context) {
    return BackendCourseList(
      emptyMessage: 'No new courses available yet.',
      transform: (courses) {
        final categoryDocs = filterByCourseCategory<Map<String, dynamic>>(
          items: courses,
          selectedCategory: selectedCategory,
          dataOf: (doc) => doc,
        );
        final recentDocs = _filterRecentCourses(categoryDocs);
        return filterAndRankCourses<Map<String, dynamic>>(
          items: recentDocs,
          query: searchQuery,
          dataOf: (doc) => doc,
        );
      },
      itemBuilder: (context, data, favorites) {
        final docId = courseDocId(data);
        final courseKey = courseFavoriteKey(data);
        final isFavorite = favorites.isFavorite(courseKey);

        return FirebaseCourseCard(
          courseData: data,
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
