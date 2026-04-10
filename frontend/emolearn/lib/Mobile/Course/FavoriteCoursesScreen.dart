import 'package:flutter/material.dart';
import '../Component/Component.dart';
import 'CourseStore.dart';
import 'CourseDetailScreen.dart';

// ─────────────────────────────────────────────────────
// FavoriteCoursesScreen
//
// Reads store.favorites — the filtered subset of store.all
// where isFavorite == true.
//
// ListenableBuilder means: when AllCoursesScreen toggles a heart,
// store.notifyListeners() fires, and THIS screen rebuilds too —
// showing or removing the course instantly, no extra code needed.
// ─────────────────────────────────────────────────────

class FavoriteCoursesScreen extends StatelessWidget {
  final CourseStore store;

  const FavoriteCoursesScreen({Key? key, required this.store}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final favorites = store.favorites;

        if (favorites.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.favorite_border, size: 48, color: Colors.grey),
                SizedBox(height: 12),
                Text('No favorites yet', style: TextStyle(color: Colors.grey, fontSize: 16)),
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

        return ListView.separated(
          itemCount: favorites.length,
          separatorBuilder: (_, __) => const SizedBox(height: 16),
          itemBuilder: (ctx, i) {
            final course = favorites[i];
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CourseDetailScreen(
                    uid: 'local', // TODO: real uid
                    courseId: course.id,
                    courseName: course.title,
                  ),
                ),
              ),
              child: CourseCard(
                course: course,
                // Unfavoriting here also updates AllCoursesScreen — same store
                onFavoriteToggle: store.toggleFavorite,
              ),
            );
          },
        );
      },
    );
  }
}