import 'package:flutter/material.dart';
import '../Component/Component.dart';
import 'CourseStore.dart';
import 'CourseDetailScreen.dart';

// ─────────────────────────────────────────────────────
// AllCoursesScreen
//
// Receives the shared CourseStore from CourseScreen.
// ListenableBuilder rebuilds this widget whenever store.notifyListeners()
// is called (e.g. from FavoriteCoursesScreen toggling a heart).
//
// Tapping a card → CourseDetailScreen (new Scaffold, full screen).
// ─────────────────────────────────────────────────────

class AllCoursesScreen extends StatelessWidget {
  final CourseStore store;

  const AllCoursesScreen({Key? key, required this.store}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final courses = store.all;

        if (courses.isEmpty) {
          return const Center(
            child: Text('No courses available.', style: TextStyle(color: Colors.grey)),
          );
        }

        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MediaQuery.of(context).size.width > 900 ? 2 : 1,
            mainAxisSpacing: 20,
            crossAxisSpacing: 20,
            childAspectRatio: 1.5,
          ),
          itemCount: courses.length,
          itemBuilder: (ctx, i) {
            final course = courses[i];
            return GestureDetector(
              // Tap anywhere on the card → open detail screen
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CourseDetailScreen(
                    // uid and courseId are for Firestore materials.
                    // For non-classroom courses, pass the course id.
                    // TODO: pass real uid from FirebaseAuth.instance.currentUser!.uid
                    uid: 'local',
                    courseId: course.id,
                    courseName: course.title,
                  ),
                ),
              ),
              child: CourseCard(
                course: course,
                // Heart toggle updates the store → both tabs rebuild instantly
                onFavoriteToggle: store.toggleFavorite,
              ),
            );
          },
        );
      },
    );
  }
}