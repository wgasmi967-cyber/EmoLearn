import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'Course/FirebaseCourseDetailScreen.dart';
import 'Course/course_search.dart';

class _CourseSearchItem {
  final String id;
  final String title;
  final String instructor;
  final String description;
  final Map<String, dynamic> raw;

  const _CourseSearchItem({
    required this.id,
    required this.title,
    required this.instructor,
    required this.description,
    required this.raw,
  });

  Map<String, dynamic> toSearchMap() {
    return {
      'course_title': title,
      'course_instructor': instructor,
      'course_description': description,
    };
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _searchController = TextEditingController();

  static const _quickHints = [
    'Math',
    'Spanish',
    'Java',
    'Python',
    'Geometry',
    'AI Basics',
  ];

  String get _query => _searchController.text.trim();

  ColorScheme get _colors => Theme.of(context).colorScheme;

  _CourseSearchItem _fromCourseDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    return _CourseSearchItem(
      id: doc.id,
      title: courseTitle(data),
      instructor: courseInstructor(data),
      description: courseDescription(data),
      raw: data,
    );
  }

  List<_CourseSearchItem> _ranked(List<_CourseSearchItem> items) {
    final ranked = filterAndRankCourses<_CourseSearchItem>(
      items: items,
      query: _query,
      dataOf: (item) => item.toSearchMap(),
    );

    return ranked;
  }

  Future<void> _openCourse(_CourseSearchItem item) async {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            FirebaseCourseDetailScreen(docId: item.id, courseData: item.raw),
      ),
    );
  }

  Widget _buildHeader() {
    final colors = _colors;
    return SizedBox(
      width: double.infinity,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.white, Colors.white],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.35),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Course Explorer',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Search every course in one place.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBox() {
    final colors = _colors;
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixIcon: Icon(Icons.search, size: 22, color: colors.primary),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {});
                  },
                  icon: Icon(Icons.close, color: colors.onSurfaceVariant),
                ),
          hintText: 'Search title, instructor, description...',
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _buildQuickHints() {
    if (_query.isNotEmpty) return const SizedBox.shrink();
    final colors = _colors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _quickHints
          .map(
            (hint) => ActionChip(
              label: Text(hint),
              onPressed: () {
                _searchController.text = hint;
                _searchController.selection = TextSelection.fromPosition(
                  TextPosition(offset: hint.length),
                );
                setState(() {});
              },
              backgroundColor: colors.secondaryContainer.withValues(
                alpha: 0.55,
              ),
              labelStyle: TextStyle(color: colors.onSecondaryContainer),
            ),
          )
          .toList(),
    );
  }

  Widget _buildHighlightedText(String text, TextStyle style, String query) {
    if (query.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final start = lowerText.indexOf(lowerQuery);

    if (start < 0) {
      return Text(
        text,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final end = start + lowerQuery.length;
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: style,
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: style.copyWith(
              backgroundColor: const Color(0xFFFFF59D),
              fontWeight: FontWeight.w800,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }

  Widget _buildResultCard(_CourseSearchItem item) {
    final colors = _colors;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openCourse(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 6,
              height: 98,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHighlightedText(
                      item.title,
                      TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                      _query,
                    ),
                    const SizedBox(height: 6),
                    _buildHighlightedText(
                      item.instructor,
                      TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.primary,
                      ),
                      _query,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.description.isEmpty
                          ? 'No description available.'
                          : item.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoResults() {
    final colors = _colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off_rounded,
            size: 54,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No results found',
            style: TextStyle(
              fontSize: 15,
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsList(List<_CourseSearchItem> items) {
    final ranked = _ranked(items);
    if (ranked.isEmpty) return _buildNoResults();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${ranked.length} result${ranked.length == 1 ? '' : 's'}',
            style: TextStyle(
              color: _colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ListView.builder(
          itemCount: ranked.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemBuilder: (_, i) => _buildResultCard(ranked[i]),
        ),
      ],
    );
  }

  Widget _buildBody() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('courses').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final docs = snapshot.data?.docs ?? const [];
        final items = docs.map(_fromCourseDoc).toList();
        return _buildResultsList(items);
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Search Courses'),
        backgroundColor: colors.surface,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              const SizedBox(height: 14),
              _buildSearchBox(),
              const SizedBox(height: 10),
              _buildQuickHints(),
              const SizedBox(height: 12),
              _buildBody(),
            ],
          ),
        ),
      ),
    );
  }
}
