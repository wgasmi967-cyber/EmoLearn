import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'Settings/Profile.dart';
import 'Component/Component.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final profileSize = screenWidth * 0.3; // 50% of screen width

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Column(
        children: [
          // Top section: profile icon + user name
          Container(
            padding: const EdgeInsets.only(top: 40, bottom: 20),
            child: Column(
              children: [
                // Profile icon - 50% of screen width, square
                SizedBox(
                  width: profileSize,
                  height: profileSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      StreamBuilder<DocumentSnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('users')
                            .doc(FirebaseAuth.instance.currentUser?.uid)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (snapshot.hasData && snapshot.data!.exists) {
                            final data =
                                snapshot.data!.data() as Map<String, dynamic>;
                            final avatarType = data['avatarType'];
                            final avatarValue = data['avatarValue'];

                            if (avatarType == 'custom' && avatarValue != null) {
                              return CircleAvatar(
                                radius: profileSize / 2,
                                backgroundImage: NetworkImage(avatarValue),
                                backgroundColor: Colors.grey.withOpacity(0.5),
                              );
                            } else if (avatarType == 'preset' &&
                                avatarValue != null) {
                              // Match the assets from Component.dart
                              final extension = avatarValue == 'boy4'
                                  ? 'jpg'
                                  : 'avif';
                              final assetPath =
                                  'assets/images/$avatarValue.$extension';
                              return CircleAvatar(
                                radius: profileSize / 2,
                                backgroundImage: AssetImage(assetPath),
                                backgroundColor: Colors.grey.withOpacity(0.5),
                              );
                            }
                          }

                          return Container(
                            width: profileSize,
                            height: profileSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.grey.withOpacity(0.5),
                            ),
                            child: Icon(
                              Icons.person,
                              size: profileSize * 0.5,
                              color: Colors.white,
                            ),
                          );
                        },
                      ),

                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: profileSize * 0.25,
                          height: profileSize * 0.25,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.grey, // background of edit button
                          ),
                          child: IconButton(
                            icon: const Icon(
                              Icons.edit,
                              color: Colors.white,
                              size: 12,
                            ),
                            onPressed: () {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.white,
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(20),
                                  ),
                                ),
                                builder: (context) {
                                  return FractionallySizedBox(
                                    heightFactor: 0.8,
                                    child: const AvatarPicker(),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(FirebaseAuth.instance.currentUser?.uid)
                      .snapshots(),
                  builder: (context, snapshot) {
                    final name =
                        (snapshot.data?.data()
                            as Map<String, dynamic>?)?['name'] ??
                        'User';
                    return Text(
                      name,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Middle section: list of functionality (non-functional except sign out)
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: 20),
              children: [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    shadowColor: Colors.transparent,
                    elevation: 0,
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => Profile()),
                    );
                  },
                  child: const ListTile(
                    //contentPadding: EdgeInsets.symmetric(horizontal: 50),
                    leading: Icon(Icons.account_circle, size: 30),
                    title: Text('Profile'),
                    enabled: false,
                  ),
                ),

                const ListTile(
                  leading: Icon(Icons.dashboard),
                  title: Text('Dashboard'),
                  enabled: false,
                ),
                const ListTile(
                  leading: Icon(Icons.language),
                  title: Text('Language'),
                  enabled: false,
                ),
                const ListTile(
                  leading: Icon(Icons.dark_mode),
                  title: Text('Dark Mode'),
                  enabled: false,
                ),
                const ListTile(
                  leading: Icon(Icons.help),
                  title: Text('Help'),
                  enabled: false,
                ),
              ],
            ),
          ),
          // Bottom section: sign out button (red)
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  await FirebaseAuth.instance.signOut();
                  if (context.mounted) {
                    // Navigate to login screen; adjust route name as needed
                    Navigator.of(context).pushReplacementNamed('/login');
                  }
                },
                icon: const Icon(Icons.logout, color: Colors.white),
                label: const Text('Sign Out'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
