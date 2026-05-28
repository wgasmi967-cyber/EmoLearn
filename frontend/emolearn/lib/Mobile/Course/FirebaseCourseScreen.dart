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
import 'package:emolearn/Mobile/Component/generation_loading_screen.dart';
import 'package:emolearn/services/emotion_service.dart';
import 'package:emolearn/services/session_question_service.dart';
import 'package:emolearn/services/backend_config.dart';
import 'package:emolearn/services/my_learning_service.dart';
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
  static const Duration _quizGenerationTimeout = Duration(minutes: 2);
  static const Duration _summaryGenerationTimeout = Duration(minutes: 1);
  static const Duration _flashcardGenerationTimeout = Duration(minutes: 2);
  static const Duration _firestoreBestEffortTimeout = Duration(seconds: 3);

  bool _startingSession = false;
  bool _favoriteBusy = false;
  _SummaryButtonState _summaryButtonState = _SummaryButtonState.idle;
  _FlashcardButtonState _flashcardButtonState = _FlashcardButtonState.idle;
  Map<String, dynamic>? _sessionData;
  Future<List<dynamic>>? _topicsFuture;
  final SessionQuestionService _questionService = SessionQuestionService();
  final CourseFlashcardService _flashcardService =
      CourseFlashcardService.instance;
  final CourseSummaryService _summaryService = CourseSummaryService.instance;

  String get _courseKey {
    final courseId = _value('course_id', fallback: '');
    if (courseId.isNotEmpty) return courseId;
    return widget.docId;
  }

  List<dynamic> get _courseDetails {
    final details = _list('course_details');
    if (details.isNotEmpty) return details;
    return _list('details');
  }

  Map<String, dynamic> get _trackingCourseData {
    return {
      'course_title': _value(
        'course_title',
        fallback: _value('title', fallback: 'Untitled course'),
      ),
      'course_category': _value(
        'course_category',
        fallback: _value('category'),
      ),
      'course_thumbnail': _value(
        'course_thumbnail',
        fallback: _value('thumbnail', fallback: _value('image_url')),
      ),
      'source_doc_id': widget.docId,
    };
  }

  @override
  void initState() {
    super.initState();
    _topicsFuture = _loadCourseTopics();
    unawaited(_incrementCourseVisitors().catchError((e) {
      debugPrint('Error incrementing visitors: $e');
    }));
  }

  @override
  void didUpdateWidget(covariant FirebaseCourseDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.docId != widget.docId ||
        oldWidget.courseData != widget.courseData) {
      _topicsFuture = _loadCourseTopics();
    }
  }

  Future<List<dynamic>> _loadCourseTopics() async {
    final localTopics = _list('course_details');
    if (localTopics.isNotEmpty) return localTopics;

    final sourceDocId = _value('source_doc_id', fallback: widget.docId);
    if (sourceDocId.isEmpty) return const [];

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .doc(sourceDocId)
          .get()
          .timeout(_firestoreBestEffortTimeout);
      final data = snapshot.data();
      if (data == null) return const [];

      final topics = data['course_details'];
      if (topics is List && topics.isNotEmpty) return topics;

      final fallbackTopics = data['details'];
      if (fallbackTopics is List && fallbackTopics.isNotEmpty) {
        return fallbackTopics;
      }
    } catch (e) {
      debugPrint('Error loading recent course topics: $e');
    }

    return const [];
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
          'course_details': _courseDetails,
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
        'course_details': _courseDetails,
        'starter_questions': _list('starter_questions'),
        'extracted_at': _value('extracted_at'),
        'saved_at': FieldValue.serverTimestamp(),
      },
    }, SetOptions(merge: true)).timeout(_firestoreBestEffortTimeout);
  }

  Future<void> _incrementCourseVisitors() async {
    await FirebaseFirestore.instance
        .collection('courses')
        .doc(widget.docId)
        .set({
          'visitors_count': FieldValue.increment(1),
        }, SetOptions(merge: true))
        .timeout(_firestoreBestEffortTimeout);
  }

  Future<void> _incrementCourseLearnersOnce({required String userId}) async {
    final learnerRef = FirebaseFirestore.instance
        .collection('courses')
        .doc(widget.docId)
        .collection('learners')
        .doc(userId);

    await FirebaseFirestore.instance
        .runTransaction((transaction) async {
          final snapshot = await transaction.get(learnerRef);
          if (snapshot.exists) return;
          transaction.set(learnerRef, {'started_at': FieldValue.serverTimestamp()});
          transaction.set(
            FirebaseFirestore.instance.collection('courses').doc(widget.docId),
            {'learners_count': FieldValue.increment(1)},
            SetOptions(merge: true),
          );
        })
        .timeout(_firestoreBestEffortTimeout);
  }

  Future<void> _onLearningStarted({required String userId}) async {
    unawaited(
      _saveRecentCourse(uid: userId, courseId: _courseKey).catchError((e) {
        debugPrint('Error saving recent course: $e');
      }),
    );

    try {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).startQuizSession();
    } catch (e) {
      debugPrint('Error starting quiz session timer: $e');
    }

    unawaited(
      _incrementCourseLearnersOnce(userId: userId).catchError((e) {
        debugPrint('Error incrementing learners: $e');
      }),
    );
  }

  Future<void> _trackCourseIfPossible({
    required String userId,
    required String module,
  }) async {
    try {
      await MyLearningService.instance.ensureCourseTracked(
        userId: userId,
        courseId: _courseKey,
        courseData: _trackingCourseData,
      ).timeout(_firestoreBestEffortTimeout);
      await MyLearningService.instance.markModuleStarted(
        userId: userId,
        courseId: _courseKey,
        module: module,
        courseData: _trackingCourseData,
      ).timeout(_firestoreBestEffortTimeout);
    } catch (e) {
      debugPrint('Error tracking course in MyLearning: $e');
    }
  }

  void _startBackgroundTracking({required String userId, required String module}) {
    unawaited(
      _onLearningStarted(userId: userId).catchError((e) {
        debugPrint('Error starting background learning updates: $e');
      }),
    );
    unawaited(
      _trackCourseIfPossible(userId: userId, module: module).catchError((e) {
        debugPrint('Error starting background course tracking: $e');
      }),
    );
  }

  Future<_QuizStartResult> _startCourseQuiz() async {
    if (_startingSession) {
      throw Exception('Quiz session is already starting.');
    }

    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      throw Exception('Please sign in first.');
    }

    final userId = currentUser.uid;
    final courseId = _value('course_id', fallback: widget.docId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final sessionId = 'session_${userId}_$now';
    final quizId = 'quiz_${courseId}_$now';

    _startingSession = true;

    try {
      _startBackgroundTracking(userId: userId, module: 'quiz');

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
              'course_title': _trackingCourseData['course_title'],
              'course_description': _value('course_description', fallback: ''),
              'course_details': _courseDetails,
            }),
          )
          .timeout(_startSessionTimeout);

      if (startResponse.statusCode != 200 && startResponse.statusCode != 201) {
        String details = 'Request failed (${startResponse.statusCode}).';
        details = _extractErrorMessage(startResponse.body);
        throw Exception('Could not start session: $details');
      }

      _sessionData = {
        'user_id': userId,
        'session_id': sessionId,
        'course_id': courseId,
        'quiz_id': quizId,
        'my_learning_course_id': _courseKey,
        'my_learning_course_data': _trackingCourseData,
      };

      try {
        final startData = _safeParseJson(startResponse.body, {});
        _sessionData!.addAll(startData);
      } catch (_) {
        // Continue even if parsing fails
      }

      final questionData = await _questionService.fetchNextQuestionWithRetry(
        userId: userId,
        sessionId: sessionId,
        documentId: courseId,
        quizId: quizId,
      );

      return _QuizStartResult(
        sessionData: _sessionData!,
        questionData: questionData,
      );
    } on TimeoutException {
      throw Exception(
        'Could not reach backend at $_backendBaseUrl. Check server and phone network.',
      );
    } finally {
      _startingSession = false;
    }
  }

  Future<void> _startQuizWithLoading() async {
    final result = await Navigator.of(context).push<_QuizStartResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenerationLoadingScreen<_QuizStartResult>(
          title: 'Creating your quiz... 🧠',
          messages: const [
            'Preparing your course...',
            'Crafting questions...',
            'Almost ready!',
          ],
          task: _startCourseQuiz,
          timeout: _quizGenerationTimeout,
          cancelMessage: 'Are you sure? Generation will be cancelled.',
        ),
      ),
    );

    if (!mounted || result == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          sessionData: result.sessionData,
          questionData: result.questionData,
        ),
      ),
    );
  }

  Future<void> _openSummarySheet({required bool forceRegenerate}) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final userId = currentUser.uid;
    final courseId = _courseKey;

    _startBackgroundTracking(userId: userId, module: 'summary');

    final cachedSummary = _summaryService.getCachedSummary(courseId);
    if (mounted) {
      setState(() {
        _summaryButtonState = cachedSummary != null && !forceRegenerate
            ? _SummaryButtonState.loaded
            : _SummaryButtonState.loading;
      });
    }

    if (!mounted) return;

    if (cachedSummary != null && !forceRegenerate) {
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) {
          return CourseSummaryBottomSheet(
            courseId: courseId,
            userId: userId,
            myLearningCourseId: _courseKey,
            myLearningCourseData: _trackingCourseData,
            initialSummary: cachedSummary,
            forceRegenerate: false,
            onLoaded: () {
              if (mounted) {
                setState(
                  () => _summaryButtonState = _SummaryButtonState.loaded,
                );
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
      return;
    }

    final summary = await Navigator.of(context).push<CourseSummaryData>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenerationLoadingScreen<CourseSummaryData>(
          title: 'Creating your summary... 📋',
          messages: const [
            'Reading course content...',
            'Extracting key points...',
            'Almost ready!',
          ],
          task: () => _summaryService.fetchSummary(
            courseId: courseId,
            userId: userId,
            language: 'en',
            forceRegenerate: forceRegenerate,
          ),
          timeout: _summaryGenerationTimeout,
          cancelMessage: 'Are you sure? Generation will be cancelled.',
        ),
      ),
    );

    if (!mounted) return;
    if (summary == null) {
      setState(() => _summaryButtonState = _SummaryButtonState.idle);
      return;
    }

    if (mounted) {
      setState(() => _summaryButtonState = _SummaryButtonState.loaded);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return CourseSummaryBottomSheet(
          courseId: courseId,
          userId: userId,
          myLearningCourseId: _courseKey,
          myLearningCourseData: _trackingCourseData,
          initialSummary: summary,
          forceRegenerate: false,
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

  Future<void> _openFlashcardsScreen({required bool forceRegenerate}) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final userId = currentUser.uid;
    final courseId = _courseKey;

    _startBackgroundTracking(userId: userId, module: 'flashcards');

    final cachedDeck = _flashcardService.getCachedDeck(courseId);
    if (mounted) {
      setState(() {
        _flashcardButtonState = cachedDeck != null && !forceRegenerate
            ? _FlashcardButtonState.loaded
            : _FlashcardButtonState.loading;
      });
    }

    if (!mounted) return;

    if (cachedDeck != null && !forceRegenerate) {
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
              initialDeck: cachedDeck,
              forceRegenerate: false,
              myLearningCourseId: _courseKey,
              myLearningCourseData: _trackingCourseData,
            );
          },
        ),
      ).then((_) {
        if (mounted) {
          setState(() => _flashcardButtonState = _FlashcardButtonState.loaded);
        }
      });
      return;
    }

    final deck = await Navigator.of(context).push<FlashcardDeckData>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => GenerationLoadingScreen<FlashcardDeckData>(
          title: 'Creating your flashcards... 🃏',
          messages: const [
            'Scanning course content...',
            'Building cards...',
            'Almost ready!',
          ],
          task: () => _flashcardService.fetchFlashcards(
            courseId: courseId,
            userId: userId,
            language: 'en',
            difficulty: 'medium',
            forceRegenerate: forceRegenerate,
          ),
          timeout: _flashcardGenerationTimeout,
          cancelMessage: 'Are you sure? Generation will be cancelled.',
        ),
      ),
    );

    if (!mounted) return;
    if (deck == null) {
      setState(() => _flashcardButtonState = _FlashcardButtonState.idle);
      return;
    }

    if (mounted) {
      setState(() => _flashcardButtonState = _FlashcardButtonState.loaded);
    }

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
            initialDeck: deck,
            forceRegenerate: false,
            myLearningCourseId: _courseKey,
            myLearningCourseData: _trackingCourseData,
          );
        },
      ),
    ).then((_) {
      if (mounted) {
        setState(() => _flashcardButtonState = _FlashcardButtonState.loaded);
      }
    });
  }

  void _showExploreActions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        void runAfterDismiss(Future<void> Function() action) {
          Navigator.of(context).pop();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(action());
          });
        }

        return _ExploreActionSheet(
          onQuiz: () {
            runAfterDismiss(_startQuizWithLoading);
          },
          onFlashcards: () {
            runAfterDismiss(
              () => _openFlashcardsScreen(
                forceRegenerate:
                    _flashcardButtonState == _FlashcardButtonState.error,
              ),
            );
          },
          onSummary: () {
            runAfterDismiss(
              () => _openSummarySheet(
                forceRegenerate:
                    _summaryButtonState == _SummaryButtonState.error,
              ),
            );
          },
        );
      },
    );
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
                  iconColor: appColors.primaryColor,
                  child: FutureBuilder<List<dynamic>>(
                    future: _topicsFuture,
                    builder: (context, snapshot) {
                      final topics = snapshot.data ?? const [];

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              topics.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (topics.isEmpty)
                            const Text(
                              'No topics available yet.',
                              style: TextStyle(color: Colors.grey),
                            )
                          else
                            Column(
                              children: List.generate(topics.length, (i) {
                                final topic = topics[i].toString();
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
                            child: ElevatedButton(
                              onPressed: _showExploreActions,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: appColors.primaryColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                              child: const Text(
                                'Explore',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreActionSheet extends StatelessWidget {
  final VoidCallback onQuiz;
  final VoidCallback onFlashcards;
  final VoidCallback onSummary;

  const _ExploreActionSheet({
    required this.onQuiz,
    required this.onFlashcards,
    required this.onSummary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E1B2E),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Explore this course',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            _ExploreActionRow(
              icon: Icons.play_circle_fill_rounded,
              label: 'Quiz',
              color: Color(0xFF6C63FF),
              onTap: onQuiz,
            ),
            const SizedBox(height: 10),
            _ExploreActionRow(
              icon: Icons.style_rounded,
              label: 'Flashcards',
              color: Color(0xFF43E6C5),
              onTap: onFlashcards,
            ),
            const SizedBox(height: 10),
            _ExploreActionRow(
              icon: Icons.menu_book_rounded,
              label: 'Summary',
              color: Color(0xFFF59E0B),
              onTap: onSummary,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExploreActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ExploreActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: Colors.white.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }
}

class _QuizStartResult {
  final Map<String, dynamic> sessionData;
  final Map<String, dynamic> questionData;

  const _QuizStartResult({
    required this.sessionData,
    required this.questionData,
  });
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    this.iconColor = const Color(0xFF2D5BFF),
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
              Icon(icon, size: 18, color: iconColor),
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
