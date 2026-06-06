import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shimmer/shimmer.dart';

import '../models/course_category.dart';
import 'Course/FirebaseCourseScreen.dart';
import 'CourseScreen.dart';
import '../services/my_learning_service.dart';

class MyLearningScreen extends StatefulWidget {
  final int activationToken;

  const MyLearningScreen({super.key, this.activationToken = 0});

  @override
  State<MyLearningScreen> createState() => _MyLearningScreenState();
}

enum _LearningFilter { all, inProgress, completed }

class _MyLearningScreenState extends State<MyLearningScreen> {
  _LearningFilter _filter = _LearningFilter.all;
  List<Map<String, dynamic>> _courses = const [];
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  @override
  void didUpdateWidget(covariant MyLearningScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activationToken != widget.activationToken) {
      _loadCourses(showSkeleton: false);
    }
  }

  Future<void> _loadCourses({bool showSkeleton = true}) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      if (!mounted) return;
      setState(() {
        _courses = const [];
        _loading = false;
        _errorMessage = null;
      });
      return;
    }

    if (showSkeleton && mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }

    try {
      final courses = await MyLearningService.instance.fetchUserCourses(
        currentUser.uid,
      );
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _loading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.toString();
      });
    }
  }

  Color _progressColor(int value) {
    if (value >= 100) return const Color(0xFF10B981);
    if (value >= 67) return const Color(0xFF3B82F6);
    if (value >= 34) return const Color(0xFFFBBF24);
    return const Color(0xFFF87171);
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'completed':
        return 'Completed';
      case 'in_progress':
        return 'In Progress';
      default:
        return 'Not Started';
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return const Color(0xFF10B981);
      case 'in_progress':
        return const Color(0xFF3B82F6);
      default:
        return const Color(0xFF9CA3AF);
    }
  }

  List<Map<String, dynamic>> _applyFilter(List<Map<String, dynamic>> docs) {
    switch (_filter) {
      case _LearningFilter.inProgress:
        return docs.where((doc) => doc['status'] == 'in_progress').toList();
      case _LearningFilter.completed:
        return docs.where((doc) => doc['status'] == 'completed').toList();
      case _LearningFilter.all:
        return docs;
    }
  }

  Future<void> _openCourse(Map<String, dynamic> data) async {
    final sourceDocId = (data['source_doc_id'] ?? data['courseId'] ?? '')
        .toString();
    if (sourceDocId.isEmpty) return;

    final courseDoc = await FirebaseFirestore.instance
        .collection('courses')
        .doc(sourceDocId)
        .get();
    final courseData = courseDoc.data() ?? <String, dynamic>{};
    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FirebaseCourseDetailScreen(
          docId: sourceDocId,
          courseData: {...courseData, ...data},
        ),
      ),
    );
  }

  Future<void> _deleteCourse(String userId, String courseId) async {
    await MyLearningService.instance.deleteCourse(
      userId: userId,
      courseId: courseId,
    );
    await _loadCourses(showSkeleton: false);
  }

  String _relativeTime(dynamic raw) {
    if (raw == null) return 'just now';
    DateTime? date;
    if (raw is Timestamp) {
      date = raw.toDate();
    } else {
      date = DateTime.tryParse(raw.toString());
    }
    if (date == null) return 'just now';
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Widget _buildLoadingSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      itemCount: 4,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Shimmer.fromColors(
            baseColor: const Color(0xFFEBEEF6),
            highlightColor: const Color(0xFFF6F8FC),
            child: Container(
              height: 168,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({bool completedOnly = false}) {
    if (completedOnly) {
      return _buildCompletedEmptyState();
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF43E6C5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.menu_book_rounded,
                color: Colors.white,
                size: 54,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              "You haven't started learning yet 📚",
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF141B34),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Start an assignment, a flashcard session, or read a summary to track your progress',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF5B6478),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CourseScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Explore Courses',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompletedEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF43E6C5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.verified_rounded,
                color: Colors.white,
                size: 54,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No course completed yet',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF141B34),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Answer 10 assignment questions in a course to mark it completed.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF5B6478),
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(_LearningFilter value, String label) {
    final selected = _filter == value;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          setState(() {
            _filter = value;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF6C63FF) : const Color(0xFFF1F3F8),
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: const Color(0xFF6C63FF).withValues(alpha: 0.22),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : const [],
          ),
          child: Center(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.visible,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF141B34),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(String userId, Map<String, dynamic> data) {
    final title = (data['courseTitle'] ?? data['courseId'] ?? 'Untitled course')
        .toString();
    final category = courseCategoryLabel(data);
    final thumbnail = (data['courseThumbnail'] ?? '').toString();
    final status = (data['status'] ?? 'not_started').toString();
    final progress = ((data['overall_progress_percent'] ?? 0) as num)
        .toInt()
        .clamp(0, 100);

    final p = (data['progress'] is Map)
        ? Map<String, dynamic>.from(data['progress'] as Map)
        : <String, dynamic>{};
    final quiz = (p['quiz'] is Map)
        ? Map<String, dynamic>.from(p['quiz'] as Map)
        : <String, dynamic>{};
    final cards = (p['flashcards'] is Map)
        ? Map<String, dynamic>.from(p['flashcards'] as Map)
        : <String, dynamic>{};
    final summary = (p['summary'] is Map)
        ? Map<String, dynamic>.from(p['summary'] as Map)
        : <String, dynamic>{};

    final questionsAnswered = (quiz['total_questions_answered'] ?? 0) as num;
    final cardsSeen = (cards['total_cards_seen'] ?? 0) as num;
    final summarySeconds = (summary['total_time_spent_seconds'] ?? 0) as num;
    final summaryMinutes = (summarySeconds / 60).floor();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _openCourse(data),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE9ECF5)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF111827).withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: thumbnail.isNotEmpty
                          ? Image.network(
                              thumbnail,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  _thumbFallback(),
                            )
                          : _thumbFallback(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF141B34),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$category • Last accessed: ${_relativeTime(data['last_accessed_at'])}',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF667085),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _statusColor(status).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${status == 'completed'
                            ? '✅'
                            : status == 'in_progress'
                            ? '🔵'
                            : '⚪'} ${_statusLabel(status)}',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          color: _statusColor(status),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress / 100),
                          duration: const Duration(milliseconds: 650),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) {
                            return LinearProgressIndicator(
                              value: value,
                              minHeight: 9,
                              backgroundColor: const Color(0xFFE9ECF5),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _progressColor(progress),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '$progress%',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w800,
                        color: _progressColor(progress),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _miniBadge(
                      '🧩 ${questionsAnswered.toInt()} questions answered',
                    ),
                    _miniBadge('🃏 ${cardsSeen.toInt()} / 20 cards seen'),
                    _miniBadge('📋 $summaryMinutes min spent'),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _pill(const Color(0xFF6C63FF), '🧩 Assignment'),
                    _pill(const Color(0xFF43E6C5), '🃏 Cards'),
                    _pill(const Color(0xFFF59E0B), '📋 Summary'),
                    IconButton(
                      tooltip: 'Remove from My Learning',
                      constraints: const BoxConstraints.tightFor(
                        width: 40,
                        height: 40,
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _deleteCourse(
                        userId,
                        (data['courseId'] ?? '').toString(),
                      ),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(Color color, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _miniBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: GoogleFonts.poppins(
          fontSize: 11,
          color: const Color(0xFF44506A),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF6C63FF), Color(0xFF43E6C5)],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.school_rounded, color: Colors.white),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: Color(0xFFEF4444),
              size: 46,
            ),
            const SizedBox(height: 14),
            Text(
              'Could not load My Learning',
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF141B34),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? 'Backend request failed.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: const Color(0xFF667085),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _loadCourses(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
              ),
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'My Learning',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w800,
            color: const Color(0xFF141B34),
          ),
        ),
      ),
      body: currentUser == null
          ? _buildEmptyState()
          : _loading
          ? _buildLoadingSkeleton()
          : _errorMessage != null
          ? _buildErrorState()
          : _buildCourseList(currentUser.uid),
    );
  }

  Widget _buildCourseList(String userId) {
    final docs = _applyFilter(_courses);

    return RefreshIndicator(
      onRefresh: () => _loadCourses(showSkeleton: false),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          _buildFilterBar(),
          const SizedBox(height: 12),
          if (docs.isEmpty)
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.62,
              child: _buildEmptyState(
                completedOnly: _filter == _LearningFilter.completed,
              ),
            )
          else
            ...docs.map((doc) => _buildCard(userId, doc)),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 3,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          switch (index) {
            case 0:
              return _filterChip(_LearningFilter.all, 'All');
            case 1:
              return _filterChip(_LearningFilter.inProgress, 'In Progress');
            default:
              return _filterChip(_LearningFilter.completed, 'Completed');
          }
        },
      ),
    );
  }
}
