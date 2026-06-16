import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/onboarding_provider.dart';
import 'OnboardingScreen.dart';
import '../auth/LoginPage.dart';
import '../responsive_entry.dart';

/// Gate that checks if onboarding is completed
/// Logic:
/// 1. Check if User is Logged In (Auth State)
/// 2. If Logged In, check if Onboarding is Completed
/// 3. If Not Logged In, show LoginScreen
class OnboardingGate extends StatefulWidget {
  final Widget? completedScreen;

  const OnboardingGate({super.key, this.completedScreen});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  String? _initializingUserId;

  void _ensureInitializedFor(User user, OnboardingProvider provider) {
    if (provider.isInitializedFor(user.uid) ||
        _initializingUserId == user.uid) {
      return;
    }

    _initializingUserId = user.uid;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initializingUserId != user.uid) return;
      provider.initialize().whenComplete(() {
        if (!mounted || _initializingUserId != user.uid) return;
        _initializingUserId = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      initialData: FirebaseAuth.instance.currentUser,
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        // 1. Check Auth Connection
        if (authSnapshot.connectionState == ConnectionState.waiting &&
            authSnapshot.data == null) {
          return const LoginScreen();
        }

        // 2. If not logged in -> Show Login
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const LoginScreen();
        }

        // 3. User is logged in -> Check Onboarding Status
        return Consumer<OnboardingProvider>(
          builder: (context, onboardingProvider, _) {
            _ensureInitializedFor(authSnapshot.data!, onboardingProvider);

            // Wait for onboarding data to load
            if (onboardingProvider.isLoading ||
                !onboardingProvider.isInitializedFor(authSnapshot.data!.uid)) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (onboardingProvider.isOnboardingCompleted) {
              return widget.completedScreen ?? const ResponsiveEntry();
            }

            return OnboardingScreen(
              onOnboardingComplete: () async {
                final scaffoldMessenger = ScaffoldMessenger.of(context);
                try {
                  await onboardingProvider.completeLocally();
                  if (!mounted) return;
                  setState(() {});
                  unawaited(
                    onboardingProvider.saveToFirebase().catchError((_) {
                      scaffoldMessenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Onboarding was completed locally. Cloud sync will retry when your connection is available.',
                          ),
                        ),
                      );
                    }),
                  );
                } catch (_) {
                  if (!mounted) return;
                  scaffoldMessenger.showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not finish onboarding. Please check your connection and try again.',
                      ),
                    ),
                  );
                }
              },
            );
          },
        );
      },
    );
  }
}
