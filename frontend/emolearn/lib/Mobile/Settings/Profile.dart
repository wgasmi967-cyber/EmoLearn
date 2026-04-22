import 'package:emolearn/Mobile/Component/Component.dart';
import 'package:flutter/material.dart';
import '../Component/Component.dart';
class Profile extends StatelessWidget {
  const Profile({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Profile'),
      backgroundColor: Colors.white,),
      body: Container(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            
            TextField(
              decoration: InputDecoration(
                hintText: 'Enter your name',
                border: InputBorder.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
