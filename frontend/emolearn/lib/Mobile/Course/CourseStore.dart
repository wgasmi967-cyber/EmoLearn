import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../Component/Component.dart';

// ─────────────────────────────────────────────────────
// CourseStore — single source of truth for all courses
//
// Why ChangeNotifier?
//   Flutter has this built-in. No Provider/Riverpod needed.
//   Any widget that wraps itself in ListenableBuilder(listenable: store)
//   will rebuild automatically when notifyListeners() is called.
//
// Usage:
//   final store = CourseStore(); // created once in CourseScreen
//   ListenableBuilder(listenable: store, builder: (ctx, _) => ...)
//
// TODO: Replace the hardcoded list with a Firestore stream.
//   When you do, call store.setCourses(firestoreList) inside
//   the StreamBuilder in CourseScreen, and remove initState seeding.
// ─────────────────────────────────────────────────────

class CourseStore extends ChangeNotifier {
  final List<Course> _courses = [
    Course(
      id: '1',
      title: 'Creative Writing',
      instructor: 'John Doe',
      imageUrl:
          'https://lh3.googleusercontent.com/aida-public/AB6AXuByDHtqMedUhlpNtYC32lA2J3m8viy_lqRzW0GzLZy5rssDbRB7Jr0jGtcdcIH53sYOqwYjD_KAeEf939Nv5O8zVGjgJQfAyiWEpuHQLjKnpDPwuxGFTJtfiDHfbmPwvmI9tCjess9qLAacm05fwS8laT9CSumu__Nq-ZeXXjTud4vN3MpZEfcj7rG1e6OhCyny1d8hEtOKvGHgt32iR9EtcRO7uNf4byYoQ54jofu8eZ-BC87HpASS-7YQ0pgG2dsJ2CmDWZmMFmg',
      action: CardAction.progress,
      isFavorite: false,
      progress: 0.7,
      badge: '100+',
      badgeColor: const Color(0xFF8B5CF6),
      buttonLabel: 'Enroll',
      buttonFilled: true,
    ),
    Course(
      id: '2',
      title: 'Data Science Basics',
      instructor: 'Jane Smith',
      imageUrl:
          'https://lh3.googleusercontent.com/aida-public/AB6AXuByDHtqMedUhlpNtYC32lA2J3m8viy_lqRzW0GzLZy5rssDbRB7Jr0jGtcdcIH53sYOqwYjD_KAeEf939Nv5O8zVGjgJQfAyiWEpuHQLjKnpDPwuxGFTJtfiDHfbmPwvmI9tCjess9qLAacm05fwS8laT9CSumu__Nq-ZeXXjTud4vN3MpZEfcj7rG1e6OhCyny1d8hEtOKvGHgt32iR9EtcRO7uNf4byYoQ54jofu8eZ-BC87HpASS-7YQ0pgG2dsJ2CmDWZmMFmg',
      action: CardAction.progress,
      isFavorite: false,
      progress: 0.3,
      badge: '50+',
      badgeColor: const Color(0xFF4F8EF7),
      buttonLabel: 'Continue',
      buttonFilled: false,
    ),
  ];

  // ── Read ─────────────────────────────────────────────
  List<Course> get all => List.unmodifiable(_courses);
  List<Course> get favorites => _courses.where((c) => c.isFavorite).toList();

  // ── Toggle favorite ──────────────────────────────────
  // Call this from any screen — all listeners rebuild instantly.
  void toggleFavorite(String id, bool isFav) {
    final index = _courses.indexWhere((c) => c.id == id);
    if (index == -1) return;
    _courses[index] = _courses[index].copyWith(isFavorite: isFav);
    notifyListeners(); // ← this triggers rebuilds in ALL listening widgets
    // TODO: also write to Firestore here for persistence:
    // FirebaseFirestore.instance
    //   .collection('users').doc(uid).collection('favorites').doc(id)
    //   .set({...}) or .delete()
  }

  // TODO: call this when you wire up Firestore
  void setCourses(List<Course> courses) {
    _courses
      ..clear()
      ..addAll(courses);
    notifyListeners();
  }
}