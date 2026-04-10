import 'package:flutter/material.dart';
import 'HomeScreen.dart';
import 'SettingsScreen.dart';
import 'CourseScreen.dart';
import 'SearchScreen.dart';
import 'MyLearningScreen.dart';
import 'Course/AllCoursesScreen.dart';
import 'Course/CourseStore.dart';

class MobileLayout extends StatefulWidget {
  const MobileLayout({super.key});

  @override
  _MobileLayoutState createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<MobileLayout> {
  int _selectedIndex = 0;

  // Only TOP-LEVEL destinations belong here.
  // Detail screens, modals, or one-off flows → Navigator.push() instead.
  static final List<Widget> _screens = <Widget>[
    const HomeScreen(),
    const CourseScreen(),
    AllCoursesScreen(store: CourseStore()),
    const SearchScreen(),
    const SettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _screens),
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        type: BottomNavigationBarType.fixed, // Required when items > 3
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.feed), label: 'Course'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'My Learning'),
          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.deepPurple,
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
      ),
    );
  }
}
