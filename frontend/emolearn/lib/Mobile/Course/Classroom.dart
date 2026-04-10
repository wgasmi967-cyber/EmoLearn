import 'package:flutter/material.dart';
import '../Component/Component.dart';
import 'dart:math';
import 'AllCoursesScreen.dart';
import 'FavoriteCoursesScreen.dart';
import 'ClassroomScreen.dart';
import 'NewCoursesScreen.dart';
import 'PopularCoursesScreen.dart';
import 'CourseStore.dart';
class Course extends StatefulWidget {
  Course({Key? key}) : super(key: key);

  @override
  _CourseState createState() => _CourseState();
}

class _CourseState extends State<Course> {
  int selectedIndex = 0;
  final List<String> categories = [
    'All',
    'Favorite',
    'classroom',
    'New',
    'Popular',
  ];
  final List<Widget> navigators = [
    AllCoursesScreen(store: CourseStore()),
    FavoriteCoursesScreen(store: CourseStore()),
    ClassroomScreen(),
    NewCoursesScreen(),
    PopularCoursesScreen(),
  ];
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(title: Text('Course'), backgroundColor: Colors.white),
      body: Container(
        padding: EdgeInsets.all(16),
        child: ListView(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 50,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withValues(alpha: 0.5),
                        spreadRadius: 1,
                        blurRadius: 5,
                        offset: Offset(0, 3), // changes position of shadow
                      ),
                    ],
                  ),
                  //padding: EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(width: 4),
                      Container(
                        width: size.width * 0.1,
                        child: IconButton(
                          icon: Icon(Icons.search),
                          onPressed: () {},
                        ),
                      ),
                      Spacer(),
                      Container(
                        width: size.width * 0.6,
                        child: SearchBar(
                          elevation: WidgetStateProperty.all(0),
                          shadowColor: WidgetStateProperty.all(Colors.white),
                          hintText: 'Search for a course',
                          side: WidgetStateProperty.all(BorderSide.none),
                          backgroundColor: WidgetStateProperty.all(
                            Colors.white,
                          ),
                        ),
                      ),
                      Spacer(),
                      SizedBox(
                        //alignment: Alignment.center,
                        width: size.width * 0.1,
                        child: IconButton(
                          icon: Icon(Icons.sort_outlined),
                          onPressed: () {},
                        ),
                      ),
                      SizedBox(width: 4),
                    ],
                  ),
                ),
                SizedBox(height: 16),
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
                        label: 'Language',
                        img: 'assets/images/language.png',
                        index: 2,
                      ),
                      Category(
                        label: 'Science',
                        img: 'assets/images/Painting.png',
                        index: 3,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                MyText(text: 'Choose your course'),
                SizedBox(height: 16),
                // In _CourseState — pass the callback down
                SizedBox(
                  height: 30,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: List.generate(
                        categories.length,
                        (index) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: MyButton(
                            text: categories[index],
                            isSelected: selectedIndex == index,
                            onSelected: (i) {
                              // 👈 callback with index
                              setState(() {
                                selectedIndex = i;
                              });
                            },
                            index: index, // 👈 pass index to button
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Expanded(
              child: switch (selectedIndex) {
                0 => AllCoursesScreen(store: CourseStore()),
                1 => FavoriteCoursesScreen(store: CourseStore()),
                2 => ClassroomScreen(),
                3 => NewCoursesScreen(),
                4 => PopularCoursesScreen(),
                _ => throw UnimplementedError(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

// MyButton — receives and fires the callback
class MyButton extends StatelessWidget {
  final String text;
  final bool isSelected;
  final int index;
  final void Function(int) onSelected; // 👈 typed callback

  const MyButton({
    Key? key,
    required this.text,
    required this.isSelected,
    required this.index,
    required this.onSelected,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: () {
        onSelected(index);
        //Navigator.push(context, MaterialPageRoute(builder: (context) => navigation));
      }, // 👈 fires callback with its own index
      style: ButtonStyle(
        minimumSize: WidgetStateProperty.all(Size(60, 30)),
        padding: WidgetStateProperty.all(EdgeInsets.all(2)),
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

  Category({
    Key? key,
    required this.label,
    required this.img,
    required this.index,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Size size = MediaQuery.of(context).size;
    //final bgColor = color.withValues(alpha: 0.3);
    return Container(
      width: size.width * 0.31,
      height: 90,
      margin: const EdgeInsets.only(right: 12),
      child: Stack(
        children: [
          // Purple background – covers 80% of the container from the bottom
          Positioned(
            left: 0,
            bottom: 0,
            right: 0,
            height: 100 * 0.8, // 80% of the container height (100)
            child: Container(
              decoration: BoxDecoration(
                color: colorList[index],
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
          // Text overlay – on top of both the image and the purple area
          Row(
            children: [
              Spacer(),
              SizedBox(
                //alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: 8.0,
                    top: 70,
                    //left: size.width * 0.09,
                    //right: 4,
                  ),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                      ),
                    ),
                    child: MyText(
                      text: label,
                      color: Colors.black,
                      size: 13,
                      //textAlign: TextAlign.right,
                      // Optional: add a subtle shadow so text remains readable
                      //shadows: [Shadow(offset: Offset(1, 1), blurRadius: 2, color: Colors.black38)],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
