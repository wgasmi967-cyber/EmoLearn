import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/onboarding_provider.dart';
import '../../models/onboarding_model.dart';
import '../Component/AppThemeProvider.dart';
import 'dart:math' as math;

class OnboardingStep8Summary extends StatefulWidget {
  final VoidCallback onComplete;
  final VoidCallback onBack;

  const OnboardingStep8Summary({
    super.key,
    required this.onComplete,
    required this.onBack,
  });

  @override
  State<OnboardingStep8Summary> createState() => _OnboardingStep8SummaryState();
}

class _OnboardingStep8SummaryState extends State<OnboardingStep8Summary>
    with TickerProviderStateMixin {
  late AnimationController _confettiController;
  late AnimationController _cardController;
  late AnimationController _buttonController;
  late List<_ConfettiPiece> _confettiPieces;

  @override
  void initState() {
    super.initState();
    _confettiController = AnimationController(
      duration: const Duration(milliseconds: 2500),
      vsync: this,
    );
    _cardController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _buttonController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    // Generate confetti pieces
    final random = math.Random();
    _confettiPieces = List.generate(
      30,
      (index) => _ConfettiPiece(
        delay: Duration(milliseconds: random.nextInt(300)),
        duration: Duration(milliseconds: 1500 + random.nextInt(1000)),
        angle: random.nextDouble() * 360,
        distance: 100 + random.nextDouble() * 200,
        emoji: ['🎉', '✨', '🌟', '💫', '🚀'][random.nextInt(5)],
      ),
    );

    // Start animations
    _confettiController.forward();
    _cardController.forward();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _buttonController.forward();
    });
  }

  @override
  void dispose() {
    _confettiController.dispose();
    _cardController.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<AppThemeProvider>(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return Consumer<OnboardingProvider>(
      builder: (context, provider, _) {
        return Stack(
          children: [
            // Confetti animation
            ..._confettiPieces.map(
              (piece) => _ConfettiWidget(
                piece: piece,
                controller: _confettiController,
              ),
            ),

            // Main content
            SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.06),
                child: Column(
                  children: [
                    SizedBox(height: screenHeight * 0.06),

                    // Title
                    Text(
                      "Here's your\nEmoLearn Profile 🧬",
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: themeProvider.isDarkMode
                            ? Colors.white
                            : Colors.black,
                        height: 1.3,
                      ),
                    ),

                    SizedBox(height: screenHeight * 0.06),

                    // Summary card with animation
                    ScaleTransition(
                      scale: Tween<double>(begin: 0.5, end: 1.0).animate(
                        CurvedAnimation(
                          parent: _cardController,
                          curve: Curves.elasticOut,
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withOpacity(0.12),
                              Colors.white.withOpacity(0.06),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.2),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6C63FF).withOpacity(0.2),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Name and emoji
                            Row(
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        const Color(0xFF6C63FF),
                                        const Color(0xFF43E6C5),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      '👤',
                                      style: TextStyle(fontSize: 36),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      StreamBuilder<DocumentSnapshot>(
                                        stream: FirebaseFirestore.instance
                                            .collection('users')
                                            .doc(
                                              FirebaseAuth
                                                  .instance
                                                  .currentUser
                                                  ?.uid,
                                            )
                                            .snapshots(),
                                        builder: (context, snapshot) {
                                          final data =
                                              snapshot.data?.data()
                                                  as Map<String, dynamic>?;
                                          final name =
                                              data?['fullName'] ??
                                              data?['name'] ??
                                              provider.data.name ??
                                              'Learner';
                                          return Text(
                                            name,
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w900,
                                              color: themeProvider.isDarkMode
                                                  ? Colors.white
                                                  : Colors.black,
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Ready to learn!',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 24),

                            // Profile details
                            _buildDetailRow(
                              icon: '🎓',
                              label: 'Learning Style',
                              value: _getStyleLabel(
                                provider.data.learningStyle,
                              ),
                              isDark: themeProvider.isDarkMode,
                            ),
                            const SizedBox(height: 16),
                            _buildDetailRow(
                              icon: '😊',
                              label: 'Learning Vibe',
                              value: provider.data.learningEmotion ?? 'Neutral',
                              isDark: themeProvider.isDarkMode,
                            ),
                            const SizedBox(height: 16),
                            _buildDetailRow(
                              icon: '⏱',
                              label: 'Daily Goal',
                              value:
                                  '${provider.data.dailyGoalMinutes} minutes',
                              isDark: themeProvider.isDarkMode,
                            ),
                            const SizedBox(height: 16),
                            _buildDetailRow(
                              icon: '📚',
                              label: 'Topics',
                              value: provider.data.preferredCategories.join(
                                ', ',
                              ),
                              isDark: themeProvider.isDarkMode,
                            ),
                            const SizedBox(height: 16),
                            _buildDetailRow(
                              icon: '⭐',
                              label: 'Focus',
                              value: provider.data.focusKeywords
                                  .take(3)
                                  .join(', '),
                              isDark: themeProvider.isDarkMode,
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: screenHeight * 0.08),

                    // Start learning button
                    ScaleTransition(
                      scale: _buttonController,
                      child: GestureDetector(
                        onTap: () async {
                          // Save to Firebase
                          await provider.saveToFirebase();
                          provider.setStep(1); // Reset for any future use
                          widget.onComplete();
                        },
                        child: Container(
                          height: 56,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF6C63FF),
                                const Color(0xFF43E6C5),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF6C63FF).withOpacity(0.4),
                                blurRadius: 15,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () async {
                                await provider.saveToFirebase();
                                provider.setStep(1);
                                widget.onComplete();
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: const Center(
                                child: Text(
                                  'Start Learning! 🚀',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    SizedBox(height: screenHeight * 0.04),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailRow({
    required String icon,
    required String label,
    required String value,
    required bool isDark,
  }) {
    return Row(
      children: [
        Text(icon, style: const TextStyle(fontSize: 20)),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ],
    );
  }

  String _getStyleLabel(String? style) {
    switch (style) {
      case 'quick_bites':
        return 'Quick Bites';
      case 'deep_dives':
        return 'Deep Dives';
      case 'challenges':
        return 'Challenges';
      case 'mixed':
        return 'Mixed';
      default:
        return 'Not selected';
    }
  }
}

// Confetti piece model
class _ConfettiPiece {
  final Duration delay;
  final Duration duration;
  final double angle;
  final double distance;
  final String emoji;

  _ConfettiPiece({
    required this.delay,
    required this.duration,
    required this.angle,
    required this.distance,
    required this.emoji,
  });
}

// Confetti animation widget
class _ConfettiWidget extends StatelessWidget {
  final _ConfettiPiece piece;
  final AnimationController controller;

  const _ConfettiWidget({required this.piece, required this.controller});

  @override
  Widget build(BuildContext context) {
    final Animation<double> delayedAnimation = Tween<double>(begin: 0, end: 1)
        .animate(
          CurvedAnimation(
            parent: controller,
            curve: Interval(
              piece.delay.inMilliseconds / 2500,
              (piece.delay.inMilliseconds + piece.duration.inMilliseconds) /
                  2500,
              curve: Curves.easeInOut,
            ),
          ),
        );

    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return AnimatedBuilder(
      animation: delayedAnimation,
      builder: (context, child) {
        final angle = piece.angle * math.pi / 180;
        final dx = math.cos(angle) * piece.distance * delayedAnimation.value;
        final dy = piece.distance * delayedAnimation.value + 50;
        final opacity = (1 - delayedAnimation.value) * 0.8;

        return Positioned(
          left: screenWidth / 2 - 12 + dx,
          top: screenHeight / 3 - dy,
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: delayedAnimation.value * 4 * math.pi,
              child: Text(piece.emoji, style: const TextStyle(fontSize: 24)),
            ),
          ),
        );
      },
    );
  }
}
