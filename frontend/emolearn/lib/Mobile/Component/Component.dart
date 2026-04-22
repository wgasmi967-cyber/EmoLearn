import 'dart:ui';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../HomeScreen.dart';

class MyText extends StatelessWidget {
  final Color color;
  final double size;
  final String text;
  final FontWeight? fontWeight;
  final FontStyle? fontStyle;
  final double? letterSpacing;
  final TextAlign textAlign;

  const MyText({
    Key? key,
    required this.text,
    this.color = Colors.black,
    this.size = 16.0,
    this.fontWeight,
    this.fontStyle,
    this.letterSpacing,
    this.textAlign = TextAlign.left,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.orbitron(
        fontSize: size,
        fontWeight: fontWeight ?? FontWeight.w700,
        fontStyle: fontStyle ?? FontStyle.italic,
        color: color,
        letterSpacing: letterSpacing ?? 1.5,
      ),
      textAlign: textAlign,
    );
  }
}

// ─────────────────────────────────────────────────────
// Progress indicators
// ─────────────────────────────────────────────────────

class ProgressSection extends StatelessWidget {
  final Color color;
  final Color bgColor;
  final bool label;
  final double progress;

  const ProgressSection({
    required this.progress,
    this.color = Colors.purple,
    this.label = false,
    this.bgColor = Colors.pinkAccent,
  });

  @override
  Widget build(BuildContext context) {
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
                  color: color,
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: color,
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
            backgroundColor: bgColor,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class CircularProgressSection extends StatelessWidget {
  final double progress;
  final Color color;
  final Color bgColor;
  final double size;
  final bool label;

  const CircularProgressSection({
    super.key,
    required this.progress,
    this.color = Colors.purple,
    this.bgColor = Colors.pinkAccent,
    this.size = 100,
    this.label = false,
  });

  @override
  Widget build(BuildContext context) {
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
              backgroundColor: bgColor,
              valueColor: AlwaysStoppedAnimation(color),
              strokeCap: StrokeCap.round,
            ),
          ),
          if (label)
            Text(
              '$pct%',
              style: TextStyle(
                fontSize: size * 0.20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// Course model
// ─────────────────────────────────────────────────────

enum CardAction { progress, button }

class Course {
  final String id;
  final String title;
  final String instructor;
  final String imageUrl;
  final CardAction action;
  final double? progress; // 0–1
  final String? badge;
  final Color? badgeColor;
  final String? buttonLabel;
  final bool buttonFilled;
  final bool isFavorite;

  const Course({
    required this.id,
    required this.title,
    required this.instructor,
    required this.imageUrl,
    required this.action,
    required this.isFavorite,
    this.progress,
    this.badge,
    this.badgeColor,
    this.buttonLabel,
    this.buttonFilled = true,
  });

  // ✅ copyWith is INSIDE the class — it can access all fields
  Course copyWith({bool? isFavorite}) {
    return Course(
      id: id,
      title: title,
      instructor: instructor,
      imageUrl: imageUrl,
      action: action,
      isFavorite: isFavorite ?? this.isFavorite,
      progress: progress,
      badge: badge,
      badgeColor: badgeColor,
      buttonLabel: buttonLabel,
      buttonFilled: buttonFilled,
    );
  }
}

// ─────────────────────────────────────────────────────
// CourseCard widget
// ─────────────────────────────────────────────────────

class CourseCard extends StatefulWidget {
  const CourseCard({required this.course, required this.onFavoriteToggle});

  final Course course;
  final Function(String courseId, bool isFavorite) onFavoriteToggle;

  @override
  State<CourseCard> createState() => CourseCardState();
}

class CourseCardState extends State<CourseCard> {
  bool _hovered = false;
  late bool _isFavorite;

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.course.isFavorite;
  }

  // Sync if parent rebuilds with updated course data
  @override
  void didUpdateWidget(covariant CourseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course.isFavorite != widget.course.isFavorite) {
      _isFavorite = widget.course.isFavorite;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.course;
    const onSurface = Colors.deepPurple;
    const surfaceContainerHigh = Color(0xFFEFDBFF);
    const primary = Colors.purple;

    return SizedBox(
      width: 300,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: onSurface.withOpacity(0.06),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: _hovered ? 1.08 : 1.0,
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      child: Image.network(
                        c.imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            Container(color: surfaceContainerHigh),
                      ),
                    ),
                    // Favorite button
                    Positioned(
                      top: 12,
                      right: 12,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: GestureDetector(
                              onTap: () {
                                final newVal = !_isFavorite;
                                setState(() => _isFavorite = newVal);
                                widget.onFavoriteToggle(c.id, newVal);
                              },
                              child: Icon(
                                _isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                color: _isFavorite
                                    ? Colors.redAccent
                                    : Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: _hovered ? primary : onSurface,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Instructor: ${c.instructor}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF67537C),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      /*if (c.action == CardAction.progress && c.progress != null)
                        ProgressSection(progress: c.progress!)
                      else */
                      if (c.action == CardAction.button &&
                          c.buttonLabel != null)
                        CardButton(
                          label: c.buttonLabel!,
                          filled: c.buttonFilled,
                        ),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// CardButton — used inside CourseCard
// TODO: wire onPressed to actual course enrollment action
// ─────────────────────────────────────────────────────
class CardButton extends StatelessWidget {
  final String label;
  final bool filled;

  const CardButton({Key? key, required this.label, required this.filled})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      width: double.infinity,
      child: filled
          ? ElevatedButton(
              onPressed: () {},
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: Text(label),
            )
          : OutlinedButton(
              onPressed: () {},
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.deepPurple,
                side: const BorderSide(color: Colors.deepPurple),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(label),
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
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        setState(() {
          if (data['avatarType'] == 'preset') {
            selectedAvatarId = data['avatarValue'];
          } else if (data['avatarType'] == 'custom') {
            currentAvatarUrl = data['avatarValue'];
          }
        });
      }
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

  // 💾 SAVE TO FIREBASE ONLY ON CONFIRM
  Future<void> _handleConfirm() async {
    debugPrint('AvatarPicker: _handleConfirm started');
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      debugPrint('AvatarPicker: No user logged in');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: User not logged in')),
        );
      }
      return;
    }

    if (localSelectedFile == null && selectedAvatarId == null) {
      debugPrint('AvatarPicker: Nothing selected, popping');
      Navigator.of(context).pop();
      return;
    }

    setState(() => _isSaving = true);

    try {
      if (localSelectedFile != null) {
        debugPrint('AvatarPicker: Uploading custom image...');
        final url = await uploadToFirebase(localSelectedFile!).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw Exception('Upload timed out'),
        );
        debugPrint('AvatarPicker: Upload success, saving to Firestore: $url');
        await saveToFirestore(avatarType: 'custom', avatarValue: url).timeout(
          const Duration(seconds: 15),
          onTimeout: () => throw Exception('Firestore save timed out'),
        );
      } else if (selectedAvatarId != null) {
        debugPrint('AvatarPicker: Saving preset: $selectedAvatarId');
        await saveToFirestore(
          avatarType: 'preset',
          avatarValue: selectedAvatarId!,
        ).timeout(
          const Duration(seconds: 15),
          onTimeout: () => throw Exception('Firestore save timed out'),
        );
      }

      debugPrint('AvatarPicker: All saved successfully, popping modal');
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e,stackTrace) {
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

  // ☁️ Upload photo to Firebase Storage
  Future<String> uploadToFirebase(File file) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('User not authenticated');

    final ref = FirebaseStorage.instance.ref().child(
      'avatars/$uid/profile.jpg',
    );
    final metadata = SettableMetadata(contentType: 'image/jpeg');

    // ✅ Use the snapshot directly from the task
    final TaskSnapshot snapshot = await ref.putFile(file, metadata);

    if (snapshot.state == TaskState.success) {
      final url = await snapshot.ref.getDownloadURL();
      return url;
    } else {
      throw Exception('Upload failed with state: ${snapshot.state}');
    }
  }

  // 💾 Save choice to Firestore
  Future<void> saveToFirestore({
    required String avatarType,
    required String avatarValue,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw Exception('User not authenticated');

    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'avatarType': avatarType,
      'avatarValue': avatarValue,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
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
      return CircleAvatar(
        radius: 45,
        backgroundColor: Colors.grey[200],
        backgroundImage: NetworkImage(currentAvatarUrl!),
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

                          return GestureDetector(
                            onTap: () {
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
                                      ? Colors.deepPurple
                                      : Colors.transparent,
                                  width: 3,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: Colors.deepPurple.withOpacity(
                                            0.3,
                                          ),
                                          blurRadius: 8,
                                          spreadRadius: 2,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: ClipOval(
                                child: Image.asset(
                                  avatarAssets[id]!,
                                  fit: BoxFit.cover,
                                ),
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
                      backgroundColor: Colors.deepPurple,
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
