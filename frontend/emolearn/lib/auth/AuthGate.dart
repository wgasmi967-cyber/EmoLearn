import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../Mobile/MobileLayout.dart';
import '../Web/WebLayout.dart';
import 'LoginPage.dart';
import 'camera_permission_manager.dart';

// change the main call ***********************
class AuthGate1 extends StatefulWidget {
  final User? initialUser;
  final DocumentSnapshot? initialUserDoc;

  const AuthGate1({super.key, this.initialUser, this.initialUserDoc});

  @override
  State<AuthGate1> createState() => _AuthGate1State();
}

class _AuthGate1State extends State<AuthGate1> {
  final Map<String, Future<void>> _permissionFutures = {};
  final Map<String, Future<DocumentSnapshot>> _userDocFutures = {};
  static const Duration _userDocTimeout = Duration(seconds: 12);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);
  static const Duration _permissionTimeout = Duration(seconds: 3);

  static const double kMobileBreakpoint = 600;

  Future<void> _ensureCameraPermissionOnce(String userId) {
    return _permissionFutures.putIfAbsent(
      userId,
      () => CameraPermissionManager.ensureAskedForUser(userId)
          .timeout(_permissionTimeout)
          .catchError((e) {
            debugPrint('AUTHGATE: camera permission check skipped: $e');
          }),
    );
  }

  Future<DocumentSnapshot> _loadUserDoc(String uid) async {
    debugPrint('AUTHGATE: loading user doc for $uid');
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get()
          .timeout(_userDocTimeout);
      debugPrint('AUTHGATE: user doc loaded. exists=${doc.exists}');
      return doc;
    } on TimeoutException catch (e) {
      debugPrint('AUTHGATE: user doc timeout: $e');
      try {
        final cached = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        debugPrint(
          'AUTHGATE: user doc cache fallback. exists=${cached.exists}',
        );
        return cached;
      } catch (cacheError) {
        debugPrint('AUTHGATE: user doc cache error: $cacheError');
      }
      rethrow;
    } catch (e) {
      debugPrint('AUTHGATE: user doc error: $e');
      try {
        final cached = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
        debugPrint(
          'AUTHGATE: user doc cache fallback. exists=${cached.exists}',
        );
        return cached;
      } catch (cacheError) {
        debugPrint('AUTHGATE: user doc cache error: $cacheError');
      }
      rethrow;
    }
  }

  Future<DocumentSnapshot> _getUserDocFuture(String uid) {
    return _userDocFutures.putIfAbsent(uid, () => _loadUserDoc(uid));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      initialData: widget.initialUser ?? FirebaseAuth.instance.currentUser,
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            snapshot.data == null) {
          return const LoginScreen();
        }

        if (!snapshot.hasData || snapshot.data == null) {
          return const LoginScreen();
        }

        final uid = snapshot.data!.uid;
        return FutureBuilder<DocumentSnapshot>(
          initialData: widget.initialUserDoc,
          future: _getUserDocFuture(uid),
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

            if (userSnapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.redAccent,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Failed to load your profile. Please try again.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black87),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () {
                            _userDocFutures.remove(uid);
                            setState(() {});
                          },
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            // If we're not waiting and doc doesn't exist or isn't there yet
            if (userSnapshot.connectionState == ConnectionState.done &&
                (doc == null || !doc.exists)) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= kMobileBreakpoint) {
                    return WebLayout();
                  }
                  return MobileLayout();
                },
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
