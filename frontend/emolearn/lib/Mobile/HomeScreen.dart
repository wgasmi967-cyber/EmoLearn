import 'dart:ui';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/gamification_provider.dart';
import '../models/player_state_model.dart';
import 'Component/Component.dart';
import 'Component/AppThemeProvider.dart';
import 'Chat/ChatScreen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'Settings/Dashboard.dart';
import 'Pages/NotificationsScreen.dart';
import 'Course/FirebaseCourseScreen.dart';
import 'CourseScreen.dart';
import 'Settings/Profile.dart';
import 'Component/AppLanguageProvider.dart';

// ─────────────────────────────────────────────
//  App entry (remove if embedding in existing app)
// ─────────────────────────────────────────────

class HomeScreen extends StatelessWidget {
  final VoidCallback? onOpenCoursesTab;
  final int homeActivationToken;

  const HomeScreen({
    super.key,
    this.onOpenCoursesTab,
    this.homeActivationToken = 0,
  });
  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<AppThemeProvider>(context);
    return Theme(
      data: themeProvider.themeData,
      child: CreativeMindScreen(
        onOpenCoursesTab: onOpenCoursesTab,
        homeActivationToken: homeActivationToken,
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Color palette — now resolved from theme
// ─────────────────────────────────────────────

// ─────────────────────────────────────────────
//  Main screen
// ─────────────────────────────────────────────
class CreativeMindScreen extends StatefulWidget {
  final VoidCallback? onOpenCoursesTab;
  final int homeActivationToken;

  const CreativeMindScreen({
    super.key,
    this.onOpenCoursesTab,
    this.homeActivationToken = 0,
  });
  @override
  State<CreativeMindScreen> createState() => _CreativeMindScreenState();
}

class _CreativeMindScreenState extends State<CreativeMindScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _animateIn = false;
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      final offset = _scrollController.offset;

      if (offset > 20 && !_isScrolled) {
        setState(() => _isScrolled = true);
      } else if (offset <= 20 && _isScrolled) {
        setState(() => _isScrolled = false);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _animateIn = true);
    });
  }

  @override
  void didUpdateWidget(covariant CreativeMindScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.homeActivationToken != widget.homeActivationToken) {
      _replayEntranceAnimation();
    }
  }

  void _replayEntranceAnimation() {
    if (!mounted) return;
    setState(() => _animateIn = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _animateIn = true);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildUserAvatar(double radius) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: appColors.primaryColor,
        child: Icon(Icons.person, color: Colors.white, size: radius * 0.6),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return CircleAvatar(
            radius: radius,
            backgroundColor: appColors.primaryColor,
            child: Icon(Icons.person, color: Colors.white, size: radius * 0.6),
          );
        }

        final data = snapshot.data!.data() ?? {};
        final avatarType = data['avatarType'];
        final avatarValue = data['avatarValue'];

        ImageProvider? imageProvider;

        if (avatarType == 'custom' && avatarValue != null) {
          final avatarString = avatarValue.toString();
          if (avatarString.startsWith('data:image')) {
            final parts = avatarString.split(',');
            if (parts.length > 1) {
              imageProvider = MemoryImage(base64Decode(parts[1]));
            }
          } else {
            imageProvider = NetworkImage(avatarString);
          }
        } else if (avatarType == 'preset' && avatarValue != null) {
          final avatarId = avatarValue.toString();
          final extension = avatarId == 'boy4' ? 'jpg' : 'avif';
          imageProvider = AssetImage('assets/images/$avatarId.$extension');
        }

        return CircleAvatar(
          radius: radius,
          backgroundColor: appColors.primaryColor,
          backgroundImage: imageProvider,
          onBackgroundImageError: imageProvider != null ? (_, _) {} : null,
          child: imageProvider == null
              ? Icon(Icons.person, color: Colors.white, size: radius * 0.6)
              : null,
        );
      },
    );
  }

  Widget _buildUserName({
    required double fontSize,
    required Color color,
    required FontWeight fontWeight,
  }) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return Text(
        'Guest',
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: fontWeight,
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots(),
      builder: (context, snapshot) {
        String displayName = 'User';

        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() ?? {};
          final fullName = data['fullName']?.toString().trim() ?? '';
          if (fullName.isNotEmpty) {
            displayName = fullName;
          } else {
            final firstName = data['name']?.toString() ?? '';
            final lastName = data['surname']?.toString() ?? '';
            final joined = [
              firstName,
              lastName,
            ].where((item) => item.trim().isNotEmpty).join(' ');
            if (joined.isNotEmpty) {
              displayName = joined;
            }
          }
        }

        return Text(
          displayName,
          style: TextStyle(
            fontSize: fontSize,
            color: color,
            fontWeight: fontWeight,
          ),
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final double width = MediaQuery.of(context).size.width;
    final double height = MediaQuery.of(context).size.height;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    return Directionality(
      textDirection: languageProvider.currentLanguage.isRTL
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Stack(
        children: [
          Scaffold(
            floatingActionButton: FloatingActionButton(
              onPressed: () {},
              backgroundColor: appColors.primaryColor,
              elevation: 6,
              shape: const CircleBorder(),
              child: IconButton(
                icon: const Icon(
                  Icons.assistant,
                  color: Colors.white,
                  size: 28,
                ),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          ChatScreen(userId: currentUser?.uid ?? 'guest'),
                    ),
                  );
                },
              ),
            ),
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(400),
              child: AnimatedCrossFade(
                duration: const Duration(milliseconds: 600),
                crossFadeState: _isScrolled
                    ? CrossFadeState.showFirst
                    : CrossFadeState.showSecond,
                firstChild: Container(
                  height: 80,
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SafeArea(
                    child: Row(
                      children: [
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const Profile(),
                              ),
                            );
                          },
                          child: _buildUserAvatar(20),
                        ),
                        const SizedBox(width: 8),
                        _buildUserName(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: appColors.primaryColor,
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const NotificationsScreen(),
                              ),
                            );
                          },
                          icon: Icon(
                            Icons.notifications,
                            color: appColors.primaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                secondChild: Consumer<GamificationProvider>(
                  builder: (context, gamProvider, _) {
                    final stats =
                        gamProvider.state ?? PlayerStateModel(userId: '');
                    final progress = (stats.total_study_minutes / 60).clamp(
                      0.0,
                      1.0,
                    );

                    return SizedBox(
                      height: height * 0.48,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            top: 0,
                            right: 0,
                            height: 200 * 0.80,
                            child: Container(
                              decoration: BoxDecoration(
                                color: appColors.primaryColor,
                                borderRadius: const BorderRadius.only(
                                  bottomLeft: Radius.circular(24),
                                  bottomRight: Radius.circular(24),
                                ),
                              ),
                            ),
                          ),
                          SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    children: [
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const Profile(),
                                            ),
                                          );
                                        },
                                        child: _buildUserAvatar(20),
                                      ),
                                      const SizedBox(width: 8),
                                      _buildUserName(
                                        fontSize: 20,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.notifications,
                                          color: Colors.white,
                                          size: 26,
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const NotificationsScreen(),
                                            ),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                  onBackgroundImageError: (_, __) {},
                                ),
                                Container(
                                  width: double.infinity,
                                  color: Colors.transparent,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 12,
                                  ),
                                  child: Container(
                                    height: 120,
                                    decoration: BoxDecoration(
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.grey.withOpacity(0.5),
                                          spreadRadius: 2,
                                          blurRadius: 5,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    width: width * 0.8,
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            const SizedBox(width: 16),
                                            MyText(
                                              text: languageProvider.translate(
                                                'learned_today',
                                              ),
                                              size: 14,
                                            ),
                                            const Spacer(),
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                padding: EdgeInsets.zero,
                                                minimumSize: Size(
                                                  width * 0.25,
                                                  30,
                                                ),
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (context) =>
                                                        const Dashboard(),
                                                  ),
                                                );
                                              },
                                              child: MyText(
                                                text: languageProvider
                                                    .translate('my_badges'),
                                                size: 14,
                                                color: appColors.primaryColor,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                          ],
                                        ),
                                        Row(
                                          children: [
                                            const SizedBox(width: 16),
                                            _AnimatedCountLabel(
                                              value: stats.total_study_minutes,
                                              suffix: 'min ',
                                              size: 25,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black,
                                              animate: _animateIn,
                                            ),
                                            _AnimatedCountLabel(
                                              value: 60,
                                              suffix: 'min',
                                              prefix: '/ ',
                                              fontWeight: FontWeight.w500,
                                              size: 17,
                                              color: Colors.grey,
                                              animate: _animateIn,
                                            ),
                                          ],
                                        ),
                                        const Spacer(),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                          child: _AnimatedLinearProgressSection(
                                            progress: progress,
                                            color: appColors.primaryColor,
                                            bgColor:
                                                appColors.primaryColorLight,
                                            animate: _animateIn,
                                          ),
                                        ),
                                        SizedBox(height: height * 0.02),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Spacer(),
                                    _AnimatedProgressor(
                                      label: languageProvider.translate(
                                        'streaks',
                                      ),
                                      value: (stats.currentStreak / 7).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      description:
                                          '${stats.currentStreak} days',
                                      animate: _animateIn,
                                    ),
                                    const Spacer(),
                                    _AnimatedProgressor(
                                      label: languageProvider.translate(
                                        'accuracy',
                                      ),
                                      value: stats.accuracy,
                                      description:
                                          '${(stats.accuracy * 100).toInt()}%',
                                      animate: _animateIn,
                                    ),
                                    const Spacer(),
                                    _AnimatedProgressor(
                                      label: 'XP',
                                      value: (stats.xpTotal % 500) / 500,
                                      description: stats.xpTotal.toString(),
                                      animate: _animateIn,
                                    ),
                                    const Spacer(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
            body: CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: AnimatedOpacity(
                    opacity: _animateIn ? 1 : 0,
                    duration: const Duration(milliseconds: 600),
                    child: AnimatedSlide(
                      offset: _animateIn ? Offset.zero : const Offset(0, 0.03),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      child: Column(
                        children: [
                          const SizedBox(height: 20),
                          _Header(
                            currentUserId: currentUser?.uid,
                            onViewMoreCourses: widget.onOpenCoursesTab,
                            animate: _animateIn,
                          ),
                          const SizedBox(height: 30),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String? currentUserId;
  final VoidCallback? onViewMoreCourses;
  final bool animate;

  const _Header({
    this.currentUserId,
    this.onViewMoreCourses,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    return AnimatedOpacity(
      opacity: animate ? 1 : 0,
      duration: const Duration(milliseconds: 1000),
      child: AnimatedSlide(
        offset: animate ? Offset.zero : const Offset(0, 0.03),
        duration: const Duration(milliseconds: 1000),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MyText(text: languageProvider.translate('tip_of_day')),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(4),
                width: double.infinity,
                decoration: BoxDecoration(
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.white,
                      spreadRadius: 2,
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                  color: appColors.accentColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  style: TextStyle(
                    fontSize: 15,
                    color: Color.fromARGB(255, 100, 100, 100),
                    fontWeight: FontWeight.w500,
                  ),
                  'Congratulations, you solved 5+3 perfectly. Unfortunately, the question was 9/5+3. PEMDAS called, it wants an apology.',
                ),
              ),
              const SizedBox(height: 6),
              MyText(text: languageProvider.translate('recent_course')),
              const SizedBox(height: 8),
              _RecentCourseSection(currentUserId: currentUserId),
              const SizedBox(height: 16),
              MyText(text: languageProvider.translate('explore')),
              const SizedBox(height: 6),
              _ExploreCoursesSection(onViewMoreCourses: onViewMoreCourses),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCourseSection extends StatelessWidget {
  final String? currentUserId;

  const _RecentCourseSection({required this.currentUserId});

  DocumentReference<Map<String, dynamic>> _favoriteDocRef({
    required String uid,
    required String courseKey,
  }) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('Favorite_Courses')
        .doc(courseKey);
  }

  Future<void> _toggleFavorite({
    required BuildContext context,
    required String courseKey,
    required bool isFavorite,
    required Map<String, dynamic> data,
    required String sourceDocId,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final docRef = _favoriteDocRef(uid: currentUser.uid, courseKey: courseKey);

    try {
      if (isFavorite) {
        await docRef.delete();
      } else {
        await docRef.set({
          'course_id': (data['course_id'] ?? sourceDocId).toString(),
          'source_doc_id': sourceDocId,
          'course_title':
              (data['course_title'] ?? data['title'] ?? 'Untitled course')
                  .toString(),
          'course_instructor':
              (data['course_instructor'] ?? 'Unknown instructor').toString(),
          'course_description': (data['course_description'] ?? '').toString(),
          'course_details': data['course_details'] is List
              ? data['course_details']
              : const [],
          'starter_questions': data['starter_questions'] is List
              ? data['starter_questions']
              : const [],
          'extracted_at': (data['extracted_at'] ?? '').toString(),
          'saved_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (currentUserId == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Sign in to see your recent course.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(currentUserId)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final recent = (data?['Recent_Course'] is Map)
            ? Map<String, dynamic>.from(data!['Recent_Course'] as Map)
            : null;

        if (recent == null) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'No recent course yet. Start a quiz to add one.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        final sourceDocId =
            (recent['source_doc_id'] ?? recent['course_id'] ?? '').toString();
        final courseKey = (recent['course_id'] ?? sourceDocId).toString();
        final canFavorite = courseKey.isNotEmpty;

        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: canFavorite
              ? _favoriteDocRef(
                  uid: currentUserId!,
                  courseKey: courseKey,
                ).snapshots()
              : null,
          builder: (context, favoriteSnapshot) {
            final isFavorite = favoriteSnapshot.data?.exists == true;
            return FirebaseCourseCard(
              courseData: recent,
              docId: sourceDocId,
              showFavorite: canFavorite,
              isFavorite: isFavorite,
              onFavoriteTap: canFavorite
                  ? () => _toggleFavorite(
                      context: context,
                      courseKey: courseKey,
                      isFavorite: isFavorite,
                      data: recent,
                      sourceDocId: sourceDocId,
                    )
                  : null,
              onTap: sourceDocId.isEmpty
                  ? null
                  : () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FirebaseCourseDetailScreen(
                            docId: sourceDocId,
                            courseData: recent,
                          ),
                        ),
                      );
                    },
            );
          },
        );
      },
    );
  }
}

class _ExploreCoursesSection extends StatelessWidget {
  final VoidCallback? onViewMoreCourses;

  const _ExploreCoursesSection({this.onViewMoreCourses});

  DocumentReference<Map<String, dynamic>> _favoriteDocRef({
    required String uid,
    required String courseKey,
  }) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('Favorite_Courses')
        .doc(courseKey);
  }

  Future<void> _toggleFavorite({
    required BuildContext context,
    required String courseKey,
    required bool isFavorite,
    required Map<String, dynamic> data,
    required String sourceDocId,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    final docRef = _favoriteDocRef(uid: currentUser.uid, courseKey: courseKey);

    try {
      if (isFavorite) {
        await docRef.delete();
      } else {
        await docRef.set({
          'course_id': (data['course_id'] ?? sourceDocId).toString(),
          'source_doc_id': sourceDocId,
          'course_title':
              (data['course_title'] ?? data['title'] ?? 'Untitled course')
                  .toString(),
          'course_instructor':
              (data['course_instructor'] ?? 'Unknown instructor').toString(),
          'course_description': (data['course_description'] ?? '').toString(),
          'course_details': data['course_details'] is List
              ? data['course_details']
              : const [],
          'starter_questions': data['starter_questions'] is List
              ? data['starter_questions']
              : const [],
          'extracted_at': (data['extracted_at'] ?? '').toString(),
          'saved_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('courses')
          .limit(10)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Could not load courses.',
              style: TextStyle(color: Colors.redAccent),
            ),
          );
        }

        final docs = snapshot.data?.docs ?? const [];
        if (docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No courses available yet.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...docs.map((doc) {
              final data = doc.data();
              final courseKey = (data['course_id'] ?? doc.id).toString();
              final currentUser = FirebaseAuth.instance.currentUser;

              if (currentUser == null) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FirebaseCourseCard(
                    courseData: data,
                    docId: doc.id,
                    showFavorite: false,
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: _favoriteDocRef(
                    uid: currentUser.uid,
                    courseKey: courseKey,
                  ).snapshots(),
                  builder: (context, favoriteSnapshot) {
                    final isFavorite = favoriteSnapshot.data?.exists == true;
                    return FirebaseCourseCard(
                      courseData: data,
                      docId: doc.id,
                      isFavorite: isFavorite,
                      onFavoriteTap: () => _toggleFavorite(
                        context: context,
                        courseKey: courseKey,
                        isFavorite: isFavorite,
                        data: data,
                        sourceDocId: doc.id,
                      ),
                    );
                  },
                ),
              );
            }),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed:
                    onViewMoreCourses ??
                    () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CourseScreen()),
                      );
                    },
                child: Text(
                  'View more',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: appColors.primaryColor,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AnimatedLinearProgressSection extends StatelessWidget {
  final double progress;
  final Color? color;
  final Color? bgColor;
  final bool animate;

  const _AnimatedLinearProgressSection({
    required this.progress,
    required this.animate,
    this.color,
    this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: animate ? progress : 0),
      duration: const Duration(milliseconds: 10000),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) {
        return ProgressSection(
          progress: current,
          color: color,
          bgColor: bgColor,
        );
      },
    );
  }
}

class _AnimatedProgressor extends StatelessWidget {
  final String label;
  final double value;
  final String description;
  final bool animate;

  const _AnimatedProgressor({
    required this.label,
    required this.value,
    required this.description,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: animate ? value : 0),
      duration: const Duration(milliseconds: 20000),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) {
        return Progressor(
          label: label,
          value: current,
          description: description,
        );
      },
    );
  }
}

class _AnimatedCountLabel extends StatelessWidget {
  final int value;
  final String suffix;
  final String prefix;
  final double size;
  final FontWeight fontWeight;
  final Color color;
  final bool animate;

  const _AnimatedCountLabel({
    required this.value,
    this.suffix = '',
    this.prefix = '',
    required this.size,
    required this.fontWeight,
    required this.color,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: animate ? value.toDouble() : 0),
      duration: const Duration(milliseconds: 20000),
      curve: Curves.easeOutCubic,
      builder: (context, current, child) {
        return Text(
          '$prefix${current.round()}$suffix',
          style: TextStyle(
            fontSize: size,
            fontWeight: fontWeight,
            color: color,
          ),
        );
      },
    );
  }
}
