import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../Component/Component.dart';
import 'course_search.dart';

class PopularCoursesScreen extends StatelessWidget {
  final String searchQuery;

  const PopularCoursesScreen({super.key, this.searchQuery = ''});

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
        await docRef.delete();
      } else {
        await docRef.set({
          'course_id': (data['course_id'] ?? sourceDocId).toString(),
          'source_doc_id': sourceDocId,
          'course_title':
              (data['course_title'] ?? data['title'] ?? 'Untitled course')
                  .toString(),
          'course_instructor':
              (data['course_instructor'] ?? 'Unknown instructor').toString(),
          'course_description': (data['course_description'] ?? '').toString(),
          'course_details': data['course_details'] is List
              ? data['course_details']
              : const [],
          'starter_questions': data['starter_questions'] is List
              ? data['starter_questions']
              : const [],
          'extracted_at': (data['extracted_at'] ?? '').toString(),
          'saved_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    }
  }

  int _visitorsCount(Map<String, dynamic> data) {
    final raw = data['visitors_count'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  Future<void> _initializeMissingVisitorsCount(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    final batch = FirebaseFirestore.instance.batch();
    var hasWrites = false;

    for (final doc in docs) {
      final data = doc.data();
      if (!data.containsKey('visitors_count')) {
        batch.set(doc.reference, {
          'visitors_count': 0,
        }, SetOptions(merge: true));
        hasWrites = true;
      }
    }

    if (hasWrites) {
      await batch.commit();
    }
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _topPopularWithTies(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final sorted = [...docs]
      ..sort(
        (a, b) => _visitorsCount(b.data()).compareTo(_visitorsCount(a.data())),
      );

    if (sorted.length <= 7) return sorted;

    final cutoffVisitors = _visitorsCount(sorted[6].data());
    return sorted
        .where((doc) => _visitorsCount(doc.data()) >= cutoffVisitors)
        .toList();
  }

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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in first.')),
      );
      return;
    }

    final docRef = _favoriteDocRef(uid: currentUser.uid, courseKey: courseKey);

    try {
      if (isFavorite) {
        await docRef.delete();
      } else {
        await docRef.set({
          'course_id': (data['course_id'] ?? sourceDocId).toString(),
          'source_doc_id': sourceDocId,
          'course_title': (data['course_title'] ?? data['title'] ?? 'Untitled course').toString(),
          'course_instructor': (data['course_instructor'] ?? 'Unknown instructor').toString(),
          'course_description': (data['course_description'] ?? '').toString(),
          'course_details': data['course_details'] is List ? data['course_details'] : const [],
          'starter_questions': data['starter_questions'] is List ? data['starter_questions'] : const [],
          'extracted_at': (data['extracted_at'] ?? '').toString(),
          'saved_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update favorites: $e')),
      );
    }
  }

  int _visitorsCount(Map<String, dynamic> data) {
    final raw = data['visitors_count'];
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  Future<void> _initializeMissingVisitorsCount(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) async {
    final batch = FirebaseFirestore.instance.batch();
    var hasWrites = false;

    for (final doc in docs) {
      final data = doc.data();
      if (!data.containsKey('visitors_count')) {
        batch.set(doc.reference, {'visitors_count': 0}, SetOptions(merge: true));
        hasWrites = true;
      }
    }

    if (hasWrites) {
      await batch.commit();
    }
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _topPopularWithTies(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final sorted = [...docs]
      ..sort((a, b) => _visitorsCount(b.data()).compareTo(_visitorsCount(a.data())));

    if (sorted.length <= 7) return sorted;

    final cutoffVisitors = _visitorsCount(sorted[6].data());
    return sorted.where((doc) => _visitorsCount(doc.data()) >= cutoffVisitors).toList();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('courses').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'Failed to load courses: ${snapshot.error}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? const [];

        // Initialize all missing visitor counters to 0.
        _initializeMissingVisitorsCount(docs);

        if (docs.isEmpty) {
          return const Center(
            child: Text(
              'No courses found in Firebase.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        final popularDocs = _topPopularWithTies(docs);

        final filteredDocs =
            filterAndRankCourses<QueryDocumentSnapshot<Map<String, dynamic>>>(
              items: popularDocs,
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
          itemBuilder: (context, index) {
            final doc = filteredDocs[index];
            final data = doc.data();
            final courseKey = (data['course_id'] ?? doc.id).toString();
            final currentUser = FirebaseAuth.instance.currentUser;

            if (currentUser == null) {
              return FirebaseCourseCard(
                courseData: data,
                docId: doc.id,
                showFavorite: false,
              );
            }

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _favoriteDocRef(
                uid: currentUser.uid,
                courseKey: courseKey,
              ).snapshots(),
              builder: (context, favoriteSnapshot) {
                final isFavorite = favoriteSnapshot.data?.exists == true;
                return FirebaseCourseCard(
                  courseData: data,
                  docId: doc.id,
                  isFavorite: isFavorite,
                  onFavoriteTap: () => _toggleFavorite(
                    context: context,
                    courseKey: courseKey,
                    isFavorite: isFavorite,
                    data: data,
                    sourceDocId: doc.id,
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
