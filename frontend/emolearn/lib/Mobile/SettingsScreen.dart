import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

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
                  child: Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.grey,
                    ),
                    child: Icon(
                      Icons.person,
                      size: profileSize * 0.50,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'User',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Middle section: list of functionality (non-functional except sign out)
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: 20),
              children: const [
                ListTile(
                  //contentPadding: EdgeInsets.symmetric(horizontal: 50),
                  leading: Icon(Icons.account_circle),
                  title: Text('Profile'),
                  enabled: false,
                ),
                ListTile(
                  leading: Icon(Icons.dashboard),
                  title: Text('Dashboard'),
                  enabled: false,
                ),
                ListTile(
                  leading: Icon(Icons.language),
                  title: Text('Language'),
                  enabled: false,
                ),
                ListTile(
                  leading: Icon(Icons.dark_mode),
                  title: Text('Dark Mode'),
                  enabled: false,
                ),
                ListTile(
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
