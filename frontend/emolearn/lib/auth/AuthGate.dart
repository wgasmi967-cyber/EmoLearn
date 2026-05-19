import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../Mobile/MobileLayout.dart';
import '../Web/WebLayout.dart';
import 'LoginPage.dart';
import 'camera_permission_manager.dart';

// change the main call ***********************
class AuthGate extends StatefulWidget {
  final User? initialUser;
  final DocumentSnapshot? initialUserDoc;

  const AuthGate({super.key, this.initialUser, this.initialUserDoc});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final Map<String, Future<void>> _permissionFutures = {};

  static const double kMobileBreakpoint = 600;

  Future<void> _ensureCameraPermissionOnce(String userId) {
    return _permissionFutures.putIfAbsent(
      userId,
      () => CameraPermissionManager.ensureAskedForUser(userId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      initialData: widget.initialUser ?? FirebaseAuth.instance.currentUser,
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            snapshot.data == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (!snapshot.hasData || snapshot.data == null) {
          return const LoginScreen();
        }

        return FutureBuilder<DocumentSnapshot>(
          initialData: widget.initialUserDoc,
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(snapshot.data!.uid)
              .get(),
          builder: (context, userSnapshot) {
            // Use initialData if provided and connection is still waiting
            final doc = userSnapshot.data;

            if (userSnapshot.connectionState == ConnectionState.waiting &&
                doc == null) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (doc != null && doc.exists) {
              final uid = snapshot.data!.uid;
              return FutureBuilder<void>(
                future: _ensureCameraPermissionOnce(uid),
                builder: (context, permissionSnapshot) {
                  // Permissions are usually fast if already asked
                  if (permissionSnapshot.connectionState ==
                      ConnectionState.waiting) {
                    return const Scaffold(
                      body: Center(child: CircularProgressIndicator()),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= kMobileBreakpoint) {
                        return WebLayout();
                      }
                      return MobileLayout();
                    },
                  );
                },
              );
            }

            // If we're not waiting and doc doesn't exist or isn't there yet
            if (userSnapshot.connectionState == ConnectionState.done &&
                (doc == null || !doc.exists)) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          },
        );
      },
    );
  }
}
