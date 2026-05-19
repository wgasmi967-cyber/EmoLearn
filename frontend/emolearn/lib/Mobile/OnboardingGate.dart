import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/onboarding_provider.dart';
import 'Pages/SplashScreen.dart';
import 'OnboardingScreen.dart';
import '../auth/LoginPage.dart';

/// Gate that checks if onboarding is completed
/// Logic:
/// 1. Check if User is Logged In (Auth State)
/// 2. If Logged In, check if Onboarding is Completed
/// 3. If Not Logged In, show LoginScreen
class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  @override
  void initState() {
    super.initState();
    // Initialize onboarding provider on startup if user exists
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (FirebaseAuth.instance.currentUser != null) {
        Provider.of<OnboardingProvider>(context, listen: false).initialize();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        // 1. Check Auth Connection
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        // 2. If not logged in -> Show Login
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const LoginScreen();
        }

        // 3. User is logged in -> Check Onboarding Status
        return Consumer<OnboardingProvider>(
          builder: (context, onboardingProvider, _) {
            // Wait for onboarding data to load
            if (onboardingProvider.isLoading) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            // If onboarding is completed, proceed to normal app (SplashScreen -> AuthGate)
            if (onboardingProvider.isOnboardingCompleted) {
              return const SplashScreen();
            }

            // Otherwise, show the onboarding flow for this specific logged-in user
            return OnboardingScreen(
              onOnboardingComplete: () async {
                // Save and refresh status
                await onboardingProvider.saveToFirebase();
                // Ensure state is updated so we move to SplashScreen
                if (mounted) setState(() {});
              },
            );
          },
        );
      },
    );
  }
}
