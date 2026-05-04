import 'package:emolearn/Mobile/Course/AllCoursesScreen.dart';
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
        title: const Text(
          'My Learning',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),

      ),
      body: Container( padding:EdgeInsets.all(16.0),child: const AllCoursesScreen(),)
    );
  }
}
