import 'package:emolearn/Mobile/Component/Component.dart';
import 'package:emolearn/Mobile/Course/AllCoursesScreen.dart';
import 'package:emolearn/Mobile/Course/CourseStore.dart';
import 'package:flutter/material.dart';

class MyLearningScreen extends StatefulWidget {
  const MyLearningScreen({super.key});

  @override
  State<MyLearningScreen> createState() => _MyLearningScreenState();
}

class _MyLearningScreenState extends State<MyLearningScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: MyText(text: 'My Learning'),

      ),
      body: Container( padding:EdgeInsets.all(16.0),child: AllCoursesScreen(store: CourseStore()),)
    );
  }
}
