import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

import '../../auth/LoginPage.dart';
import '../../Mobile/Settings/Dashboard.dart';
import '../../providers/home_bootstrap_provider.dart';
import '../../responsive_entry.dart';
import '../Component/AppThemeProvider.dart';
import '../OnboardingScreen.dart';
import '../../services/inapp_notification_handler.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _floatController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _floatAnimation;

  void _logTiming(String label, Stopwatch watch) {
    if (kDebugMode) {
      debugPrint('SPLASH_TIMING: $label took ${watch.elapsedMilliseconds}ms');
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeIn),
      ),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
      ),
    );

    _floatAnimation = Tween<double>(begin: -10.0, end: 10.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );

    _controller.forward();

    // Defer initialization so provider notifications happen after the first build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeAndNavigate();
      }
    });
  }

  Future<void> _initializeAndNavigate() async {
    final totalWatch = Stopwatch()..start();
    final initialUser = FirebaseAuth.instance.currentUser;

    if (kDebugMode) {
      debugPrint(
        'SPLASH_TIMING: init start user=${initialUser?.uid ?? 'none'}',
      );
    }

    final prefsWatch = Stopwatch()..start();
    final prefsFuture = SharedPreferences.getInstance();
    final bootstrapProvider = context.read<HomeBootstrapProvider>();
    final tasks = <Future<void>>[];

    if (initialUser != null) {
      tasks.add(bootstrapProvider.preloadForUser(initialUser.uid));
    }

    final prefs = await prefsFuture;
    prefsWatch.stop();
    _logTiming('SharedPreferences.getInstance', prefsWatch);

    final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;

    if (kDebugMode) {
      debugPrint(
        'SPLASH_TIMING: onboarding_complete=$onboardingComplete, preloads=${tasks.length}',
      );
    }

    if (tasks.isNotEmpty) {
      final preloadWatch = Stopwatch()..start();
      await Future.wait(tasks);
      preloadWatch.stop();
      _logTiming('HomeBootstrapProvider.preloadForUser', preloadWatch);
    }

    if (!mounted) return;

    final hasPendingBadgeNavigation =
        initialUser != null &&
        InAppNotificationHandler.instance.consumePendingBadgeNavigation();

    final Widget nextScreen = initialUser != null
        ? (hasPendingBadgeNavigation
              ? const Dashboard(initialScreen: 'badges')
              : const ResponsiveEntry())
        : onboardingComplete
        ? const LoginScreen()
        : const OnboardingScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => nextScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 500),
      ),
    );

    totalWatch.stop();
    _logTiming('Splash total decision', totalWatch);
  }

  @override
  void dispose() {
    _controller.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<AppThemeProvider>(context);
    final isDark = themeProvider.themeData.brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF0F172A), const Color(0xFF1E293B)]
                : [const Color(0xFFFFFFFF), const Color(0xFFF1F5F9)],
          ),
        ),
        child: Stack(
          children: [
            // Decorative background blobs
            Positioned(
              top: -50,
              right: -50,
              child: _AnimatedBlob(
                color: Colors.blue.withOpacity(0.05),
                size: 300,
                duration: const Duration(seconds: 10),
              ),
            ),
            Positioned(
              bottom: 100,
              left: -100,
              child: _AnimatedBlob(
                color: Colors.green.withOpacity(0.05),
                size: 400,
                duration: const Duration(seconds: 15),
              ),
            ),

            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Animated Logo
                  AnimatedBuilder(
                    animation: Listenable.merge([
                      _controller,
                      _floatController,
                    ]),
                    builder: (context, child) {
                      return Opacity(
                        opacity: _fadeAnimation.value,
                        child: Transform.scale(
                          scale: _scaleAnimation.value,
                          child: Transform.translate(
                            offset: Offset(0, _floatAnimation.value),
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: Hero(
                      tag: 'app_logo',
                      child: SvgPicture.asset(
                        'assets/emolearn.svg',
                        width: 160,
                        height: 160,
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),

                  // Animated Text with Shimmer
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _fadeAnimation.value,
                        child: child,
                      );
                    },
                    child: Column(
                      children: [
                        Shimmer.fromColors(
                          baseColor: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                          highlightColor: Colors.blue.withOpacity(0.5),
                          period: const Duration(seconds: 3),
                          child: Text(
                            'EmoLearn',
                            style: GoogleFonts.poppins(
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Emotionally Intelligent Learning',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w300,
                            letterSpacing: 1.0,
                            color: isDark ? Colors.white60 : Colors.blueGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Progress bar at the bottom
            Positioned(
              bottom: 60,
              left: 50,
              right: 50,
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: isDark ? Colors.white10 : Colors.black12,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Colors.blue.withOpacity(0.6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  //Text('Initializing AI Engine...',style: GoogleFonts.poppins(fontSize: 12,color: isDark ? Colors.white30 : Colors.black26,),),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedBlob extends StatefulWidget {
  final Color color;
  final double size;
  final Duration duration;

  const _AnimatedBlob({
    super.key,
    required this.color,
    required this.size,
    required this.duration,
  });

  @override
  State<_AnimatedBlob> createState() => _AnimatedBlobState();
}

class _AnimatedBlobState extends State<_AnimatedBlob>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.rotate(
          angle: _controller.value * 2 * 3.14159,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: widget.color,
              borderRadius: BorderRadius.circular(widget.size / 2.5),
            ),
          ),
        );
      },
    );
  }
}
