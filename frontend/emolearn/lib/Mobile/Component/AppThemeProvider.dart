import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppColors {
  final String name;
  final String label;
  final Color primaryColor;
  final Color primaryColorLight;
  final Color accentColor;
  final Color onPrimary;
  final ThemeData themeData;

  const AppColors({
    required this.name,
    required this.label,
    required this.primaryColor,
    required this.primaryColorLight,
    required this.accentColor,
    required this.onPrimary,
    required this.themeData,
  });

  Color get primary => primaryColor;
  Color get primaryLight => primaryColorLight;
  Color get primaryAccent => accentColor;
}

class AppThemeProvider extends ChangeNotifier {
  static const String _prefsKey = 'app_theme';
  static const String _defaultThemeName = 'purpleWhite';
  static const String _firestoreThemeField = 'themeName';

  static final Map<String, AppColors> themes = {
    'purpleWhite': AppColors(
      name: 'purpleWhite',
      label: 'Purple & White',
      primaryColor: Colors.deepPurple,
      primaryColorLight: Color(0xFFEDE7F6),
      accentColor: Colors.deepPurpleAccent,
      onPrimary: Colors.white,
      themeData: _buildTheme(
        primaryColor: Colors.deepPurple,
        primaryColorLight: Color(0xFFEDE7F6),
        accentColor: Colors.deepPurpleAccent,
      ),
    ),
    'redWhite': AppColors(
      name: 'redWhite',
      label: 'Red & White',
      primaryColor: Color(0xFFC62828),
      primaryColorLight: Color(0xFFFFEBEE),
      accentColor: Color(0xFFEF5350),
      onPrimary: Colors.white,
      themeData: _buildTheme(
        primaryColor: Color(0xFFC62828),
        primaryColorLight: Color(0xFFFFEBEE),
        accentColor: Color(0xFFEF5350),
      ),
    ),
    'greenWhite': AppColors(
      name: 'greenWhite',
      label: 'Green & White',
      primaryColor: Color(0xFF2E7D32),
      primaryColorLight: Color(0xFFE8F5E9),
      accentColor: Color(0xFF66BB6A),
      onPrimary: Colors.white,
      themeData: _buildTheme(
        primaryColor: Color(0xFF2E7D32),
        primaryColorLight: Color(0xFFE8F5E9),
        accentColor: Color(0xFF66BB6A),
      ),
    ),
    'blueWhite': AppColors(
      name: 'blueWhite',
      label: 'Blue & White',
      primaryColor: Color(0xFF1565C0),
      primaryColorLight: Color(0xFFE3F2FD),
      accentColor: Color(0xFF42A5F5),
      onPrimary: Colors.white,
      themeData: _buildTheme(
        primaryColor: Color(0xFF1565C0),
        primaryColorLight: Color(0xFFE3F2FD),
        accentColor: Color(0xFF42A5F5),
      ),
    ),
    'darkBlue': AppColors(
      name: 'darkBlue',
      label: 'Dark Blue',
      primaryColor: Color(0xFF0D47A1),
      primaryColorLight: Color(0xFFE8EAF6),
      accentColor: Color(0xFF1A237E),
      onPrimary: Colors.white,
      themeData: _buildTheme(
        primaryColor: Color(0xFF0D47A1),
        primaryColorLight: Color(0xFFE8EAF6),
        accentColor: Color(0xFF1A237E),
        brightness: Brightness.dark,
      ),
    ),
  };

  String _currentThemeName = _defaultThemeName;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _themeSubscription;

  AppThemeProvider() {
    _loadTheme();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _handleAuthChanged,
      onError: (error) {
        debugPrint('THEME_PROVIDER: auth listener error: $error');
      },
    );
  }

  static AppThemeProvider of(BuildContext context) {
    return Provider.of<AppThemeProvider>(context);
  }

  static ThemeData _buildTheme({
    required Color primaryColor,
    required Color primaryColorLight,
    required Color accentColor,
    Brightness brightness = Brightness.light,
  }) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: primaryColor,
          brightness: brightness,
        ).copyWith(
          primary: primaryColor,
          secondary: accentColor,
          primaryContainer: primaryColorLight,
          tertiary: accentColor,
          onPrimary: Colors.white,
        );

    final baseTheme = brightness == Brightness.dark
        ? ThemeData.dark()
        : ThemeData.light();
    return baseTheme.copyWith(
      colorScheme: scheme,
      primaryColor: primaryColor,
      scaffoldBackgroundColor: brightness == Brightness.dark
          ? const Color(0xFF081225)
          : Colors.white,
      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.dark
            ? const Color(0xFF081225)
            : Colors.white,
        foregroundColor: brightness == Brightness.dark
            ? Colors.white
            : Colors.black87,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(
          color: brightness == Brightness.dark ? Colors.white : Colors.black87,
        ),
        titleTextStyle: TextStyle(
          color: brightness == Brightness.dark ? Colors.white : Colors.black87,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        selectedItemColor: primaryColor,
        unselectedItemColor: Colors.grey,
      ),
    );
  }

  AppColors get currentTheme =>
      themes[_currentThemeName] ?? themes[_defaultThemeName]!;

  String get currentThemeName => _currentThemeName;

  ThemeData get themeData {
    return currentTheme.themeData;
  }

  bool get isDarkMode {
    return themeData.brightness == Brightness.dark;
  }

  Future<void> changeTheme(String themeName) async {
    if (!themes.containsKey(themeName)) return;

    await _applyTheme(themeName, persistLocal: true);

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    try {
      await _userThemeDoc(
        uid,
      ).set({_firestoreThemeField: themeName}, SetOptions(merge: true));
    } catch (error) {
      debugPrint('THEME_PROVIDER: failed to save theme to Firestore: $error');
    }
  }

  Future<void> _loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && themes.containsKey(saved)) {
        await _applyTheme(saved, persistLocal: false);
        return;
      }
    } catch (error) {
      debugPrint('THEME_PROVIDER: failed to load local theme: $error');
    }

    await _applyTheme(_defaultThemeName, persistLocal: false);
  }

  Future<void> _handleAuthChanged(User? user) async {
    final previousThemeSubscription = _themeSubscription;
    if (previousThemeSubscription != null) {
      await previousThemeSubscription.cancel();
    }
    _themeSubscription = null;

    if (user == null) {
      await _loadTheme();
      return;
    }

    final docRef = _userThemeDoc(user.uid);
    _themeSubscription = docRef.snapshots().listen(
      (snapshot) async {
        final data = snapshot.data();
        final saved = data?[_firestoreThemeField];

        if (saved is String && themes.containsKey(saved)) {
          await _applyTheme(saved, persistLocal: true);
          return;
        }

        await _applyTheme(_defaultThemeName, persistLocal: true);
        try {
          await docRef.set({
            _firestoreThemeField: _defaultThemeName,
          }, SetOptions(merge: true));
        } catch (error) {
          debugPrint(
            'THEME_PROVIDER: failed to seed default theme in Firestore: $error',
          );
        }
      },
      onError: (error) {
        debugPrint('THEME_PROVIDER: theme listener error: $error');
      },
    );
  }

  Future<void> _applyTheme(
    String themeName, {
    required bool persistLocal,
  }) async {
    final resolvedTheme = themes.containsKey(themeName)
        ? themeName
        : _defaultThemeName;

    if (_currentThemeName != resolvedTheme) {
      _currentThemeName = resolvedTheme;
      notifyListeners();
    }

    if (!persistLocal) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, resolvedTheme);
    } catch (error) {
      debugPrint('THEME_PROVIDER: failed to save local theme: $error');
    }
  }

  DocumentReference<Map<String, dynamic>> _userThemeDoc(String uid) {
    return FirebaseFirestore.instance.collection('users').doc(uid);
  }

  @override
  void dispose() {
    _themeSubscription?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }
}
