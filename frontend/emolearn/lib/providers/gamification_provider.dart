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
        _state = PlayerStateModel.fromFirestore(doc.data()!);
      } else {
        // Initialize if not exists
        _initializePlayer(uid);
      }
      notifyListeners();
    });
  }

  Future<void> _initializePlayer(String uid) async {
    final newState = PlayerStateModel(userId: uid);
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

    final double newAccuracy = totalQuestions > 0
        ? correctCount / totalQuestions
        : 0.0;

    await _db.collection('player_states').doc(userId!).update({
      'xp_total': FieldValue.increment(xpEarned),
      'accuracy':
          newAccuracy, // Simple overwrite for latest session or average logic
    });
  }
}
