import 'package:emolearn/models/course_category.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('explicit category wins over heuristic fallback', () {
    final data = <String, dynamic>{
      'category': 'art',
      'course_title': 'Advanced Physics',
      'course_description': 'Experiments and equations',
    };

    expect(resolveCourseCategory(data), CourseCategory.art);
  });

  test('falls back to course_category when category is missing', () {
    final data = <String, dynamic>{
      'course_category': 'science',
      'course_title': 'Creative writing',
    };

    expect(resolveCourseCategory(data), CourseCategory.science);
  });

  test('auto-classifies legacy technology records from content', () {
    final data = <String, dynamic>{
      'course_title': 'Flutter App Development',
      'course_description': 'Build mobile apps with Dart and widgets.',
      'course_details': ['ui', 'state management', 'mobile'],
    };

    expect(resolveCourseCategory(data), CourseCategory.technology);
  });
}
