import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'FirebaseCourseScreen.dart';
import 'course_search.dart';

// ─────────────────────────────────────────────────────
// AllCoursesScreen
// Firebase-backed list of all courses.
// ─────────────────────────────────────────────────────

class AllCoursesScreen extends StatelessWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;
  static const Duration _favoriteWriteTimeout = Duration(seconds: 6);

  const AllCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

  DocumentReference<Map<String, dynamic>> _favoriteDocRef({
    required String uid,
    required String courseKey,
  }) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('Favorite_Courses')
        .doc(courseKey);
  }

  Future<void> _toggleFavorite({
    required BuildContext context,
    required String courseKey,
    required bool isFavorite,
    required Map<String, dynamic> data,
    required String sourceDocId,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final docRef = _favoriteDocRef(uid: currentUser.uid, courseKey: courseKey);

    try {
      if (isFavorite) {
        await docRef.delete().timeout(_favoriteWriteTimeout);
      } else {
        await docRef
            .set({
              'course_id': (data['course_id'] ?? sourceDocId).toString(),
              'source_doc_id': sourceDocId,
              'course_title':
                  (data['course_title'] ?? data['title'] ?? 'Untitled course')
                      .toString(),
              'course_instructor':
                  (data['course_instructor'] ?? 'Unknown instructor')
                      .toString(),
              'course_description': (data['course_description'] ?? '')
                  .toString(),
              'course_details': data['course_details'] is List
                  ? data['course_details']
                  : const [],
              'starter_questions': data['starter_questions'] is List
                  ? data['starter_questions']
                  : const [],
              'category': courseCategoryKey(data),
              'extracted_at': (data['extracted_at'] ?? '').toString(),
              'saved_at': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true))
            .timeout(_favoriteWriteTimeout);
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('courses').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError && !snapshot.hasData) {
          return Center(
            child: Text(
              'Failed to load courses: ${snapshot.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No courses found in Firebase.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        final categoryDocs =
            filterByCourseCategory<QueryDocumentSnapshot<Map<String, dynamic>>>(
              items: docs,
              selectedCategory: selectedCategory,
              dataOf: (doc) => doc.data(),
            );

        final filteredDocs =
            filterAndRankCourses<QueryDocumentSnapshot<Map<String, dynamic>>>(
              items: categoryDocs,
              query: searchQuery,
              dataOf: (doc) => doc.data(),
            );

        if (filteredDocs.isEmpty) {
          return const Center(
            child: Text(
              'No results found',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: filteredDocs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final doc = filteredDocs[i];
            final data = doc.data();
            final title =
                (data['course_title'] ?? data['title'] ?? 'Untitled course')
                    .toString();
            final instructor =
                (data['course_instructor'] ?? 'Unknown instructor').toString();
            final description = (data['course_description'] ?? '').toString();
            final details = data['course_details'];
            final starterQuestions = data['starter_questions'];
            final courseKey = (data['course_id'] ?? doc.id).toString();
            final currentUser = FirebaseAuth.instance.currentUser;

            final detailsCount = details is List ? details.length : 0;
            final questionsCount = starterQuestions is List
                ? starterQuestions.length
                : 0;

            if (currentUser == null) {
              return StandardCourseCard(
                title: title,
                instructor: instructor,
                description: description,
                topicsCount: detailsCount,
                starterQuestionsCount: questionsCount,
                category: resolveCourseCategory(data),
                showFavorite: false,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FirebaseCourseDetailScreen(
                        docId: doc.id,
                        courseData: data,
                      ),
                    ),
                  );
                },
              );
            }

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _favoriteDocRef(
                uid: currentUser.uid,
                courseKey: courseKey,
              ).snapshots(),
              builder: (context, favoriteSnapshot) {
                final isFavorite = favoriteSnapshot.data?.exists == true;
                return StandardCourseCard(
                  title: title,
                  instructor: instructor,
                  description: description,
                  topicsCount: detailsCount,
                  starterQuestionsCount: questionsCount,
                  category: resolveCourseCategory(data),
                  isFavorite: isFavorite,
                  onFavoriteTap: () => _toggleFavorite(
                    context: context,
                    courseKey: courseKey,
                    isFavorite: isFavorite,
                    data: data,
                    sourceDocId: doc.id,
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => FirebaseCourseDetailScreen(
                          docId: doc.id,
                          courseData: data,
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
