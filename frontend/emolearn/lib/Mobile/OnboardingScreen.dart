import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/onboarding_provider.dart';
import '../../models/onboarding_model.dart';
import 'Component/AppThemeProvider.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step1_welcome.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step3_emotion.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step4_categories.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step5_learning_style.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step6_keywords.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step7_daily_goal.dart';
import 'package:emolearn/Mobile/Onboarding/onboarding_step8_summary.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback? onOnboardingComplete;

  const OnboardingScreen({super.key, this.onOnboardingComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  late AnimationController _slideController;
  late AnimationController _fadeController;

  @override
  void initState() {
    super.initState();
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    // Start animations
    _fadeController.forward();
    _slideController.forward();
  }

  @override
  void dispose() {
    _slideController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  // Get the appropriate step widget
  Widget _buildStep(int step, OnboardingProvider provider) {
    switch (step) {
      case 1:
        return OnboardingStep1Welcome(onNext: () => provider.nextStep());
      case 2:
        return OnboardingStep3Emotion(
          onNext: () => provider.nextStep(),
          onBack: () => provider.previousStep(),
        );
      case 3:
        return OnboardingStep4Categories(
          onNext: () => provider.nextStep(),
          onBack: () => provider.previousStep(),
        );
      case 4:
        return OnboardingStep5LearningStyle(
          onNext: () => provider.nextStep(),
          onBack: () => provider.previousStep(),
        );
      case 5:
        return OnboardingStep6Keywords(
          onNext: () => provider.nextStep(),
          onBack: () => provider.previousStep(),
        );
      case 6:
        return OnboardingStep7DailyGoal(
          onNext: () => provider.nextStep(),
          onBack: () => provider.previousStep(),
        );
      case 7:
        return OnboardingStep8Summary(
          onComplete: () {
            widget.onOnboardingComplete?.call();
          },
          onBack: () => provider.previousStep(),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<AppThemeProvider>(context);
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    return Theme(
      data: themeProvider.themeData,
      child: Scaffold(
        backgroundColor: themeProvider.isDarkMode
            ? const Color(0xFF0F1419)
            : const Color(0xFFFAFAFA),
        body: Consumer<OnboardingProvider>(
          builder: (context, provider, _) {
            // Trigger animation on step change
            _slideController.forward(from: 0.0);
            _fadeController.forward(from: 0.0);

            return SafeArea(
              child: Column(
                children: [
                  // Progress bar
                  if (provider.currentStep > 1)
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: themeProvider.isDarkMode
                            ? Colors.white.withOpacity(0.1)
                            : Colors.grey.withOpacity(0.2),
                      ),
                      child: FractionallySizedBox(
                        widthFactor: (provider.currentStep == 1)
                            ? 0.1
                            : (provider.currentStep - 1) /
                                  6, // Adjusted for 7 total steps (1 welcome + 6 active)
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                const Color(0xFF6C63FF),
                                const Color(0xFF43E6C5),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Step counter and back button
                  if (provider.currentStep > 1)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: screenWidth * 0.05,
                        vertical: 16,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: () {
                              _slideController.reverse().then((_) {
                                provider.previousStep();
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.arrow_back,
                                size: 20,
                                color: themeProvider.isDarkMode
                                    ? Colors.white
                                    : Colors.black,
                              ),
                            ),
                          ),
                          Text(
                            'Step ${provider.currentStep} of 7',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                          SizedBox(width: 40), // Placeholder for symmetry
                        ],
                      ),
                    ),

                  // Step content with slide animation
                  Expanded(
                    child: FadeTransition(
                      opacity: _fadeController,
                      child: SlideTransition(
                        position:
                            Tween<Offset>(
                              begin: const Offset(1, 0),
                              end: Offset.zero,
                            ).animate(
                              CurvedAnimation(
                                parent: _slideController,
                                curve: Curves.easeOutCubic,
                              ),
                            ),
                        child: _buildStep(provider.currentStep, provider),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
