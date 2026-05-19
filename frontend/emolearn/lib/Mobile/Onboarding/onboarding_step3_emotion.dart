import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/onboarding_provider.dart';
import '../../models/onboarding_model.dart';
import '../Component/AppThemeProvider.dart';

class OnboardingStep3Emotion extends StatefulWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const OnboardingStep3Emotion({
    super.key,
    required this.onNext,
    required this.onBack,
  });

  @override
  State<OnboardingStep3Emotion> createState() => _OnboardingStep3EmotionState();
}

class _OnboardingStep3EmotionState extends State<OnboardingStep3Emotion>
    with TickerProviderStateMixin {
  late List<AnimationController> _cardControllers;
  int? _selectedIndex;

  @override
  void initState() {
    super.initState();
    _cardControllers = List.generate(
      5,
      (index) => AnimationController(
        duration: const Duration(milliseconds: 400),
        vsync: this,
      ),
    );

    // Staggered animation for cards
    for (int i = 0; i < 5; i++) {
      Future.delayed(Duration(milliseconds: i * 100), () {
        if (mounted) _cardControllers[i].forward();
      });
    }
  }

  @override
  void dispose() {
    for (var controller in _cardControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<AppThemeProvider>(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: screenWidth * 0.06),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(height: screenHeight * 0.06),

            // Title
            Text(
              'Right now, learning feels...',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: themeProvider.isDarkMode ? Colors.white : Colors.black,
              ),
            ),

            SizedBox(height: screenHeight * 0.08),

            // Emotion cards grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, // Changed from 5 to 3 for better spacing
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 0.9, // Adjust ratio for vertical cards
              ),
              itemCount: 5,
              itemBuilder: (context, index) {
                final isSelected = _selectedIndex == index;

                return ScaleTransition(
                  scale: Tween<double>(begin: 0.3, end: 1.0).animate(
                    CurvedAnimation(
                      parent: _cardControllers[index],
                      curve: Curves.elasticOut,
                    ),
                  ),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedIndex = index;
                      });
                      Provider.of<OnboardingProvider>(
                        context,
                        listen: false,
                      ).setLearningEmotion(
                        OnboardingConstants.emotionLabels[index],
                      );

                      // Play scale animation for selection
                      _cardControllers[index].forward(from: 0.8);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      decoration: BoxDecoration(
                        gradient: isSelected
                            ? LinearGradient(
                                colors: [
                                  const Color(0xFF6C63FF),
                                  const Color(0xFF43E6C5),
                                ],
                              )
                            : LinearGradient(
                                colors: [
                                  Colors.white.withOpacity(0.08),
                                  Colors.white.withOpacity(0.05),
                                ],
                              ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? Colors.white.withOpacity(0.5)
                              : Colors.white.withOpacity(0.1),
                          width: isSelected ? 2 : 1,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: const Color(
                                    0xFF6C63FF,
                                  ).withOpacity(0.4),
                                  blurRadius: 15,
                                  offset: const Offset(0, 8),
                                ),
                              ]
                            : [],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            OnboardingConstants.emotions[index],
                            style: const TextStyle(fontSize: 40),
                          ),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              OnboardingConstants.emotionLabels[index],
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: isSelected
                                    ? Colors.white
                                    : Colors.grey[400],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),

            SizedBox(height: screenHeight * 0.10),

            // Navigation buttons
            Row(
              children: [
                // Back button
                GestureDetector(
                  onTap: context.read<OnboardingProvider>().currentStep > 1
                      ? widget.onBack
                      : null,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    child: Icon(
                      Icons.arrow_back,
                      color: themeProvider.isDarkMode
                          ? Colors.white
                          : Colors.black,
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Next button
                Expanded(
                  child: GestureDetector(
                    onTap: _selectedIndex != null ? widget.onNext : null,
                    child: Container(
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: _selectedIndex != null
                            ? LinearGradient(
                                colors: [
                                  const Color(0xFF6C63FF),
                                  const Color(0xFF43E6C5),
                                ],
                              )
                            : LinearGradient(
                                colors: [
                                  Colors.grey.withOpacity(0.3),
                                  Colors.grey.withOpacity(0.2),
                                ],
                              ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _selectedIndex != null ? widget.onNext : null,
                          borderRadius: BorderRadius.circular(12),
                          child: const Center(
                            child: Text(
                              'Continue',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: screenHeight * 0.06),
          ],
        ),
      ),
    );
  }
}
