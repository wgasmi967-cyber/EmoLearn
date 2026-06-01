import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'CourseDetailScreen.dart';
import '../Pages/ClassroomPage.dart'; // for ClassroomService.connectAndFetch
import 'course_search.dart';

// ─────────────────────────────────────────────────────
// ClassroomScreen
//
// Shows the list of Google Classroom courses the user has joined.
// Data comes from Firestore: users/{uid}/courses (saved by ClassroomService).
//
// If not connected yet → shows a "Connect" button.
// If connected → streams the course list live from Firestore.
// Tapping a course → CourseDetailScreen (new Scaffold).
// ─────────────────────────────────────────────────────

class ClassroomScreen extends StatefulWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const ClassroomScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  @override
  State<ClassroomScreen> createState() => _ClassroomScreenState();
}

class _ClassroomScreenState extends State<ClassroomScreen> {
  bool _isSyncing = false;
  static const Duration _connectTimeout = Duration(seconds: 20);

  bool _isClassroomCourse(Map<String, dynamic> data) {
    final source = data['source'];
    if (source == 'classroom') {
      return true;
    }

    if (source == 'rag_upload') {
      return false;
    }

    // Legacy Classroom docs may not have a source yet, so keep them if they
    // still look like Classroom sync records.
    return data.containsKey('alternateLink') ||
        data.containsKey('teacherGroupEmail') ||
        data.containsKey('courseState');
  }

  Future<void> _connect() async {
    setState(() => _isSyncing = true);
    debugPrint('CLASSROOM: connecting and fetching courses');
    try {
      await ClassroomService.connectAndFetch().timeout(_connectTimeout);
      debugPrint('CLASSROOM: connect and fetch complete');
    } on TimeoutException catch (e) {
      debugPrint('CLASSROOM: connect timeout: $e');
    } catch (e) {
      debugPrint('CLASSROOM: connect error: $e');
    }
    if (mounted) setState(() => _isSyncing = false);
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const Center(
        child: Text(
          'Sign in to see your classroom courses.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('courses')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError && !snapshot.hasData) {
          return Center(
            child: Text(
              'Failed to load Classroom courses: ${snapshot.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final docs = (snapshot.data?.docs ?? [])
            .where(
              (doc) => _isClassroomCourse(doc.data() as Map<String, dynamic>),
            )
            .toList();

        // No courses → not connected yet or no courses in Classroom
        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 56,
                  color: Colors.grey.shade300,
                ),
                const SizedBox(height: 16),
                const Text(
                  'No Classroom courses yet',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Connect your Google Classroom account to see your joined courses here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _isSyncing ? null : _connect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A73E8),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                    elevation: 0,
                  ),
                  icon: _isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.school_outlined, size: 18),
                  label: Text(
                    _isSyncing ? 'Connecting...' : 'Connect Google Classroom',
                  ),
                ),
              ],
            ),
          );
        }

        final categoryDocs = filterByCourseCategory<QueryDocumentSnapshot>(
          items: docs,
          selectedCategory: widget.selectedCategory,
          dataOf: (doc) => doc.data() as Map<String, dynamic>,
        );

        final filteredDocs = filterAndRankCourses<QueryDocumentSnapshot>(
          items: categoryDocs,
          query: widget.searchQuery,
          dataOf: (doc) => doc.data() as Map<String, dynamic>,
        );

        if (filteredDocs.isEmpty) {
          return const Center(
            child: Text(
              'No results found',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        // Has courses — show list
        return RefreshIndicator(
          // Pull to refresh re-syncs from Google Classroom API
          onRefresh: _connect,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: filteredDocs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final data = filteredDocs[i].data() as Map<String, dynamic>;
              return _ClassroomCourseTile(
                data: data,
                uid: uid,
                onTap: () {
                  final currentUser = FirebaseAuth.instance.currentUser;
                  if (currentUser != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CourseDetailScreen(
                          uid: currentUser.uid,
                          courseId: data['id'].toString(),
                          courseName: data['name'] ?? 'Course',
                        ),
                      ),
                    );
                  }
                },
              );
            },
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────
// Single classroom course row
// ─────────────────────────────────────────────────────
class _ClassroomCourseTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final String uid;
  final VoidCallback onTap;

  const _ClassroomCourseTile({
    required this.data,
    required this.uid,
    required this.onTap,
  });

  // Consistent color per course name (same logic as ClassroomPage)
  Color _courseColor(String name) {
    const colors = [
      Color(0xFF4F8EF7),
      Color(0xFF8B5CF6),
      Color(0xFF06B6D4),
      Color(0xFF10B981),
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFFEC4899),
    ];
    final index = name.codeUnits.fold(0, (a, b) => a + b) % colors.length;
    return colors[index];
  }

  @override
  Widget build(BuildContext context) {
    final name = data['name'] ?? 'Unnamed Course';
    final section = data['section'] ?? '';
    final description = data['description'] ?? '';
    final category = resolveCourseCategory(data);
    final color = _courseColor(name);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.withValues(alpha: 0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Color avatar
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(
                    color: color,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (section.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      section,
                      style: TextStyle(
                        fontSize: 12,
                        color: color,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 8),
                  CourseCategoryBadge(category: category),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.grey.shade400, size: 20),
          ],
        ),
      ),
    );
  }
}
