enum CourseCategory { language, science, art, technology }

const List<CourseCategory> kCourseCategories = <CourseCategory>[
  CourseCategory.language,
  CourseCategory.science,
  CourseCategory.art,
  CourseCategory.technology,
];

extension CourseCategoryX on CourseCategory {
  String get key {
    switch (this) {
      case CourseCategory.language:
        return 'language';
      case CourseCategory.science:
        return 'science';
      case CourseCategory.art:
        return 'art';
      case CourseCategory.technology:
        return 'technology';
    }
  }

  String get label {
    switch (this) {
      case CourseCategory.language:
        return 'Language';
      case CourseCategory.science:
        return 'Science';
      case CourseCategory.art:
        return 'Art';
      case CourseCategory.technology:
        return 'Technology';
    }
  }

  String get description {
    switch (this) {
      case CourseCategory.language:
        return 'Grammar, reading, speaking';
      case CourseCategory.science:
        return 'Math, physics, biology';
      case CourseCategory.art:
        return 'Design, music, creativity';
      case CourseCategory.technology:
        return 'Code, AI, digital tools';
    }
  }
}

CourseCategory? parseStoredCourseCategory(dynamic value) {
  final normalized = value?.toString().trim().toLowerCase() ?? '';
  if (normalized.isEmpty) return null;

  if (_matchesStoredCategory(normalized, const <String>[
    'language',
    'languages',
    'english',
    'french',
    'francais',
    'français',
    'arabic',
    'spanish',
    'german',
    'italian',
    'linguistics',
    'vocabulary',
    'grammar',
    'translation',
  ])) {
    return CourseCategory.language;
  }

  if (_matchesStoredCategory(normalized, const <String>[
    'science',
    'math',
    'mathematics',
    'physics',
    'chemistry',
    'biology',
    'statistics',
    'algebra',
    'calculus',
    'geometry',
    'astronomy',
  ])) {
    return CourseCategory.science;
  }

  if (_matchesStoredCategory(normalized, const <String>[
    'art',
    'arts',
    'drawing',
    'painting',
    'music',
    'design',
    'creative',
    'photography',
    'illustration',
    'theater',
    'theatre',
  ])) {
    return CourseCategory.art;
  }

  if (_matchesStoredCategory(normalized, const <String>[
    'technology',
    'tech',
    'computer',
    'programming',
    'coding',
    'software',
    'web',
    'mobile',
    'ai',
    'data',
    'cyber',
  ])) {
    return CourseCategory.technology;
  }

  return null;
}

CourseCategory inferCourseCategory({
  String title = '',
  String description = '',
  Iterable<dynamic> details = const <dynamic>[],
}) {
  final titleText = title.toLowerCase();
  final bodyText = <String>[
    title,
    description,
    ...details.map((item) => item.toString()),
  ].join(' ').toLowerCase();

  final scores = <CourseCategory, int>{
    for (final category in CourseCategory.values) category: 0,
  };

  void score(
    CourseCategory category,
    List<String> keywords, {
    required int titleWeight,
    required int bodyWeight,
  }) {
    for (final keyword in keywords) {
      if (_containsKeyword(titleText, keyword)) {
        scores[category] = scores[category]! + titleWeight;
      }
      if (_containsKeyword(bodyText, keyword)) {
        scores[category] = scores[category]! + bodyWeight;
      }
    }
  }

  score(
    CourseCategory.language,
    const <String>[
      'language',
      'english',
      'french',
      'francais',
      'français',
      'arabic',
      'spanish',
      'german',
      'italian',
      'grammar',
      'vocabulary',
      'reading',
      'writing',
      'speaking',
      'pronunciation',
      'translation',
      'literature',
      'essay',
      'communication',
    ],
    titleWeight: 4,
    bodyWeight: 2,
  );

  score(
    CourseCategory.science,
    const <String>[
      'science',
      'math',
      'mathematics',
      'algebra',
      'geometry',
      'calculus',
      'statistics',
      'physics',
      'chemistry',
      'biology',
      'astronomy',
      'equation',
      'formula',
      'theorem',
      'experiment',
      'molecule',
      'cell',
      'lab',
    ],
    titleWeight: 4,
    bodyWeight: 2,
  );

  score(
    CourseCategory.art,
    const <String>[
      'art',
      'arts',
      'drawing',
      'painting',
      'design',
      'creative',
      'music',
      'guitar',
      'piano',
      'dance',
      'photography',
      'illustration',
      'sketch',
      'fashion',
      'animation',
      'theater',
      'theatre',
      'film',
    ],
    titleWeight: 4,
    bodyWeight: 2,
  );

  score(
    CourseCategory.technology,
    const <String>[
      'technology',
      'tech',
      'computer',
      'programming',
      'coding',
      'software',
      'developer',
      'algorithm',
      'database',
      'network',
      'cybersecurity',
      'cloud',
      'machine learning',
      'artificial intelligence',
      'ai',
      'data',
      'flutter',
      'react',
      'javascript',
      'python',
      'mobile',
      'web',
      'app',
      'ui',
      'ux',
    ],
    titleWeight: 4,
    bodyWeight: 2,
  );

  final sorted = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  if (sorted.isNotEmpty && sorted.first.value > 0) {
    return sorted.first.key;
  }

  return CourseCategory.technology;
}

CourseCategory resolveCourseCategory(Map<String, dynamic> data) {
  final stored =
      parseStoredCourseCategory(data['category']) ??
      parseStoredCourseCategory(data['course_category']) ??
      parseStoredCourseCategory(data['courseCategory']);

  if (stored != null) {
    return stored;
  }

  return inferCourseCategory(
    title: _courseTitle(data),
    description: _courseDescription(data),
    details: _courseDetails(data),
  );
}

String courseCategoryKey(Map<String, dynamic> data) {
  return resolveCourseCategory(data).key;
}

String courseCategoryLabel(Map<String, dynamic> data) {
  return resolveCourseCategory(data).label;
}

List<T> filterByCourseCategory<T>({
  required List<T> items,
  required CourseCategory? selectedCategory,
  required Map<String, dynamic> Function(T item) dataOf,
}) {
  if (selectedCategory == null) return items;

  return items
      .where((item) => resolveCourseCategory(dataOf(item)) == selectedCategory)
      .toList();
}

bool _matchesStoredCategory(String value, List<String> options) {
  return options.any((option) => _containsKeyword(value, option));
}

bool _containsKeyword(String text, String keyword) {
  final escapedKeyword = RegExp.escape(keyword.toLowerCase());
  final pattern = RegExp('(^|[^a-z0-9])$escapedKeyword([^a-z0-9]|\$)');
  return pattern.hasMatch(text);
}

String _courseTitle(Map<String, dynamic> data) {
  return (data['course_title'] ?? data['title'] ?? data['name'] ?? '')
      .toString();
}

String _courseDescription(Map<String, dynamic> data) {
  return (data['course_description'] ?? data['description'] ?? '').toString();
}

Iterable<dynamic> _courseDetails(Map<String, dynamic> data) {
  final details = data['course_details'];
  if (details is Iterable) return details;

  final fallbackDetails = data['details'];
  if (fallbackDetails is Iterable) return fallbackDetails;

  return const <dynamic>[];
}
