import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../Mobile/MobileLayout.dart';
import '../Web/WebLayout.dart';
import 'LoginPage.dart';
// change the main call *********************** 
class AuthGate1 extends StatelessWidget { 
  const AuthGate1({super.key});

  static const double kMobileBreakpoint = 600;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      // StreamBuilder listens to auth state in real time.
      // If user logs in or out anywhere, the app reacts automatically.
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // Still checking auth state
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // Not logged in → show login screen
        if (!snapshot.hasData || snapshot.data == null) {
          return const LoginScreen();
        }

        // Logged in → verify Firestore user document exists to prevent flashing Home
        // while LoginScreen checks and deletes invalid users.
        return FutureBuilder<DocumentSnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(snapshot.data!.uid)
              .get(),
          builder: (context, userSnapshot) {
            // While checking Firestore, show loading indicator
            if (userSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // If user document exists, show the app
            if (userSnapshot.hasData && userSnapshot.data!.exists) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= kMobileBreakpoint) {
                    return WebLayout();
                  }
                  return MobileLayout();
                },
              );
            }

            // If user document does NOT exist (e.g. Google Sign In without registration),
            // show a loading indicator or empty scaffold while LoginScreen logic handles the cleanup.
            // We don't want to show the Home Page here.
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          },
        );
      },
    );
  }
}
