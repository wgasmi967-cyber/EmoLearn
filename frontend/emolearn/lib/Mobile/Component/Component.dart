import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
export 'AppThemeProvider.dart';
export 'AppLanguageProvider.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/course_category.dart';
import '../../providers/gamification_provider.dart';
import '../../services/profile_service.dart';
import '../Course/FirebaseCourseScreen.dart';

class MyText extends StatelessWidget {
  final Color color;
  final double size;
  final String text;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final double? letterSpacing;
  final TextAlign textAlign;

  const MyText({
    super.key,
    required this.text,
    this.color = Colors.black,
    this.size = 16.0,
    this.fontWeight,
    this.fontStyle,
    this.letterSpacing,
    this.textAlign = TextAlign.left,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: size,
        fontWeight: fontWeight ?? FontWeight.w700,
        fontStyle: fontStyle ?? FontStyle.italic,
        color: color,
        letterSpacing: letterSpacing ?? 1.5,
      ),
      /*style: GoogleFonts.orbitron(
        fontSize: size,
        fontWeight: fontWeight ?? FontWeight.w700,
        fontStyle: fontStyle ?? FontStyle.italic,
        color: color,
        letterSpacing: letterSpacing ?? 1.5,
      ),*/
      textAlign: textAlign,
    );
  }
}

// ─────────────────────────────────────────────────────
// Progress indicators
// ─────────────────────────────────────────────────────

class ProgressSection extends StatelessWidget {
  final Color? color;
  final Color? bgColor;
  final bool label;
  final double progress;

  const ProgressSection({
    super.key,
    required this.progress,
    this.color,
    this.label = false,
    this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final resolvedColor = color ?? colorScheme.primary;
    final resolvedBgColor = bgColor ?? colorScheme.primaryContainer;
    final pct = (progress * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Progress',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: resolvedColor,
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: resolvedColor,
                ),
              ),
            ],
          )
        else
          const SizedBox(),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: resolvedBgColor,
            valueColor: AlwaysStoppedAnimation(resolvedColor),
          ),
        ),
      ],
    );
  }
}

class CircularProgressSection extends StatelessWidget {
  final double progress;
  final Color? color;
  final Color? bgColor;
  final double size;
  final bool label;

  const CircularProgressSection({
    super.key,
    required this.progress,
    this.color,
    this.bgColor,
    this.size = 100,
    this.label = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final resolvedColor = color ?? colorScheme.primary;
    final resolvedBgColor = bgColor ?? colorScheme.primaryContainer;
    final pct = (progress * 100).round();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 4,
              backgroundColor: resolvedBgColor,
              valueColor: AlwaysStoppedAnimation(resolvedColor),
              strokeCap: StrokeCap.round,
            ),
          ),
          if (label)
            Text(
              '$pct%',
              style: TextStyle(
                fontSize: size * 0.20,
                fontWeight: FontWeight.w800,
                color: resolvedColor,
              ),
            ),
        ],
      ),
    );
  }
}

class Progressor extends StatelessWidget {
  final String label;
  final double value;
  final String description;

  const Progressor({
    super.key,
    required this.label,
    required this.value,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = theme.colorScheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 8),
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 60,
              height: 60,
              child: CircularProgressIndicator(
                value: value,
                strokeWidth: 4,
                backgroundColor: primaryColor.withOpacity(0.1),
                valueColor: AlwaysStoppedAnimation(primaryColor),
                strokeCap: StrokeCap.round,
              ),
            ),
            Text(
              '${(value * 100).toInt()}%',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: primaryColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────
// Standard course list card used across Home/Courses/Favorites
// ─────────────────────────────────────────────────────
class StandardCourseCard extends StatelessWidget {
  final String title;
  final String instructor;
  final String description;
  final int topicsCount;
  final int? starterQuestionsCount;
  final CourseCategory? category;
  final bool isFavorite;
  final bool showFavorite;
  final VoidCallback? onTap;
  final VoidCallback? onFavoriteTap;
  final List<Widget> extraChips;

  const StandardCourseCard({
    super.key,
    required this.title,
    required this.instructor,
    required this.description,
    required this.topicsCount,
    this.starterQuestionsCount,
    this.category,
    this.isFavorite = false,
    this.showFavorite = true,
    this.onTap,
    this.onFavoriteTap,
    this.extraChips = const [],
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.withValues(alpha: 0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (showFavorite) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onFavoriteTap,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        isFavorite ? Icons.favorite : Icons.favorite_border,
                        size: 18,
                        color: isFavorite ? Colors.redAccent : Colors.grey,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              instructor,
              style: TextStyle(
                fontSize: 12,
                color: primaryColor,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (category != null) ...[
              const SizedBox(height: 8),
              CourseCategoryBadge(category: category!),
            ],
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                description,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                CourseStatChip(
                  icon: Icons.menu_book_outlined,
                  label: '$topicsCount topics',
                ),
                for (final chip in extraChips) ...[
                  const SizedBox(width: 8),
                  chip,
                ],
                const Spacer(),
                Icon(
                  Icons.chevron_right,
                  color: Colors.grey.shade400,
                  size: 20,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class CourseCategoryBadge extends StatelessWidget {
  final CourseCategory category;

  const CourseCategoryBadge({super.key, required this.category});

  (Color, Color, IconData) _visuals() {
    switch (category) {
      case CourseCategory.language:
        return (
          const Color(0xFFE0E7FF),
          const Color(0xFF4338CA),
          Icons.translate_rounded,
        );
      case CourseCategory.science:
        return (
          const Color(0xFFE0F2FE),
          const Color(0xFF0369A1),
          Icons.science_rounded,
        );
      case CourseCategory.art:
        return (
          const Color(0xFFFCE7F3),
          const Color(0xFFBE185D),
          Icons.palette_rounded,
        );
      case CourseCategory.technology:
        return (
          const Color(0xFFDCFCE7),
          const Color(0xFF15803D),
          Icons.memory_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final (background, foreground, icon) = _visuals();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 6),
          Text(
            category.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// Firebase-integrated Course Card
// ─────────────────────────────────────────────────────
class FirebaseCourseCard extends StatelessWidget {
  final Map<String, dynamic> courseData;
  final String docId;
  final bool isFavorite;
  final bool showFavorite;
  final VoidCallback? onFavoriteTap;
  final VoidCallback? onTap;

  const FirebaseCourseCard({
    super.key,
    required this.courseData,
    required this.docId,
    this.isFavorite = false,
    this.showFavorite = true,
    this.onFavoriteTap,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title =
        (courseData['course_title'] ?? courseData['title'] ?? 'Untitled course')
            .toString();
    final instructor = (courseData['course_instructor'] ?? 'Unknown instructor')
        .toString();
    final description = (courseData['course_description'] ?? '').toString();
    final details = courseData['course_details'];
    final starterQuestions = courseData['starter_questions'];

    final detailsCount = details is List ? details.length : 0;
    final questionsCount = starterQuestions is List
        ? starterQuestions.length
        : 0;
    final showPopularStats = courseData['show_popular_stats'] == true;
    final visitorsCount = (courseData['visitors_count'] as num?)?.toInt() ?? 0;
    final learnersCount = (courseData['learners_count'] as num?)?.toInt() ?? 0;

    return StandardCourseCard(
      title: title,
      instructor: instructor,
      description: description,
      topicsCount: detailsCount,
      starterQuestionsCount: questionsCount,
      category: resolveCourseCategory(courseData),
      extraChips: showPopularStats
          ? [
              CourseStatChip(
                icon: Icons.visibility_outlined,
                label: '$visitorsCount views',
              ),
              CourseStatChip(
                icon: Icons.people_alt_outlined,
                label: '$learnersCount learners',
              ),
            ]
          : const [],
      isFavorite: isFavorite,
      showFavorite: showFavorite,
      onFavoriteTap: onFavoriteTap,
      onTap:
          onTap ??
          () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => FirebaseCourseDetailScreen(
                  docId: docId,
                  courseData: courseData,
                ),
              ),
            );
          },
    );
  }
}

class CourseStatChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const CourseStatChip({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F4F8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.black54),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.black87,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class AvatarPicker extends StatefulWidget {
  const AvatarPicker({super.key});

  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  String? selectedAvatarId; // for preset
  File? localSelectedFile; // for camera/gallery preview
  String? currentAvatarUrl; // for existing profile pic
  bool _isSaving = false;

  final List<String> avatarIds = [
    'boy1',
    'boy2',
    'boy3',
    'boy4',
    'boy5',
    'girl1',
    'girl2',
    'girl3',
    'girl4',
    'girl5',
  ];

  final Map<String, String> avatarAssets = {
    'boy1': 'assets/images/boy1.avif',
    'boy2': 'assets/images/boy2.avif',
    'boy3': 'assets/images/boy3.avif',
    'boy4': 'assets/images/boy4.jpg',
    'boy5': 'assets/images/boy5.avif',
    'girl1': 'assets/images/girl1.avif',
    'girl2': 'assets/images/girl2.avif',
    'girl3': 'assets/images/girl3.avif',
    'girl4': 'assets/images/girl4.avif',
    'girl5': 'assets/images/girl5.avif',
  };

  @override
  void initState() {
    super.initState();
    _loadCurrentAvatar();
  }

  Future<void> _loadCurrentAvatar() async {
    try {
      final profile = await ProfileService.instance.fetchProfile();
      if (!mounted) return;
      setState(() {
        if (profile.avatarType == 'preset') {
          selectedAvatarId = profile.avatarValue;
        } else if (profile.avatarType == 'custom') {
          currentAvatarUrl = profile.avatarValue;
        }
      });
    } catch (e) {
      debugPrint('AvatarPicker: failed to load current avatar: $e');
    }
  }

  // 📸 Pick from camera or gallery (LOCAL ONLY)
  Future<void> pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 512,
    );

    if (image == null) return;

    setState(() {
      localSelectedFile = File(image.path);
      selectedAvatarId = null; // clear preset
      currentAvatarUrl = null; // clear existing
    });
  }

  // Save to the backend only on confirm.
  Future<void> _handleConfirm() async {
    debugPrint('AvatarPicker: _handleConfirm started');
    if (localSelectedFile == null && selectedAvatarId == null) {
      debugPrint('AvatarPicker: Nothing selected, popping');
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (localSelectedFile != null) {
        debugPrint('AvatarPicker: Uploading custom image...');
        final url = await encodeAvatarImage(localSelectedFile!).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw Exception('Upload timed out'),
        );
        debugPrint('AvatarPicker: Image encoded, saving through backend');
        await ProfileService.instance
            .updateAvatar(avatarType: 'custom', avatarValue: url)
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => throw Exception('Avatar save timed out'),
            );
      } else if (selectedAvatarId != null) {
        debugPrint('AvatarPicker: Saving preset: $selectedAvatarId');
        await ProfileService.instance
            .updateAvatar(avatarType: 'preset', avatarValue: selectedAvatarId!)
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => throw Exception('Avatar save timed out'),
            );
      }

      debugPrint('AvatarPicker: All saved successfully, popping modal');
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e, stackTrace) {
      debugPrint('CRITICAL ERROR in _handleConfirm: $e');
      debugPrint('Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // Encode local image for the backend-backed avatar field.
  Future<String> encodeAvatarImage(File file) async {
    final bytes = await file.readAsBytes();
    final base64Str = base64Encode(bytes);
    return 'data:image/jpeg;base64,$base64Str';
  }

  // 🖼️ Display the currently selected avatar
  Widget buildSelectedPreview() {
    if (localSelectedFile != null) {
      return CircleAvatar(
        radius: 45,
        backgroundColor: Colors.grey[200],
        backgroundImage: FileImage(localSelectedFile!),
      );
    }
    if (currentAvatarUrl != null) {
      if (currentAvatarUrl!.startsWith('data:image')) {
        final base64Data = currentAvatarUrl!.split(',')[1];
        return CircleAvatar(
          radius: 45,
          backgroundColor: Colors.grey[200],
          backgroundImage: MemoryImage(base64Decode(base64Data)),
        );
      }
      return CircleAvatar(
        radius: 45,
        backgroundColor: Colors.grey[200],
        backgroundImage: NetworkImage(currentAvatarUrl!),
        onBackgroundImageError: (_, _) {},
      );
    }
    if (selectedAvatarId != null) {
      return CircleAvatar(
        radius: 45,
        backgroundColor: Colors.grey[200],
        backgroundImage: AssetImage(avatarAssets[selectedAvatarId]!),
      );
    }
    return CircleAvatar(
      radius: 45,
      backgroundColor: Colors.grey[200],
      child: const Icon(Icons.person, size: 40, color: Colors.grey),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final ownedAvatarIds =
        context.watch<GamificationProvider>().state?.ownedAvatarPresetIds ??
        const ['boy1', 'boy2', 'girl1', 'girl2'];
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                buildSelectedPreview(),
                const SizedBox(height: 16),
                const MyText(
                  text: 'Choose your avatar',
                  size: 18,
                  fontWeight: FontWeight.bold,
                ),
                const SizedBox(height: 4),
                const MyText(
                  text: 'Select a preset or upload your own',
                  size: 12,
                  color: Colors.grey,
                ),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),

                // 🎭 Grid with Camera, Gallery, and Presets
                _isSaving
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: CircularProgressIndicator(),
                      )
                    : GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 4,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 16,
                            ),
                        itemCount: avatarIds.length + 2,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return _buildCircularAction(
                              icon: Icons.camera_alt,
                              onTap: () => pickImage(ImageSource.camera),
                              color: Colors.blue,
                              label: 'Camera',
                            );
                          }
                          if (index == 1) {
                            return _buildCircularAction(
                              icon: Icons.photo_library,
                              onTap: () => pickImage(ImageSource.gallery),
                              color: Colors.green,
                              label: 'Gallery',
                            );
                          }

                          final id = avatarIds[index - 2];
                          final isSelected = selectedAvatarId == id;
                          final isLocked = !ownedAvatarIds.contains(id);

                          return GestureDetector(
                            onTap: () {
                              if (isLocked) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Purchase in store'),
                                  ),
                                );
                                return;
                              }
                              setState(() {
                                selectedAvatarId = id;
                                localSelectedFile = null;
                                currentAvatarUrl = null;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? primaryColor
                                      : Colors.transparent,
                                  width: 3,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: primaryColor.withOpacity(0.3),
                                          blurRadius: 8,
                                          spreadRadius: 2,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  ClipOval(
                                    child: Image.asset(
                                      avatarAssets[id]!,
                                      fit: BoxFit.cover,
                                      color: isLocked ? Colors.black.withOpacity(0.28) : null,
                                      colorBlendMode: isLocked ? BlendMode.darken : null,
                                    ),
                                  ),
                                  if (isLocked)
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black.withOpacity(0.35),
                                      ),
                                      child: const Icon(
                                        Icons.lock_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _handleConfirm,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const MyText(
                            text: 'Confirm Changes',
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // Close button
          Positioned(
            top: 10,
            right: 10,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCircularAction({
    required IconData icon,
    required VoidCallback onTap,
    required Color color,
    required String label,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withOpacity(0.1),
                border: Border.all(color: color.withOpacity(0.2), width: 1),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
          ),
          const SizedBox(height: 4),
          MyText(text: label, size: 10, color: Colors.grey[600]!),
        ],
      ),
    );
  }
}
