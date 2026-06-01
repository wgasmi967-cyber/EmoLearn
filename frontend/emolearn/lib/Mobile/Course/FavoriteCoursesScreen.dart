import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../models/course_category.dart';
import '../Component/Component.dart';
import 'FirebaseCourseScreen.dart';
import 'course_search.dart';

// ─────────────────────────────────────────────────────
// FavoriteCoursesScreen
// Firebase-backed list of user favorites.
// ─────────────────────────────────────────────────────

class FavoriteCoursesScreen extends StatelessWidget {
  final String searchQuery;
  final CourseCategory? selectedCategory;

  const FavoriteCoursesScreen({
    super.key,
    this.searchQuery = '',
    this.selectedCategory,
  });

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

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('Favorite_Courses')
          .orderBy('saved_at', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError && !snapshot.hasData) {
          return Center(
            child: Text(
              'Failed to load favorites: ${snapshot.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Center(
            child: Column(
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

            final detailsCount = details is List ? details.length : 0;
            final questionsCount = starterQuestions is List
                ? starterQuestions.length
                : 0;

            return StandardCourseCard(
              title: title,
              instructor: instructor,
              description: description,
              topicsCount: detailsCount,
              starterQuestionsCount: questionsCount,
              category: resolveCourseCategory(data),
              isFavorite: true,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FirebaseCourseDetailScreen(
                      docId:
                          (data['source_doc_id'] ?? data['course_id'] ?? doc.id)
                              .toString(),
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
  }
}
