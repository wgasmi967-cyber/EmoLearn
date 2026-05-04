import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;

import '../Component/AppThemeProvider.dart';
import 'QuizScreen.dart';
import 'package:emolearn/services/emotion_service.dart';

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
  bool _startingSession = false;
  bool _favoriteBusy = false;
  Map<String, dynamic>? _sessionData;
  StreamSubscription<String>? _emotionSub;

  String get _courseKey {
    final courseId = _value('course_id', fallback: '');
    if (courseId.isNotEmpty) return courseId;
    return widget.docId;
  }

  @override
  void dispose() {
    _emotionSub?.cancel();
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

  String get _backendBaseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      return 'http://10.208.194.116:8000';
    }
    return 'http://127.0.0.1:8000';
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
      // Step 1: Call /session/start
      final startResponse = await http.post(
        Uri.parse('$_backendBaseUrl/session/start'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': userId,
          'session_id': sessionId,
          'course_id': courseId,
          'quiz_id': quizId,
        }),
      );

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

      try {
        await _saveRecentCourse(uid: userId, courseId: courseId);
      } catch (_) {
        // Non-blocking: quiz flow should continue even if recent save fails.
      }

      try {
        await _incrementCourseVisitors();
      } catch (_) {
        // Non-blocking: quiz flow should continue even if visitors update fails.
      }

      // Step 2: Call /session/next to get first question
      final nextResponse = await http.get(
        Uri.parse(
          '$_backendBaseUrl/session/next?user_id=$userId&session_id=$sessionId&document_id=$courseId&quiz_id=$quizId',
        ),
        headers: {'Content-Type': 'application/json'},
      );

      if (!mounted) return;

      if (nextResponse.statusCode == 200) {
        try {
          final questionData = _safeParseJson(nextResponse.body, {});

          if (questionData.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Invalid question data received.')),
            );
            return;
          }

          // Navigate to quiz screen with question and session data
          if (mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => QuizScreen(
                  sessionData: _sessionData!,
                  questionData: questionData,
                ),
              ),
            );

            // Start the native Python emotion recording in background (non-blocking)
            // and subscribe to its stdout stream for logs.
            EmotionService.startRecording().then((started) {
              if (started) {
                _emotionSub = EmotionService.events.listen((line) {
                  debugPrint('EMOTION: $line');
                });
              } else {
                debugPrint('EmotionService failed to start');
              }
            });
          }
        } catch (e) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error parsing question: $e')));
        }
      } else {
        String details =
            'Failed to fetch first question (${nextResponse.statusCode}).';
        details = _extractErrorMessage(nextResponse.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading question: $details')),
        );
      }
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

  @override
  Widget build(BuildContext context) {
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final title = _value(
      'course_title',
      fallback: _value('title', fallback: 'Untitled course'),
    );
    final instructor = _value(
      'course_instructor',
      fallback: 'Unknown instructor',
    );
    final description = _value(
      'course_description',
      fallback: 'No description available.',
    );
    final extractedAt = _value('extracted_at');
    final details = _list('course_details');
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
                  child: details.isEmpty
                      ? const Text(
                          'No topics available yet.',
                          style: TextStyle(color: Colors.grey),
                        )
                      : Column(
                          children: List.generate(details.length, (i) {
                            final topic = details[i].toString();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: appColors.primaryColorLight,
                                      borderRadius: BorderRadius.circular(999),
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
