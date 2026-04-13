import 'package:flutter/material.dart';
import 'Component/Component.dart';
import 'Course/CourseStore.dart';
import 'Course/AllCoursesScreen.dart';
import 'Course/FavoriteCoursesScreen.dart';
import 'Course/ClassroomScreen.dart';
import 'Course/NewCoursesScreen.dart';
import 'Course/PopularCoursesScreen.dart';
import 'Pages/UploadCourse.dart';

// ─────────────────────────────────────────────────────
// CourseScreen — top-level shell
//
// Owns the CourseStore (single source of truth for courses/favorites).
// Passes the store down to AllCoursesScreen and FavoriteCoursesScreen.
// Both tabs share the SAME store instance → favorites update everywhere instantly.
// ─────────────────────────────────────────────────────

class CourseScreen extends StatefulWidget {
  const CourseScreen({Key? key}) : super(key: key);

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  int _selectedIndex = 0;

  // Single store instance — created here, shared across tabs.
  // Dispose it when this screen is removed from the tree.
  final CourseStore _store = CourseStore();

  final List<String> _tabs = ['All', 'Favorite', 'Classroom', 'New', 'Popular'];

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  Widget _activeTab() {
    switch (_selectedIndex) {
      case 0:
        return AllCoursesScreen(store: _store);
      case 1:
        return FavoriteCoursesScreen(store: _store);
      case 2:
        return const ClassroomScreen();
      case 3:
        return const NewCoursesScreen();
      case 4:
        return const PopularCoursesScreen();
      default:
        return const SizedBox();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Courses',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: IconButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const UploadCourse()),
                );
              },
              icon: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.deepPurpleAccent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.deepPurpleAccent.withOpacity(0.5),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.upload_outlined,
                      color: Colors.deepPurpleAccent,
                      size: 20,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Upload',
                      style: TextStyle(
                        color: Colors.deepPurpleAccent,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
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
            _SearchBar(size: size),
            const SizedBox(height: 16),
            // TODO: Replace with real category data from Firestore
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
                    img: 'assets/images/Painting.png',
                    index: 1,
                  ),
                  Category(
                    label: 'Art',
                    img: 'assets/images/language.png',
                    index: 2,
                  ),
                  Category(
                    label: 'Tech',
                    img: 'assets/images/Painting.png',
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
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(
                    _tabs.length,
                    (i) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _TabButton(
                        text: _tabs[i],
                        isSelected: _selectedIndex == i,
                        index: i,
                        onSelected: (i) => setState(() => _selectedIndex = i),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _activeTab()),
          ],
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final Size size;
  const _SearchBar({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.5),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const SizedBox(width: 4),
          SizedBox(
            width: size.width * 0.1,
            child: IconButton(icon: const Icon(Icons.search), onPressed: () {}),
          ),
          const Spacer(),
          SizedBox(
            width: size.width * 0.6,
            child: SearchBar(
              elevation: WidgetStateProperty.all(0),
              shadowColor: WidgetStateProperty.all(Colors.white),
              hintText: 'Search for a course',
              side: WidgetStateProperty.all(BorderSide.none),
              backgroundColor: WidgetStateProperty.all(Colors.white),
            ),
          ),
          const Spacer(),
          SizedBox(
            width: size.width * 0.1,
            child: IconButton(
              icon: const Icon(Icons.sort_outlined),
              onPressed: () {},
            ),
          ),
          const SizedBox(width: 4),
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
    return ElevatedButton(
      onPressed: () => onSelected(index),
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(const Size(60, 30)),
        padding: WidgetStateProperty.all(const EdgeInsets.all(2)),
        backgroundColor: WidgetStateProperty.all(
          isSelected ? Colors.deepPurple : Colors.white,
        ),
        foregroundColor: WidgetStateProperty.all(
          isSelected ? Colors.white : Colors.black,
        ),
        elevation: WidgetStateProperty.all(0),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      child: MyText(text: text, fontWeight: FontWeight.w600, size: 14),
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
    Key? key,
    required this.label,
    required this.img,
    required this.index,
  }) : super(key: key);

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
