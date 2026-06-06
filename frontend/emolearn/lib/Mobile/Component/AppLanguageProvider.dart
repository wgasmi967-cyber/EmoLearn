import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLanguage {
  final String code;
  final String name;
  final String nativeName;
  final bool isRTL;

  AppLanguage({
    required this.code,
    required this.name,
    required this.nativeName,
    this.isRTL = false,
  });
}

class AppLanguageProvider extends ChangeNotifier {
  static const String _prefsKey = 'app_language';

  static final List<AppLanguage> supportedLanguages = [
    AppLanguage(code: 'en', name: 'English', nativeName: 'English'),
    AppLanguage(code: 'fr', name: 'French', nativeName: 'Français'),
    AppLanguage(code: 'ar', name: 'Arabic', nativeName: 'العربية', isRTL: true),
  ];

  String _currentLanguageCode = 'en';

  AppLanguageProvider() {
    _loadLanguage();
  }

  AppLanguage get currentLanguage => supportedLanguages.firstWhere(
    (l) => l.code == _currentLanguageCode,
    orElse: () => supportedLanguages[0],
  );

  String get currentLanguageCode => _currentLanguageCode;

  Locale get locale => Locale(_currentLanguageCode);

  Future<void> changeLanguage(String languageCode) async {
    if (_currentLanguageCode == languageCode) return;
    _currentLanguageCode = languageCode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, languageCode);
  }

  Future<void> _loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null && supportedLanguages.any((l) => l.code == saved)) {
      _currentLanguageCode = saved;
      notifyListeners();
    }
  }

  // Translation Map
  static final Map<String, Map<String, String>> _translations = {
    'en': {
      'settings': 'Settings',
      'profile': 'Profile',
      'dashboard': 'Dashboard',
      'language': 'Language',
      'theme': 'Theme',
      'help': 'Help',
      'wardrobe': 'Wardrobe',
      'wardrobe_subtitle':
          'Refresh EmoLearn with presets, camera shots, or your own photo.',
      'open_wardrobe': 'Open wardrobe',
      'sign_out': 'Sign Out',
      'choose_language': 'Choose Language',
      'home': 'Home',
      'courses': 'Courses',
      'search': 'Search',
      'my_learning': 'My Learning',
      'tip_of_day': 'Tip of the day',
      'recent_course': 'Recent Course',
      'explore': 'Explore',
      'view_more': 'View more',
      'learned_today': 'Learned Today',
      'my_badges': 'My Badges',
      'streaks': 'Streaks',
      'accuracy': 'Accuracy',
      'quiz': 'Assignment',
      'submit': 'Submit',
      'correct': 'Correct!',
      'incorrect': 'Incorrect!',
      'next': 'Next',
      'choose_theme': 'Choose Theme',
      'all': 'All',
      'favorite': 'Favorite',
      'classroom': 'Classroom',
      'new': 'New',
      'popular': 'Popular',
      'search_hint': 'Search courses...',
      'upload': 'Upload',
    },
    'fr': {
      'settings': 'Paramètres',
      'profile': 'Profil',
      'dashboard': 'Tableau de bord',
      'language': 'Langue',
      'theme': 'Thème',
      'help': 'Aide',
      'wardrobe': 'Garde-robe',
      'wardrobe_subtitle':
          'Rafraîchissez EmoLearn avec des préréglages, la caméra ou votre photo.',
      'open_wardrobe': 'Ouvrir la garde-robe',
      'sign_out': 'Déconnexion',
      'choose_language': 'Choisir la langue',
      'home': 'Accueil',
      'courses': 'Cours',
      'search': 'Recherche',
      'my_learning': 'Mon apprentissage',
      'tip_of_day': 'Conseil du jour',
      'recent_course': 'Cours récent',
      'explore': 'Explorer',
      'view_more': 'Voir plus',
      'learned_today': 'Appris aujourd\'hui',
      'my_badges': 'Mes badges',
      'streaks': 'Séries',
      'accuracy': 'Précision',
      'quiz': 'Devoir',
      'submit': 'Soumettre',
      'correct': 'Correct !',
      'incorrect': 'Incorrect !',
      'next': 'Suivant',
      'choose_theme': 'Choisir le thème',
      'all': 'Tous',
      'favorite': 'Favoris',
      'classroom': 'Classe',
      'new': 'Nouveau',
      'popular': 'Populaire',
      'search_hint': 'Rechercher des cours...',
      'upload': 'Télécharger',
    },
    'ar': {
      'settings': 'الإعدادات',
      'profile': 'الملف الشخصي',
      'dashboard': 'لوحة القيادة',
      'language': 'اللغة',
      'theme': 'المظهر',
      'help': 'المساعدة',
      'wardrobe': 'الخزانة',
      'wardrobe_subtitle':
          'جدّد مظهر EmoLearn عبر القوالب أو الكاميرا أو صورتك الخاصة.',
      'open_wardrobe': 'افتح الخزانة',
      'sign_out': 'تسجيل الخروج',
      'choose_language': 'اختر اللغة',
      'home': 'الرئيسية',
      'courses': 'الدورات',
      'search': 'بحث',
      'my_learning': 'تعلمي',
      'tip_of_day': 'نصيحة اليوم',
      'recent_course': 'الدورة الأخيرة',
      'explore': 'استكشاف',
      'view_more': 'عرض المزيد',
      'learned_today': 'تعلمت اليوم',
      'my_badges': 'أوسمتي',
      'streaks': 'سلاسل',
      'accuracy': 'الدقة',
      'quiz': 'واجب',
      'submit': 'إرسال',
      'correct': 'صحيح!',
      'incorrect': 'خطأ!',
      'next': 'التالي',
      'choose_theme': 'اختر المظهر',
      'all': 'الكل',
      'favorite': 'المفضلة',
      'classroom': 'الفصل الدراسي',
      'new': 'جديد',
      'popular': 'شائع',
      'search_hint': 'البحث عن الدورات...',
      'upload': 'رفع',
    },
  };

  String translate(String key) {
    return _translations[_currentLanguageCode]?[key] ?? key;
  }
}
