import 'package:flutter/foundation.dart';

import '../services/home_service.dart';

class HomeBootstrapProvider extends ChangeNotifier {
  String? _userId;
  Map<String, dynamic>? _userData;
  Map<String, dynamic>? _recentCourse;
  List<Map<String, dynamic>> _exploreCourses = const [];
  Set<String> _favoriteCourseKeys = const <String>{};
  bool _isLoading = false;
  String? _error;
  Future<void>? _activeLoad;

  String? get userId => _userId;
  Map<String, dynamic>? get userData => _userData;
  Map<String, dynamic>? get recentCourse => _recentCourse;
  List<Map<String, dynamic>> get exploreCourses => _exploreCourses;
  Set<String> get favoriteCourseKeys => _favoriteCourseKeys;
  bool get isLoading => _isLoading;
  String? get error => _error;

  bool get hasBootstrapData =>
      _userData != null || _recentCourse != null || _exploreCourses.isNotEmpty;

  Future<void> preloadForUser(String uid, {bool force = false}) async {
    if (!force && _userId == uid && hasBootstrapData) return;
    if (_isLoading && _activeLoad != null && _userId == uid) {
      return _activeLoad!;
    }

    _userId = uid;
    _isLoading = true;
    _error = null;
    notifyListeners();

    _activeLoad = _loadHomeSnapshot();
    return _activeLoad!;
  }

  Future<void> _loadHomeSnapshot() async {
    try {
      final snapshot = await HomeService.instance.fetchHomeSnapshot();
      _applySnapshot(snapshot);
    } catch (e) {
      _error = e.toString();
      _userData ??= null;
      _recentCourse ??= null;
      _exploreCourses = _exploreCourses.isEmpty ? const [] : _exploreCourses;
      _favoriteCourseKeys = _favoriteCourseKeys.isEmpty
          ? const <String>{}
          : _favoriteCourseKeys;
    } finally {
      _isLoading = false;
      _activeLoad = null;
      notifyListeners();
    }
  }

  Future<void> refresh({String? userId}) async {
    final uid = userId ?? _userId;
    if (uid == null) return;
    await preloadForUser(uid, force: true);
  }

  void applySnapshot(HomeSnapshot snapshot, {String? userId}) {
    if (userId != null) _userId = userId;
    _applySnapshot(snapshot);
    _error = null;
    notifyListeners();
  }

  void _applySnapshot(HomeSnapshot snapshot) {
    _userData = snapshot.user;
    _recentCourse = snapshot.recentCourse;
    _exploreCourses = snapshot.exploreCourses;
    _favoriteCourseKeys = snapshot.favoriteCourseKeys;
  }

  void replaceFavoriteKeys(Set<String> keys) {
    if (setEquals(_favoriteCourseKeys, keys)) return;
    _favoriteCourseKeys = Set<String>.from(keys);
    notifyListeners();
  }

  void setFavoriteKey(String key, bool isFavorite) {
    final next = Set<String>.from(_favoriteCourseKeys);
    if (isFavorite) {
      next.add(key);
    } else {
      next.remove(key);
    }
    _favoriteCourseKeys = next;
    notifyListeners();
  }

  void clear() {
    _userId = null;
    _userData = null;
    _recentCourse = null;
    _exploreCourses = const [];
    _favoriteCourseKeys = const <String>{};
    _isLoading = false;
    _error = null;
    notifyListeners();
  }
}
