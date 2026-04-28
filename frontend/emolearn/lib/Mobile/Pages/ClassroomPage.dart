import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../globals.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

// 
// ClassroomService
// Handles connecting Google Classroom, saving the token,
// and fetching + storing the user's courses in Firestore.
// 
class ClassroomService {
  static const List<String> _scopes = [
    'email',
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  //  Connect Classroom & save everything to Firestore 
  static Future<ClassroomResult> connectAndFetch() async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        return ClassroomResult.error('Please sign in to your account first.');
      }
      String? accessToken;
      String? classroomEmail;

      if (kIsWeb) {
        // Web: use Firebase popup with scopes
        final GoogleAuthProvider provider = GoogleAuthProvider();
        for (final scope in _scopes) {
          provider.addScope(scope);
        }
        provider.setCustomParameters({'prompt': 'select_account'});

        final credential = await FirebaseAuth.instance.signInWithPopup(
          provider,
        );
        // On web we get the access token from the credential
        accessToken = credential.credential?.accessToken;
        classroomEmail = credential.user?.email;
      } else {
        // Android/iOS: use google_sign_in with scopes
        final GoogleSignIn googleSignIn = GoogleSignIn(scopes: _scopes);
        await googleSignIn.signOut(); // force account chooser

        final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
        if (googleUser == null) return ClassroomResult.cancelled();

        final auth = await googleUser.authentication;
        accessToken = auth.accessToken;
        classroomEmail = googleUser.email;
      }

      if (accessToken == null) {
        return ClassroomResult.error('Could not get access token.');
      }

      //  Fetch courses from Google Classroom API 
      final courses = await _fetchCourses(accessToken);

      //  Save token + courses to Firestore 
      final uid = currentUser.uid;
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'classroom': {
          'accessToken': accessToken,
          'email': classroomEmail,
          'connectedAt': FieldValue.serverTimestamp(),
          'courseCount': courses.length,
        },
      });

      // Save each course as a document in a subcollection
      // users/{uid}/courses/{courseId}
      final batch = FirebaseFirestore.instance.batch();
      for (final course in courses) {
        final ref = FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('courses')
            .doc(course['id'].toString());

        batch.set(ref, {
          'id': course['id'],
          'source': 'classroom',
          'name': course['name'] ?? '',
          'section': course['section'] ?? '',
          'description': course['descriptionHeading'] ?? '',
          'state': course['courseState'] ?? '',
          'alternateLink': course['alternateLink'] ?? '',
          'teacherGroupEmail': course['teacherGroupEmail'] ?? '',
          'enrollmentCode': course['enrollmentCode'] ?? '',
          'savedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();

      // Sync PDF materials for each course into:
      // users/{uid}/courses/{courseId}/materials/{materialId}
      for (final course in courses) {
        final courseId = (course['id'] ?? '').toString();
        if (courseId.isEmpty) continue;

        try {
          final materials = await _fetchCoursePdfMaterials(
            accessToken: accessToken,
            courseId: courseId,
          );
          await _saveCourseMaterials(
            uid: uid,
            courseId: courseId,
            materials: materials,
          );
        } catch (_) {
          // Keep course sync successful even if one course material sync fails.
        }
      }

      return ClassroomResult.success(courses);
    } catch (e) {
      return ClassroomResult.error(e.toString());
    }
  }

  //  Call Google Classroom API 
  static Future<List<Map<String, dynamic>>> _fetchCourses(
    String accessToken,
  ) async {
    final response = await http.get(
      Uri.parse(
        'https://classroom.googleapis.com/v1/courses?courseStates=ACTIVE',
      ),
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return List<Map<String, dynamic>>.from(data['courses'] ?? []);
    } else if (response.statusCode == 401) {
      throw Exception('Token expired or invalid. Please reconnect.');
    } else if (response.statusCode == 403) {
      throw Exception(
        'Google Classroom access denied. Make sure you use a school account and that Classroom API is enabled.',
      );
    } else {
      throw Exception('Failed to fetch courses: ${response.statusCode}');
    }
  }

  //  Check if user already connected Classroom 
  static Future<bool> isConnected() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();

    return doc.data()?['classroom'] != null;
  }

  //  Get saved courses from Firestore (no API call) 
  static Future<List<Map<String, dynamic>>> getSavedCourses() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('courses')
        .get();

    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  //  Disconnect Classroom 
  static Future<void> disconnect() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    // Remove token from user doc
    await FirebaseFirestore.instance.collection('users').doc(uid).update({
      'classroom': FieldValue.delete(),
    });

    // Delete only Classroom-synced courses so uploaded chat materials stay intact.
    final courses = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('courses')
      .where('source', isEqualTo: 'classroom')
        .get();

    final batch = FirebaseFirestore.instance.batch();
    for (final doc in courses.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }
}

// 
// Result wrapper
// 
class ClassroomResult {
  final bool success;
  final bool cancelled;
  final String? error;
  final List<Map<String, dynamic>> courses;

  ClassroomResult._({
    required this.success,
    required this.cancelled,
    this.error,
    this.courses = const [],
  });

  factory ClassroomResult.success(List<Map<String, dynamic>> courses) =>
      ClassroomResult._(success: true, cancelled: false, courses: courses);

  factory ClassroomResult.cancelled() =>
      ClassroomResult._(success: false, cancelled: true);

  factory ClassroomResult.error(String message) =>
      ClassroomResult._(success: false, cancelled: false, error: message);
}

// 
// ConnectClassroomButton widget
// Drop this anywhere in your app (Home screen, Settings, etc.)
// 
class ClassroomPage extends StatefulWidget {
  const ClassroomPage({super.key});

  @override
  State<ClassroomPage> createState() => _ClassroomPageState();
}

class _ClassroomPageState extends State<ClassroomPage> {
  bool _isLoading = false;
  bool _isConnected = false;
  int _courseCount = 0;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();

    final classroom = doc.data()?['classroom'];
    if (mounted) {
      setState(() {
        _isConnected = classroom != null;
        _courseCount = classroom?['courseCount'] ?? 0;
      });
    }
  }

  Future<void> _connect() async {
    if (FirebaseAuth.instance.currentUser == null) {
      _showErrorToast('Please sign in before connecting Classroom.');
      return;
    }
    setState(() => _isLoading = true);

    final result = await ClassroomService.connectAndFetch();

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.success) {
      setState(() {
        _isConnected = true;
        _courseCount = result.courses.length;
      });
      _showSuccessDialog(result.courses.length);
    } else if (!result.cancelled) {
      _showErrorToast(result.error ?? 'Unknown error');
    }
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF131929),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Disconnect Classroom?',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        content: Text(
          'This will remove your Classroom connection and all saved courses.',
          style: TextStyle(color: Colors.white.withOpacity(0.55), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.white.withOpacity(0.5)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Disconnect',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ClassroomService.disconnect();
      if (mounted) {
        setState(() {
          _isConnected = false;
          _courseCount = 0;
        });
      }
    }
  }

  void _showSuccessDialog(int count) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF131929),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.greenAccent.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_outline,
                color: Colors.greenAccent,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Classroom Connected!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Found $count active course${count != 1 ? 's' : ''}. Your data has been saved and is ready to use.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withOpacity(0.55),
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.greenAccent,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text(
                  'Continue',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showErrorToast(String message) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.only(top: 50, left: 20, right: 20),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isConnected) {
      //  Already connected state 
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.greenAccent.withOpacity(0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.greenAccent.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.greenAccent.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.school_outlined,
                color: Colors.greenAccent,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Google Classroom',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$_courseCount course${_courseCount != 1 ? 's' : ''} synced',
                    style: TextStyle(
                      color: Colors.greenAccent.withOpacity(0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // Refresh button
            IconButton(
              onPressed: _isLoading ? null : _connect,
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.greenAccent,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(
                      Icons.refresh,
                      color: Colors.greenAccent,
                      size: 20,
                    ),
              tooltip: 'Refresh courses',
            ),
            // Disconnect button
            IconButton(
              onPressed: _disconnect,
              icon: Icon(
                Icons.link_off,
                color: Colors.white.withOpacity(0.35),
                size: 20,
              ),
              tooltip: 'Disconnect',
            ),
          ],
        ),
      );
    }

    //  Not connected state 
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: _isLoading ? null : _connect,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF1A73E8),
          foregroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFF1A73E8).withOpacity(0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
        icon: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.school_outlined, size: 20),
        label: Text(
          _isLoading ? 'Connecting...' : 'Connect Google Classroom',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
