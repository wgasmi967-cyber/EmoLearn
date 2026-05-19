import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;

import '../Component/AppThemeProvider.dart';
import '../../providers/gamification_provider.dart';
import 'course_summary_bottom_sheet.dart';
import 'flashcards_bottom_sheet.dart';
import 'QuizScreen.dart';
import 'package:emolearn/services/emotion_service.dart';
import 'package:emolearn/services/session_question_service.dart';
import 'package:emolearn/services/backend_config.dart';
import 'package:emolearn/services/course_summary_service.dart';
import 'package:emolearn/services/course_flashcard_service.dart';

enum _SummaryButtonState { idle, loading, loaded, error }

enum _FlashcardButtonState { idle, loading, loaded, error }

class FirebaseCourseDetailScreen extends StatefulWidget {
  final String docId;
  final Map<String, dynamic> courseData;

  const FirebaseCourseDetailScreen({
    super.key,
    required this.docId,
    required this.courseData,
  });

  @override
  State<FirebaseCourseDetailScreen> createState() =>
      _FirebaseCourseDetailScreenState();
}

class _FirebaseCourseDetailScreenState
    extends State<FirebaseCourseDetailScreen> {
  static const Duration _startSessionTimeout = Duration(seconds: 15);

  bool _startingSession = false;
  bool _favoriteBusy = false;
  _SummaryButtonState _summaryButtonState = _SummaryButtonState.idle;
  _FlashcardButtonState _flashcardButtonState = _FlashcardButtonState.idle;
  Map<String, dynamic>? _sessionData;
  final SessionQuestionService _questionService = SessionQuestionService();
  final CourseSummaryService _summaryService = CourseSummaryService.instance;
  final CourseFlashcardService _flashcardService =
      CourseFlashcardService.instance;

  String get _courseKey {
    final courseId = _value('course_id', fallback: '');
    if (courseId.isNotEmpty) return courseId;
    return widget.docId;
  }

  @override
  void dispose() {
    // best-effort stop; non-blocking
    EmotionService.stopRecording();
    super.dispose();
  }

  DocumentReference<Map<String, dynamic>> _favoriteDocRef(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('Favorite_Courses')
        .doc(_courseKey);
  }

  Future<void> _toggleFavorite(bool isFavoriteNow) async {
    if (_favoriteBusy) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    setState(() => _favoriteBusy = true);
    final docRef = _favoriteDocRef(currentUser.uid);

    try {
      if (isFavoriteNow) {
        await docRef.delete();
      } else {
        await docRef.set({
          'course_id': _value('course_id', fallback: widget.docId),
          'source_doc_id': widget.docId,
          'course_title': _value(
            'course_title',
            fallback: _value('title', fallback: 'Untitled course'),
          ),
          'course_instructor': _value(
            'course_instructor',
            fallback: 'Unknown instructor',
          ),
          'course_description': _value('course_description', fallback: ''),
          'course_details': _list('course_details'),
          'starter_questions': _list('starter_questions'),
          'extracted_at': _value('extracted_at'),
          'saved_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update favorites: $e')));
    } finally {
      if (mounted) {
        setState(() => _favoriteBusy = false);
      }
    }
  }

  String get _backendBaseUrl => BackendConfig.baseUrl;

  String get _summaryButtonLabel {
    switch (_summaryButtonState) {
      case _SummaryButtonState.loading:
        return 'Generating...';
      case _SummaryButtonState.error:
        return 'Try Again';
      case _SummaryButtonState.loaded:
      case _SummaryButtonState.idle:
        return '📋 Summary';
    }
  }

  Color get _summaryButtonColor {
    return _summaryButtonState == _SummaryButtonState.error
        ? Colors.redAccent
        : const Color(0xFF6C63FF);
  }

  String get _flashcardButtonLabel {
    switch (_flashcardButtonState) {
      case _FlashcardButtonState.loading:
        return 'Preparing...';
      case _FlashcardButtonState.error:
        return 'Try Again';
      case _FlashcardButtonState.loaded:
      case _FlashcardButtonState.idle:
        return '🃏 Flashcards';
    }
  }

  Color get _flashcardButtonColor {
    return _flashcardButtonState == _FlashcardButtonState.error
        ? Colors.redAccent
        : const Color(0xFF43E6C5);
  }

  String _value(String key, {String fallback = ''}) {
    final v = widget.courseData[key];
    if (v == null) return fallback;
    return v.toString();
  }

  List<dynamic> _list(String key) {
    final v = widget.courseData[key];
    if (v is List) return v;
    return const [];
  }

  Map<String, dynamic> _safeParseJson(
    String jsonString,
    Map<String, dynamic> fallback,
  ) {
    try {
      final parsed = jsonDecode(jsonString);
      if (parsed is Map<String, dynamic>) {
        return parsed;
      }
      return fallback;
    } catch (_) {
      return fallback;
    }
  }

  String _extractErrorMessage(String responseBody) {
    try {
      final body = _safeParseJson(responseBody, {});
      final detail = body['detail'] ?? body['error'];
      if (detail != null) {
        return detail.toString();
      }
    } catch (_) {}
    return 'Request failed';
  }

  Future<void> _saveRecentCourse({
    required String uid,
    required String courseId,
  }) async {
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'Recent_Course': {
        'course_id': courseId,
        'source_doc_id': widget.docId,
        'course_title': _value(
          'course_title',
          fallback: _value('title', fallback: 'Untitled course'),
        ),
        'course_instructor': _value(
          'course_instructor',
          fallback: 'Unknown instructor',
        ),
        'course_description': _value('course_description', fallback: ''),
        'course_details': _list('course_details'),
        'starter_questions': _list('starter_questions'),
        'extracted_at': _value('extracted_at'),
        'saved_at': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true));
  }

  Future<void> _incrementCourseVisitors() async {
    await FirebaseFirestore.instance
        .collection('courses')
        .doc(widget.docId)
        .set({
          'visitors_count': FieldValue.increment(1),
        }, SetOptions(merge: true));
  }

  Future<void> _onLearningStarted({required String userId}) async {
    // 1. Put course on Recent Course
    try {
      await _saveRecentCourse(uid: userId, courseId: _courseKey);
    } catch (e) {
      debugPrint('Error saving recent course: $e');
    }

    // 2. Start timer to calculate learning today
    try {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).startQuizSession();
    } catch (e) {
      debugPrint('Error starting quiz session timer: $e');
    }

    // 3. Increment visitors (from Start Quiz logic)
    try {
      await _incrementCourseVisitors();
    } catch (e) {
      debugPrint('Error incrementing visitors: $e');
    }
  }

  Future<void> _startSession() async {
    if (_startingSession) return;

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final userId = currentUser.uid;
    final courseId = _value('course_id', fallback: widget.docId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final sessionId = 'session_${userId}_$now';
    final quizId = 'quiz_${courseId}_$now';

    setState(() => _startingSession = true);

    try {
      // Unified background logic (Recent Course + Timer + Visitors)
      await _onLearningStarted(userId: userId);

      // Step 1: Call /session/start
      final startResponse = await http
          .post(
            Uri.parse('$_backendBaseUrl/session/start'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user_id': userId,
              'session_id': sessionId,
              'course_id': courseId,
              'quiz_id': quizId,
            }),
          )
          .timeout(_startSessionTimeout);

      if (!mounted) return;

      if (startResponse.statusCode != 200 && startResponse.statusCode != 201) {
        String details = 'Request failed (${startResponse.statusCode}).';
        details = _extractErrorMessage(startResponse.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start session: $details')),
        );
        return;
      }

      // Store session data from /start response
      _sessionData = {
        'user_id': userId,
        'session_id': sessionId,
        'course_id': courseId,
        'quiz_id': quizId,
      };

      try {
        final startData = _safeParseJson(startResponse.body, {});
        _sessionData!.addAll(startData);
      } catch (_) {
        // Continue even if parsing fails
      }

      // Step 2: Wait for /session/next to return first question.
      try {
        final questionData = await _questionService.fetchNextQuestionWithRetry(
          userId: userId,
          sessionId: sessionId,
          documentId: courseId,
          quizId: quizId,
        );

        if (!mounted) return;

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => QuizScreen(
              sessionData: _sessionData!,
              questionData: questionData,
            ),
          ),
        );
      } on SessionQuestionTimeoutException catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error loading question: $e')));
      }
    } on TimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not reach backend at $_backendBaseUrl. Check server and phone network.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not start session: $e')));
    } finally {
      if (mounted) {
        setState(() => _startingSession = false);
      }
    }
  }

  void _openSummarySheet({required bool forceRegenerate}) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final userId = currentUser.uid;
    final courseId = _courseKey;

    // Unified background logic (Recent Course + Timer + Visitors)
    await _onLearningStarted(userId: userId);

    final cachedSummary = _summaryService.getCachedSummary(courseId);

    if (cachedSummary != null && !forceRegenerate) {
      setState(() => _summaryButtonState = _SummaryButtonState.loaded);
    } else {
      setState(() => _summaryButtonState = _SummaryButtonState.loading);
    }

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return CourseSummaryBottomSheet(
          courseId: courseId,
          userId: userId,
          initialSummary: cachedSummary,
          forceRegenerate: forceRegenerate,
          onLoaded: () {
            if (mounted) {
              setState(() => _summaryButtonState = _SummaryButtonState.loaded);
            }
          },
          onError: () {
            if (mounted) {
              setState(() => _summaryButtonState = _SummaryButtonState.error);
            }
          },
        );
      },
    );
  }

  void _openFlashcardsScreen({required bool forceRegenerate}) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final userId = currentUser.uid;
    final courseId = _courseKey;

    // Unified background logic (Recent Course + Timer + Visitors)
    await _onLearningStarted(userId: userId);

    final cachedDeck = _flashcardService.getCachedDeck(courseId);

    setState(() {
      _flashcardButtonState = cachedDeck != null && !forceRegenerate
          ? _FlashcardButtonState.loaded
          : _FlashcardButtonState.loading;
    });

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) {
          return FlashcardsScreen(
            courseId: courseId,
            courseTitle: _value(
              'course_title',
              fallback: _value('title', fallback: 'Untitled course'),
            ),
            language: 'en',
            difficulty: 'medium',
            initialDeck: forceRegenerate ? null : cachedDeck,
            forceRegenerate: forceRegenerate,
          );
        },
      ),
    ).then((_) {
      if (mounted) {
        setState(() {
          _flashcardButtonState = _FlashcardButtonState.loaded;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final title = _value(
      'course_title',
      fallback: _value(
        'title',
        fallback: _value('name', fallback: 'Untitled course'),
      ),
    );
    final instructor = _value(
      'course_instructor',
      fallback: _value('instructor', fallback: 'Unknown instructor'),
    );
    final description = _value(
      'course_description',
      fallback: _value('description', fallback: 'No description available.'),
    );
    final extractedAt = _value('extracted_at');
    final details = _list('course_details');
    final safeDetails = details.isEmpty ? _list('details') : details;
    final starterQuestions = _list('starter_questions');

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        title: const Text(
          'Course Details',
          style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700),
        ),
        actions: [
          Builder(
            builder: (context) {
              final currentUser = FirebaseAuth.instance.currentUser;
              if (currentUser == null) {
                return IconButton(
                  tooltip: 'Favorite',
                  onPressed: null,
                  icon: const Icon(Icons.favorite_border, color: Colors.grey),
                );
              }

              return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _favoriteDocRef(currentUser.uid).snapshots(),
                builder: (context, snapshot) {
                  final isFavorite = snapshot.data?.exists == true;
                  return IconButton(
                    tooltip: 'Favorite',
                    onPressed: _favoriteBusy
                        ? null
                        : () => _toggleFavorite(isFavorite),
                    icon: _favoriteBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            isFavorite ? Icons.favorite : Icons.favorite_border,
                            color: isFavorite
                                ? Colors.redAccent
                                : Colors.black87,
                          ),
                  );
                },
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF141B34),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline,
                            size: 17,
                            color: appColors.primaryColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              instructor,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (extractedAt.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_outlined,
                              size: 16,
                              color: Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Extracted at: $extractedAt',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: Color(0xFF2E344A),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: 'Course Topics',
                  icon: Icons.menu_book_outlined,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      safeDetails.isEmpty
                          ? const Text(
                              'No topics available yet.',
                              style: TextStyle(color: Colors.grey),
                            )
                          : Column(
                              children: List.generate(safeDetails.length, (i) {
                                final topic = safeDetails[i].toString();
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.only(top: 4),
                                        width: 18,
                                        height: 18,
                                        decoration: BoxDecoration(
                                          color: appColors.primaryColorLight,
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            '${i + 1}',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.black87,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          topic,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            height: 1.4,
                                            color: Color(0xFF2E344A),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed:
                              _summaryButtonState == _SummaryButtonState.loading
                              ? null
                              : () => _openSummarySheet(
                                  forceRegenerate:
                                      _summaryButtonState ==
                                      _SummaryButtonState.error,
                                ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _summaryButtonColor,
                            side: BorderSide(
                              color: _summaryButtonColor,
                              width: 1.4,
                            ),
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon:
                              _summaryButtonState == _SummaryButtonState.loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.menu_book_outlined),
                          label: Text(_summaryButtonLabel),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed:
                              _flashcardButtonState ==
                                  _FlashcardButtonState.loading
                              ? null
                              : () => _openFlashcardsScreen(
                                  forceRegenerate:
                                      _flashcardButtonState ==
                                      _FlashcardButtonState.error,
                                ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _flashcardButtonColor,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon:
                              _flashcardButtonState ==
                                  _FlashcardButtonState.loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.style_rounded),
                          label: Text(_flashcardButtonLabel),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE8EAF2))),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _startingSession ? null : _startSession,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: appColors.primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: _startingSession
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded),
                  label: Text(_startingSession ? 'Starting...' : 'Start Quiz'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFF2D5BFF)),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF141B34),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
