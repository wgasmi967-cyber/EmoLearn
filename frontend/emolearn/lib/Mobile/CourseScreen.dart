import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'Component/Component.dart';
import 'Course/AllCoursesScreen.dart';
import 'Course/FavoriteCoursesScreen.dart';
import 'Course/ClassroomScreen.dart';
import 'Course/NewCoursesScreen.dart';
import 'Course/PopularCoursesScreen.dart';
import 'Pages/UploadCourse.dart';

class CourseScreen extends StatefulWidget {
  const CourseScreen({super.key});

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  int _selectedIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  Widget _activeTab() {
    switch (_selectedIndex) {
      case 0:
        return AllCoursesScreen(searchQuery: _searchQuery);
      case 1:
        return FavoriteCoursesScreen(searchQuery: _searchQuery);
      case 2:
        return ClassroomScreen(searchQuery: _searchQuery);
      case 3:
        return NewCoursesScreen(searchQuery: _searchQuery);
      case 4:
        return PopularCoursesScreen(searchQuery: _searchQuery);
      default:
        return const SizedBox();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    final List<String> tabs = [
      languageProvider.translate('all'),
      languageProvider.translate('favorite'),
      languageProvider.translate('classroom'),
      languageProvider.translate('new'),
      languageProvider.translate('popular'),
    ];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          languageProvider.translate('courses'),
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const UploadCourse()),
              );
            },
            child: Container(
              margin: const EdgeInsets.only(right: 16, top: 10, bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: appColors.accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: appColors.accentColor.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.upload_outlined,
                    color: appColors.accentColor,
                    size: 20,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    languageProvider.translate('upload'),
                    style: TextStyle(
                      color: appColors.accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SearchBar(
              size: size,
              languageProvider: languageProvider,
              controller: _searchController,
              onChanged: (value) {
                setState(() => _searchQuery = value);
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 100,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Category(
                    label: 'Language',
                    img: 'assets/images/language.png',
                    index: 0,
                  ),
                  Category(
                    label: 'Science',
                    img: 'assets/images/science.png',
                    index: 1,
                  ),
                  Category(
                    label: 'Art',
                    img: 'assets/images/art.png',
                    index: 2,
                  ),
                  Category(
                    label: 'Tech',
                    img: 'assets/images/tech.png',
                    index: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            MyText(text: 'Choose your course'),
            const SizedBox(height: 8),
            SizedBox(
              height: 30,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: tabs.length,
                itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _TabButton(
                    text: tabs[i],
                    isSelected: _selectedIndex == i,
                    index: i,
                    onSelected: (index) {
                      setState(() => _selectedIndex = index);
                    },
                  ),
                ),
              ),
            ),
          ];
        },
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _activeTab(),
        ),
      ),
    );
  }
}

class Category extends StatelessWidget {
  final String label;
  final String img;
  final int index;

  static const List<Color> colorList = [
    Color.fromARGB(255, 194, 168, 239),
    Color.fromARGB(255, 199, 229, 254),
    Color.fromARGB(255, 250, 201, 246),
    Color.fromARGB(255, 207, 250, 208),
    Color.fromARGB(255, 201, 208, 213),
    Color.fromARGB(255, 166, 197, 185),
    Color.fromARGB(255, 255, 238, 212),
    Color.fromARGB(255, 254, 252, 216),
    Color.fromARGB(255, 178, 227, 240),
  ];

  const Category({
    super.key,
    required this.label,
    required this.img,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Container(
      width: size.width * 0.31,
      height: 90,
      margin: const EdgeInsets.only(right: 12),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            bottom: 0,
            right: 0,
            height: 80,
            child: Container(
              decoration: BoxDecoration(
                color: colorList[index % colorList.length],
                borderRadius: const BorderRadius.all(Radius.circular(16)),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              image: DecorationImage(image: AssetImage(img), fit: BoxFit.cover),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          Row(
            children: [
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 8.0, top: 70),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      bottomLeft: Radius.circular(16),
                    ),
                  ),
                  child: MyText(text: label, color: Colors.black, size: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String text;
  final bool isSelected;
  final int index;
  final void Function(int) onSelected;

  const _TabButton({
    required this.text,
    required this.isSelected,
    required this.index,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    return ElevatedButton(
      onPressed: () => onSelected(index),
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(60, 24)),
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(horizontal: 12),
        ),
        backgroundColor: WidgetStateProperty.all(
          isSelected ? appColors.primaryColor : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.all(
          isSelected ? Colors.white : Colors.black,
        ),
        elevation: WidgetStateProperty.all(0),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        ),
        side: WidgetStateProperty.all(BorderSide.none),
      ),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final Size size;
  final AppLanguageProvider languageProvider;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchBar({
    required this.size,
    required this.languageProvider,
    required this.controller,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 35,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.2),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(Icons.search, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              decoration: InputDecoration(
                hintText: languageProvider.translate('search_hint'),
                border: InputBorder.none,
                hintStyle: const TextStyle(color: Colors.grey),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
