import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../Component/Component.dart';
import 'course_search.dart';

class NewCoursesScreen extends StatelessWidget {
  final String searchQuery;

  const NewCoursesScreen({super.key, this.searchQuery = ''});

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

  DateTime? _tryParseDate(dynamic value) {
    if (value == null) return null;

    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    if (value is int) {
      // Unix timestamps can be seconds or milliseconds.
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

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterRecentCourses(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final dated = docs
        .map((doc) => MapEntry(doc, _extractUploadedDate(doc.data())))
        .where((entry) => entry.value != null)
        .map((entry) => MapEntry(entry.key, entry.value!))
        .toList();

    if (dated.isEmpty) return const [];

    dated.sort((a, b) => b.value.compareTo(a.value));

    final latestUploadedAt = dated.first.value;
    final cutoff = latestUploadedAt.subtract(const Duration(days: 7));

    final recent = dated
        .where(
          (entry) =>
              !entry.value.isBefore(cutoff) &&
              !entry.value.isAfter(latestUploadedAt),
        )
        .map((entry) => entry.key)
        .toList();

    recent.sort((a, b) {
      final da =
          _extractUploadedDate(a.data()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          _extractUploadedDate(b.data()) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });

    return recent;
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

  DateTime? _tryParseDate(dynamic value) {
    if (value == null) return null;

    if (value is Timestamp) {
      return value.toDate();
    }

    if (value is DateTime) {
      return value;
    }

    if (value is int) {
      // Unix timestamps can be seconds or milliseconds.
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

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _filterRecentCourses(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final dated = docs
        .map((doc) => MapEntry(doc, _extractUploadedDate(doc.data())))
        .where((entry) => entry.value != null)
        .map((entry) => MapEntry(entry.key, entry.value!))
        .toList();

    if (dated.isEmpty) return const [];

    dated.sort((a, b) => b.value.compareTo(a.value));

    final latestUploadedAt = dated.first.value;
    final cutoff = latestUploadedAt.subtract(const Duration(days: 7));

    final recent = dated
        .where(
          (entry) =>
              !entry.value.isBefore(cutoff) &&
              !entry.value.isAfter(latestUploadedAt),
        )
        .map((entry) => entry.key)
        .toList();

    recent.sort((a, b) {
      final da = _extractUploadedDate(a.data()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = _extractUploadedDate(b.data()) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });

    return recent;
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
        final recentDocs = _filterRecentCourses(docs);

        if (recentDocs.isEmpty) {
          return const Center(
            child: Text(
              'No new courses in the last 7 days.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        final filteredDocs =
            filterAndRankCourses<QueryDocumentSnapshot<Map<String, dynamic>>>(
              items: recentDocs,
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
