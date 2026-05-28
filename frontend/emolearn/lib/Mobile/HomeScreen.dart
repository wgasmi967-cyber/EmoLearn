import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/gamification_provider.dart';
import '../providers/home_bootstrap_provider.dart';
import '../models/player_state_model.dart';
import '../services/dashboard_api_service.dart';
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
  static const double _headerExpandedHeight = 0.3;
  Map<String, dynamic>? _userData;
  bool _isLoadingUser = true;
  static const Duration _userDocTimeout = Duration(seconds: 10);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);

  @override
  void initState() {
    super.initState();
    final bootstrap = context.read<HomeBootstrapProvider>();
    if (bootstrap.userData != null) {
      _userData = bootstrap.userData;
      _isLoadingUser = false;
    } else {
      _loadUserData();
    }
    _scrollController.addListener(() {
      // Logic for scroll if needed, but no setState if not used in build
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _animateIn = true);
    });
  }

  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        debugPrint('HOME: loading user data for ${user.uid}');
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get()
            .timeout(_userDocTimeout);
        if (mounted) {
          setState(() {
            _userData = doc.data();
            _isLoadingUser = false;
          });
        }
        debugPrint('HOME: user data loaded');
      } on TimeoutException catch (e) {
        debugPrint('HOME: user data timeout: $e');
        try {
          final cached = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get(const GetOptions(source: Source.cache))
              .timeout(_cacheTimeout);
          debugPrint('HOME: user data cache fallback loaded');
          if (mounted) {
            setState(() {
              _userData = cached.data();
              _isLoadingUser = false;
            });
          }
          return;
        } catch (cacheError) {
          debugPrint('HOME: user data cache fallback failed: $cacheError');
        }
        if (mounted) {
          setState(() => _isLoadingUser = false);
        }
      } catch (e) {
        debugPrint('Error loading user data: $e');
        try {
          final cached = await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get(const GetOptions(source: Source.cache))
              .timeout(_cacheTimeout);
          debugPrint('HOME: user data cache fallback loaded after error');
          if (mounted) {
            setState(() {
              _userData = cached.data();
              _isLoadingUser = false;
            });
          }
          return;
        } catch (cacheError) {
          debugPrint('HOME: user data cache fallback failed: $cacheError');
        }
        if (mounted) {
          setState(() => _isLoadingUser = false);
        }
      }
    } else {
      if (mounted) {
        setState(() => _isLoadingUser = false);
      }
    }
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

  Widget _buildUserAvatar(double radius, {Map<String, dynamic>? userData}) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null && userData == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: appColors.primaryColor,
        child: Icon(Icons.person, color: Colors.white, size: radius * 0.6),
      );
    }
    final data = userData ?? {};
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
  }

  Widget _buildUserName({
    required double fontSize,
    required Color color,
    required FontWeight fontWeight,
    Map<String, dynamic>? userData,
  }) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null && userData == null) {
      return Text(
        'Guest',
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: fontWeight,
        ),
      );
    }

    String displayName = 'User';
    final data = userData ?? {};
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
      if (joined.isNotEmpty) displayName = joined;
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
  }

  Widget _buildExpandedHeader(BuildContext context, PlayerStateModel stats) {
    final double height = MediaQuery.of(context).size.height;
    final double expandedHeight = height * _headerExpandedHeight;

    return Container(
      height: expandedHeight,
      decoration: BoxDecoration(
        color: Provider.of<AppThemeProvider>(context).currentTheme.primaryColor,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(32),
          bottomRight: Radius.circular(32),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: _XPBar(
                  xp: stats.xpTotal,
                  level: stats.level,
                  rank: stats.rank,
                  progress: stats.levelProgress,
                  animate: _animateIn,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: _StreakFlame(
                        streak: stats.currentStreak,
                        animate: _animateIn,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _AccuracyRing(
                        accuracy: stats.accuracy,
                        correct: stats.totalCorrectAnswers,
                        total: stats.totalQuestionsAnswered,
                        animate: _animateIn,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final double width = MediaQuery.of(context).size.width;
    final double height = MediaQuery.of(context).size.height;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Please log in')));
    }

    return Directionality(
      textDirection: languageProvider.currentLanguage.isRTL
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: _isLoadingUser
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : Scaffold(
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
              appBar: AppBar(
                elevation: 0,
                backgroundColor: appColors.primaryColor,
                automaticallyImplyLeading: false,
                clipBehavior: Clip.antiAlias,
                titleSpacing: 0,
                toolbarHeight: kToolbarHeight,
                title: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _buildUserAvatar(18, userData: _userData),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildUserName(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          userData: _userData,
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const NotificationsScreen(),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.notifications,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              floatingActionButtonLocation:
                  FloatingActionButtonLocation.endFloat,
              body: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: Consumer<GamificationProvider>(
                      builder: (context, gamProvider, _) {
                        final stats =
                            gamProvider.state ?? PlayerStateModel(userId: '');
                        return Column(
                          children: [
                            _buildExpandedHeader(context, stats),
                            AnimatedOpacity(
                              opacity: _animateIn ? 1 : 0,
                              duration: const Duration(milliseconds: 600),
                              child: AnimatedSlide(
                                offset: _animateIn
                                    ? Offset.zero
                                    : const Offset(0, 0.03),
                                duration: const Duration(milliseconds: 600),
                                curve: Curves.easeOutCubic,
                                child: Column(
                                  children: [
                                    const SizedBox(height: 20),
                                    _Header(
                                      currentUserId: currentUser.uid,
                                      onViewMoreCourses:
                                          widget.onOpenCoursesTab,
                                      animate: _animateIn,
                                    ),
                                    const SizedBox(height: 30),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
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
    final bootstrap = Provider.of<HomeBootstrapProvider>(context);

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
              _WrongTipCard(
                userId: currentUserId,
                accentColor: appColors.accentColor,
              ),
              const SizedBox(height: 6),
              MyText(text: languageProvider.translate('recent_course')),
              const SizedBox(height: 8),
              _RecentCourseSection(
                currentUserId: currentUserId,
                initialRecentCourse: bootstrap.recentCourse,
              ),
              const SizedBox(height: 16),
              MyText(text: languageProvider.translate('explore')),
              const SizedBox(height: 6),
              _ExploreCoursesSection(
                onViewMoreCourses: onViewMoreCourses,
                initialCourses:
                    bootstrap.isLoading && bootstrap.exploreCourses.isEmpty
                    ? null
                    : bootstrap.exploreCourses,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WrongTipCard extends StatefulWidget {
  final String? userId;
  final Color accentColor;

  const _WrongTipCard({required this.userId, required this.accentColor});

  @override
  State<_WrongTipCard> createState() => _WrongTipCardState();
}

class _WrongTipCardState extends State<_WrongTipCard> {
  late Future<String?> _tipFuture;

  @override
  void initState() {
    super.initState();
    _tipFuture = _loadTip();
  }

  @override
  void didUpdateWidget(covariant _WrongTipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _tipFuture = _loadTip();
    }
  }

  Future<String?> _loadTip() {
    final userId = widget.userId;
    if (userId == null || userId.isEmpty) {
      return Future.value(null);
    }
    return DashboardApiService().fetchLatestWrongTip(userId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _tipFuture,
      builder: (context, snapshot) {
        final tip = snapshot.data?.trim().isNotEmpty == true
            ? snapshot.data!.trim()
            : 'No wrong answers yet. Suspiciously powerful behavior.';

        return Container(
          padding: const EdgeInsets.all(12),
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
            color: widget.accentColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            tip,
            style: const TextStyle(
              fontSize: 15,
              color: Color.fromARGB(255, 100, 100, 100),
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      },
    );
  }
}

class _RecentCourseSection extends StatefulWidget {
  final String? currentUserId;
  final Map<String, dynamic>? initialRecentCourse;

  const _RecentCourseSection({
    required this.currentUserId,
    this.initialRecentCourse,
  });

  @override
  State<_RecentCourseSection> createState() => _RecentCourseSectionState();
}

class _RecentCourseSectionState extends State<_RecentCourseSection> {
  static const Duration _recentTimeout = Duration(seconds: 10);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);
  Future<Map<String, dynamic>?>? _recentCourseFuture;
  Map<String, dynamic>? _prefetchedRecentCourse;
  final Map<String, Future<DocumentSnapshot<Map<String, dynamic>>>>
  _favFutures = {};

  @override
  void initState() {
    super.initState();
    _prefetchedRecentCourse = widget.initialRecentCourse;
    _updateRecentCourseFuture();
  }

  @override
  void didUpdateWidget(covariant _RecentCourseSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.initialRecentCourse != widget.initialRecentCourse) {
      _prefetchedRecentCourse = widget.initialRecentCourse;
      _updateRecentCourseFuture();
      _favFutures.clear();
    }
  }

  void _updateRecentCourseFuture() {
    if (_prefetchedRecentCourse != null) {
      _recentCourseFuture = null;
    } else if (widget.currentUserId == null) {
      _recentCourseFuture = null;
    } else {
      _recentCourseFuture = _loadRecentCourse();
    }
  }

  Widget _buildRecentCourseContent(Map<String, dynamic> recent) {
    final currentUserId = widget.currentUserId;
    final sourceDocId = (recent['source_doc_id'] ?? recent['course_id'] ?? '')
        .toString();
    final courseKey = (recent['course_id'] ?? sourceDocId).toString();
    final canFavorite = currentUserId != null && courseKey.isNotEmpty;

    final favFuture = canFavorite
        ? _favFutures.putIfAbsent(
            courseKey,
            () => _favoriteDocRef(
              uid: currentUserId!,
              courseKey: courseKey,
            ).get(),
          )
        : null;

    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: favFuture,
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
  }

  Future<Map<String, dynamic>?> _loadRecentCourse() async {
    debugPrint('HOME_RECENT: loading recent course');
    DocumentSnapshot<Map<String, dynamic>> userDoc;
    try {
      userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUserId)
          .get()
          .timeout(_recentTimeout);
    } on TimeoutException catch (e) {
      debugPrint('HOME_RECENT: timeout, fallback to cache: $e');
      userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.currentUserId)
          .get(const GetOptions(source: Source.cache))
          .timeout(_cacheTimeout);
    }

    final recent = (userDoc.data()?['Recent_Course'] is Map)
        ? Map<String, dynamic>.from(userDoc.data()!['Recent_Course'] as Map)
        : null;

    if (recent == null) return null;

    final sourceDocId = (recent['source_doc_id'] ?? recent['course_id'] ?? '')
        .toString();
    if (sourceDocId.isEmpty) return recent;

    try {
      DocumentSnapshot<Map<String, dynamic>> courseDoc;
      try {
        courseDoc = await FirebaseFirestore.instance
            .collection('courses')
            .doc(sourceDocId)
            .get()
            .timeout(_recentTimeout);
      } on TimeoutException {
        debugPrint('HOME_RECENT: source course timeout, fallback to cache');
        courseDoc = await FirebaseFirestore.instance
            .collection('courses')
            .doc(sourceDocId)
            .get(const GetOptions(source: Source.cache))
            .timeout(_cacheTimeout);
      }
      final courseData = courseDoc.data();
      if (courseData == null) return recent;

      final merged = Map<String, dynamic>.from(recent);
      merged['course_details'] = courseData['course_details'] is List
          ? courseData['course_details']
          : courseData['details'] is List
          ? courseData['details']
          : recent['course_details'] is List
          ? recent['course_details']
          : const [];
      merged['starter_questions'] = courseData['starter_questions'] is List
          ? courseData['starter_questions']
          : recent['starter_questions'] is List
          ? recent['starter_questions']
          : const [];
      merged['course_title'] ??=
          courseData['course_title'] ?? courseData['title'];
      merged['course_instructor'] ??=
          courseData['course_instructor'] ?? courseData['instructor'];
      merged['course_description'] ??=
          courseData['course_description'] ?? courseData['description'];
      return merged;
    } catch (e) {
      debugPrint('Error loading recent course source details: $e');
      return recent;
    }
  }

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
    final currentUserId = widget.currentUserId;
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

    if (_prefetchedRecentCourse != null) {
      return _buildRecentCourseContent(_prefetchedRecentCourse!);
    }

    return FutureBuilder<Map<String, dynamic>?>(
      future: _recentCourseFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Could not load recent course.',
                  style: TextStyle(color: Colors.redAccent),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _recentCourseFuture = _loadRecentCourse();
                    });
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        final recent = snapshot.data;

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

        return _buildRecentCourseContent(recent);
      },
    );
  }
}

class _ExploreCoursesSection extends StatefulWidget {
  final VoidCallback? onViewMoreCourses;
  final List<Map<String, dynamic>>? initialCourses;

  const _ExploreCoursesSection({this.onViewMoreCourses, this.initialCourses});

  @override
  State<_ExploreCoursesSection> createState() => _ExploreCoursesSectionState();
}

class _ExploreCoursesSectionState extends State<_ExploreCoursesSection> {
  static const Duration _coursesTimeout = Duration(seconds: 10);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);
  Future<QuerySnapshot<Map<String, dynamic>>>? _coursesFuture;
  List<Map<String, dynamic>>? _prefetchedCourses;
  final Map<String, Future<DocumentSnapshot<Map<String, dynamic>>>>
  _favFutures = {};

  @override
  void initState() {
    super.initState();
    _prefetchedCourses = widget.initialCourses;
    _coursesFuture = _loadCourses();
  }

  @override
  void didUpdateWidget(covariant _ExploreCoursesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCourses != widget.initialCourses) {
      _prefetchedCourses = widget.initialCourses;
      _favFutures.clear();
    }
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _loadCourses() async {
    debugPrint('HOME_EXPLORE: loading courses');
    try {
      return await FirebaseFirestore.instance
          .collection('courses')
          .limit(10)
          .get()
          .timeout(_coursesTimeout);
    } on TimeoutException catch (e) {
      debugPrint('HOME_EXPLORE: timeout, fallback to cache: $e');
      return FirebaseFirestore.instance
          .collection('courses')
          .limit(10)
          .get(const GetOptions(source: Source.cache))
          .timeout(_cacheTimeout);
    }
  }

  Widget _buildCoursesList(List<Map<String, dynamic>> courses) {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (courses.isEmpty) {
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
        ...courses.map((data) {
          final docId = (data['docId'] ?? data['course_id'] ?? '').toString();
          final courseKey = (data['course_id'] ?? docId).toString();

          if (currentUser == null || courseKey.isEmpty) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FirebaseCourseCard(
                courseData: data,
                docId: docId,
                showFavorite: false,
              ),
            );
          }

          final favFuture = _favFutures.putIfAbsent(
            courseKey,
            () => _favoriteDocRef(
              uid: currentUser.uid,
              courseKey: courseKey,
            ).get(),
          );

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: favFuture,
              builder: (context, favoriteSnapshot) {
                final isFavorite = favoriteSnapshot.data?.exists == true;
                return FirebaseCourseCard(
                  courseData: data,
                  docId: docId,
                  isFavorite: isFavorite,
                  onFavoriteTap: () => _toggleFavorite(
                    context: context,
                    courseKey: courseKey,
                    isFavorite: isFavorite,
                    data: data,
                    sourceDocId: docId,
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
                widget.onViewMoreCourses ??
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
                color: Provider.of<AppThemeProvider>(
                  context,
                ).currentTheme.primaryColor,
              ),
            ),
          ),
        ),
      ],
    );
  }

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

    if (_prefetchedCourses != null) {
      return _buildCoursesList(_prefetchedCourses!);
    }

    return FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
      future: _coursesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Could not load courses.',
                  style: TextStyle(color: Colors.redAccent),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _coursesFuture = _loadCourses();
                    });
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }

        final docs = snapshot.data?.docs ?? const [];
        return _buildCoursesList(
          docs
              .map((doc) => <String, dynamic>{...doc.data(), 'docId': doc.id})
              .toList(),
        );
      },
    );
  }
}

class _XPBar extends StatelessWidget {
  final int xp;
  final int level;
  final String rank;
  final double progress;
  final bool animate;

  const _XPBar({
    required this.xp,
    required this.level,
    required this.rank,
    required this.progress,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Level $level — $rank',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            Text(
              '${xp % 500} / 500 XP',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: animate ? progress : 0),
            duration: const Duration(milliseconds: 1500),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 12,
              backgroundColor: Colors.white.withOpacity(0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
            ),
          ),
        ),
      ],
    );
  }
}

class _StreakFlame extends StatelessWidget {
  final int streak;
  final bool animate;

  const _StreakFlame({required this.streak, required this.animate});

  @override
  Widget build(BuildContext context) {
    final hasStreak = streak > 0;
    final flameSize = 30.0 + (streak.clamp(0, 30) * 1.5);
    final glowOpacity = (streak.clamp(0, 10) / 15.0).clamp(0.1, 0.6);

    return Container(
      height: 150,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              if (hasStreak)
                Container(
                  width: flameSize + 20,
                  height: flameSize + 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.orange.withOpacity(glowOpacity),
                        blurRadius: 20,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                ),
              Icon(
                Icons.local_fire_department,
                size: flameSize,
                color: hasStreak ? Colors.orange : Colors.grey.shade400,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            hasStreak ? '$streak Day Streak' : 'Start your streak!',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: hasStreak ? 18 : 14,
              shadows: hasStreak
                  ? [
                      Shadow(
                        color: Colors.orange.withOpacity(0.5),
                        blurRadius: 10,
                      ),
                    ]
                  : [],
            ),
          ),
          if (!hasStreak)
            const Text(
              'Start today!',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class _AccuracyRing extends StatelessWidget {
  final double accuracy;
  final int correct;
  final int total;
  final bool animate;

  const _AccuracyRing({
    required this.accuracy,
    required this.correct,
    required this.total,
    required this.animate,
  });

  Color _getColor() {
    if (accuracy < 0.5) return Colors.redAccent;
    if (accuracy < 0.75) return Colors.orangeAccent;
    return Colors.greenAccent;
  }

  @override
  Widget build(BuildContext context) {
    final color = _getColor();

    return Container(
      height: 150,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            width: 60,
            child: Stack(
              alignment: Alignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: animate ? accuracy : 0),
                  duration: const Duration(milliseconds: 1500),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => CircularProgressIndicator(
                    value: value,
                    strokeWidth: 8,
                    backgroundColor: Colors.white.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
                Text(
                  '${(accuracy * 100).toInt()}%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Accuracy',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          Text(
            '$correct / $total correct',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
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
