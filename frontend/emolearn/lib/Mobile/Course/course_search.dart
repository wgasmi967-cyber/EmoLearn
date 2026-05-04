typedef CourseDataMapper<T> = Map<String, dynamic> Function(T item);

class CourseSearchResult<T> {
  final T item;
  final int priority;
  final String title;

  const CourseSearchResult({
    required this.item,
    required this.priority,
    required this.title,
  });
}

String _normalizeField(dynamic value) {
  if (value == null) return '';
  return value.toString().trim().toLowerCase();
}

String courseTitle(Map<String, dynamic> data) {
  return (data['course_title'] ?? data['title'] ?? 'Untitled course')
      .toString();
}

String courseInstructor(Map<String, dynamic> data) {
  return (data['course_instructor'] ??
          data['instructor'] ??
          'Unknown instructor')
      .toString();
}

String courseDescription(Map<String, dynamic> data) {
  return (data['course_description'] ?? data['description'] ?? '').toString();
}

int? _matchPriority({
  required String query,
  required String title,
  required String instructor,
  required String description,
}) {
  if (title.contains(query)) return 0;
  if (instructor.contains(query)) return 1;
  if (description.contains(query)) return 2;
  return null;
}

List<T> filterAndRankCourses<T>({
  required List<T> items,
  required String query,
  required CourseDataMapper<T> dataOf,
}) {
  final normalizedQuery = query.trim().toLowerCase();
  if (normalizedQuery.isEmpty) return items;

  final ranked = <CourseSearchResult<T>>[];

  for (final item in items) {
    final data = dataOf(item);
    final rawTitle = courseTitle(data);
    final title = _normalizeField(rawTitle);
    final instructor = _normalizeField(courseInstructor(data));
    final description = _normalizeField(courseDescription(data));

    final priority = _matchPriority(
      query: normalizedQuery,
      title: title,
      instructor: instructor,
      description: description,
    );

    if (priority != null) {
      ranked.add(
        CourseSearchResult<T>(item: item, priority: priority, title: rawTitle),
      );
    }
  }

  ranked.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  });

  return ranked.map((e) => e.item).toList();
}
