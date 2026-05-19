import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/player_state_model.dart';

class GamificationProvider with ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  PlayerStateModel? _state;
  DateTime? _quizStartTime;

  PlayerStateModel? get state => _state;
  String? get userId => _auth.currentUser?.uid;

  GamificationProvider() {
    _init();
  }

  void _init() {
    _auth.authStateChanges().listen((user) {
      if (user != null) {
        _listenToPlayerState(user.uid);
      } else {
        _state = null;
        notifyListeners();
      }
    });
  }

  void _listenToPlayerState(String uid) {
    _db.collection('player_states').doc(uid).snapshots().listen((doc) {
      if (doc.exists) {
        final data = doc.data()!;
        _state = PlayerStateModel.fromFirestore(data);
        _handleDailyActivity(uid, data);
      } else {
        _initializePlayer(uid);
      }
      notifyListeners();
    });
  }

  Future<void> _handleDailyActivity(
    String uid,
    Map<String, dynamic> data,
  ) async {
    final now = DateTime.now();
    final todayStr = "${now.year}-${now.month}-${now.day}";
    final lastActiveStr = data['last_active_date'] as String?;

    if (lastActiveStr == todayStr) return;

    final updates = <String, dynamic>{
      'last_active_date': todayStr,
      'total_study_minutes': 0,
    };

    if (lastActiveStr != null) {
      final lastActive = _parseDate(lastActiveStr);
      final yesterday = DateTime(now.year, now.month, now.day - 1);

      if (lastActive == yesterday) {
        updates['current_streak'] = FieldValue.increment(1);
        updates['xp_total'] = FieldValue.increment(50);
      } else if (lastActive.isBefore(yesterday)) {
        updates['current_streak'] = 0;
      }
    } else {
      updates['current_streak'] = 1;
      updates['xp_total'] = FieldValue.increment(50);
    }

    await _db.collection('player_states').doc(uid).update(updates);
  }

  DateTime _parseDate(String dateStr) {
    try {
      final parts = dateStr.split('-');
      return DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
    } catch (_) {
      return DateTime.now().subtract(const Duration(days: 2));
    }
  }

  Future<void> _initializePlayer(String uid) async {
    final now = DateTime.now();
    final todayStr = "${now.year}-${now.month}-${now.day}";
    final newState = PlayerStateModel(
      userId: uid,
      lastActiveDate: todayStr,
      currentStreak: 1,
      xpTotal: 50,
    );
    await _db.collection('player_states').doc(uid).set(newState.toMap());
  }

  // ── Session Time Tracking ──

  void startQuizSession() {
    _quizStartTime = DateTime.now();
  }

  Future<void> stopQuizSession() async {
    if (_quizStartTime == null || userId == null) return;

    final duration = DateTime.now().difference(_quizStartTime!);
    final minutes = duration.inMinutes;

    if (minutes > 0) {
      await _db.collection('player_states').doc(userId!).update({
        'total_study_minutes': FieldValue.increment(minutes),
      });
    }
    _quizStartTime = null;
  }

  // ── XP and Accuracy Updates ──

  Future<void> updatePostQuizStats({
    required int correctCount,
    required int totalQuestions,
    required int xpEarned,
  }) async {
    if (userId == null) return;

    await _db.collection('player_states').doc(userId!).update({
      'xp_total': FieldValue.increment(xpEarned),
      'total_questions_answered': FieldValue.increment(totalQuestions),
      'total_correct_answers': FieldValue.increment(correctCount),
    });
  }
}
