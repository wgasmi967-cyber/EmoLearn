import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/onboarding_provider.dart';
import '../Component/AppThemeProvider.dart';
// Removed confetti; no extra imports needed

class OnboardingStep8Summary extends StatefulWidget {
  final Future<void> Function() onComplete;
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
  late AnimationController _cardController;
  late AnimationController _buttonController;
  bool _isCompleting = false;

  @override
  void initState() {
    super.initState();
    _cardController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _buttonController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    // Start animations
    _cardController.forward();
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _buttonController.forward();
    });
  }

  @override
  void dispose() {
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
        return SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.06),
            child: Column(
              children: [
                SizedBox(height: screenHeight * 0.06),

                // Title
                Text(
                  "Here's your\nEmoLearn Profile",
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
                          Colors.white.withValues(alpha: 0.12),
                          Colors.white.withValues(alpha: 0.06),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF6C63FF).withValues(alpha: 0.2),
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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FutureBuilder<
                                    DocumentSnapshot<Map<String, dynamic>>
                                  >(
                                    future: FirebaseFirestore.instance
                                        .collection('users')
                                        .doc(
                                          FirebaseAuth
                                              .instance
                                              .currentUser
                                              ?.uid,
                                        )
                                        .get(),
                                    builder: (context, snapshot) {
                                      String name =
                                          provider.data.name ?? 'Learner';
                                      if (snapshot.connectionState ==
                                              ConnectionState.done &&
                                          snapshot.hasData) {
                                        final data = snapshot.data!.data();
                                        if (data != null) {
                                          name =
                                              data['fullName'] ??
                                              data['name'] ??
                                              FirebaseAuth
                                                  .instance
                                                  .currentUser
                                                  ?.displayName ??
                                              name;
                                        }
                                      } else if (FirebaseAuth
                                              .instance
                                              .currentUser
                                              ?.displayName !=
                                          null) {
                                        name = FirebaseAuth
                                            .instance
                                            .currentUser!
                                            .displayName!;
                                      }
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

                        // Profile details (icons removed)
                        _buildDetailRow(
                          icon: null,
                          label: 'Learning Style',
                          value: _getStyleLabel(provider.data.learningStyle),
                          isDark: themeProvider.isDarkMode,
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: null,
                          label: 'Learning Vibe',
                          value: provider.data.learningEmotion ?? 'Neutral',
                          isDark: themeProvider.isDarkMode,
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: null,
                          label: 'Daily Goal',
                          value: '${provider.data.dailyGoalMinutes} minutes',
                          isDark: themeProvider.isDarkMode,
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: null,
                          label: 'Topics',
                          value: provider.data.preferredCategories.join(', '),
                          isDark: themeProvider.isDarkMode,
                        ),
                        const SizedBox(height: 16),
                        _buildDetailRow(
                          icon: null,
                          label: 'Focus',
                          value: provider.data.focusKeywords.take(3).join(', '),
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
                          color: const Color(0xFF6C63FF).withValues(alpha: 0.4),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () async {
                          if (_isCompleting) return;
                          setState(() => _isCompleting = true);
                          try {
                            await widget.onComplete();
                          } finally {
                            if (mounted) {
                              setState(() => _isCompleting = false);
                            }
                          }
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Center(
                          child: _isCompleting
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text(
                                  'Start Learning!',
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

                SizedBox(height: screenHeight * 0.04),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow({
    String? icon,
    required String label,
    required String value,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null && icon.isNotEmpty) ...[
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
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
