import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/dashboard_provider.dart';
import '../../services/dashboard_api_service.dart';
import 'Screens/home_screen.dart';
import 'Screens/stats_screen.dart';
import 'Screens/badges_screen.dart';
import 'Screens/leaderboard_screen.dart';

class Dashboard extends StatefulWidget {
  final String initialScreen;

  const Dashboard({super.key, this.initialScreen = 'home'});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  late String _currentScreen;

  @override
  void initState() {
    super.initState();
    _currentScreen = widget.initialScreen;
  }

  void _navigateTo(String screenName) {
    setState(() => _currentScreen = screenName);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dashboard')),
        body: const Center(
          child: Text('You must be signed in to view dashboard.'),
        ),
      );
    }

    return ChangeNotifierProvider<DashboardProvider>(
      create: (_) =>
          DashboardProvider(userId: user.uid, api: DashboardApiService())
            ..initialize(),
      child: _DashboardNavigator(
        currentScreen: _currentScreen,
        onNavigate: _navigateTo,
      ),
    );
  }
}

class _DashboardNavigator extends StatelessWidget {
  final String currentScreen;
  final Function(String) onNavigate;

  const _DashboardNavigator({
    required this.currentScreen,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    switch (currentScreen) {
      case 'stats':
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            onNavigate('home');
          },
          child: StatsDetailsScreen(onBack: () => onNavigate('home')),
        );
      case 'badges':
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            onNavigate('home');
          },
          child: BadgesScreen(onBack: () => onNavigate('home')),
        );
      case 'leaderboard':
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (didPop) return;
            onNavigate('home');
          },
          child: LeaderboardScreen(onBack: () => onNavigate('home')),
        );
      case 'home':
      default:
        return LearningPulseHomeScreen(
          onViewStats: () => onNavigate('stats'),
          onViewBadges: () => onNavigate('badges'),
          onViewLeaderboard: () => onNavigate('leaderboard'),
        );
    }
  }
}
