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

  String _currentThemeName = 'purpleWhite';

  AppThemeProvider() {
    _loadTheme();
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
      themes[_currentThemeName] ?? themes['purpleWhite']!;

  String get currentThemeName => _currentThemeName;

  ThemeData get themeData {
    return currentTheme.themeData;
  }

  bool get isDarkMode {
    return themeData.brightness == Brightness.dark;
  }

  Future<void> changeTheme(String themeName) async {
    if (themes.containsKey(themeName)) {
      _currentThemeName = themeName;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, themeName);
    }
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null && themes.containsKey(saved)) {
      _currentThemeName = saved;
      notifyListeners();
    }
  }
}
