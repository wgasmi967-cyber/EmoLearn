import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'Component/AppThemeProvider.dart';
import 'Component/AppLanguageProvider.dart';
import 'HomeScreen.dart';
import 'SettingsScreen.dart';
import 'CourseScreen.dart';
import 'SearchScreen.dart';
import 'MyLearningScreen.dart';

class MobileLayout extends StatefulWidget {
  const MobileLayout({super.key});

  @override
  _MobileLayoutState createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<MobileLayout> {
  int _selectedIndex = 0;
  int _homeActivationToken = 0;
  int _myLearningActivationToken = 0;

  void _onItemTapped(int index) {
    setState(() {
      if (index == 0) {
        _homeActivationToken++;
      } else if (index == 2) {
        _myLearningActivationToken++;
      }
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    final screens = <Widget>[
      HomeScreen(
        onOpenCoursesTab: () => _onItemTapped(1),
        homeActivationToken: _homeActivationToken,
      ),
      const CourseScreen(),
      MyLearningScreen(activationToken: _myLearningActivationToken),
      const SearchScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: screens),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        type: BottomNavigationBarType.fixed,
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.home),
            label: languageProvider.translate('home'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.feed),
            label: languageProvider.translate('courses'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.book),
            label: languageProvider.translate('my_learning'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.search),
            label: languageProvider.translate('search'),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.settings),
            label: languageProvider.translate('settings'),
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: appColors.primaryColor,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
      ),
    );
  }
}
