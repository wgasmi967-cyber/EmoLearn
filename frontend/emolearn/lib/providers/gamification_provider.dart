import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/player_state_model.dart';
import '../services/dashboard_api_service.dart';

class GamificationProvider with ChangeNotifier {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DashboardApiService _api = DashboardApiService();

  PlayerStateModel? _state;
  Future<void>? _stateRefreshFuture;
  DateTime? _quizStartTime;
  String? _quizSessionId;
  int _sessionCorrectCount = 0;
  int _currentStreak = 0;

  PlayerStateModel? get state => _state;
  String? get userId => _auth.currentUser?.uid;
  int get sessionCorrectCount => _sessionCorrectCount;
  int get currentStreak => _currentStreak;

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

  Future<void> refreshFromBackend() {
    final uid = userId;
    if (uid == null) return Future.value();
    if (_stateRefreshFuture != null) return _stateRefreshFuture!;

    _stateRefreshFuture = _refreshPlayerState(uid);
    return _stateRefreshFuture!;
  }

  Future<void> _refreshPlayerState(String uid) async {
    try {
      final backendState = await _api.fetchPlayerState(uid);
      _state = PlayerStateModel(
        userId: backendState.userId,
        xpTotal: backendState.xpTotal,
        currentStreak: backendState.currentStreak,
        totalStudyMinutes: backendState.totalStudyMinutes,
        lastActiveDate: backendState.lastLoginDate,
        totalQuestionsAnswered: backendState.totalQuestionsAnswered,
        totalCorrectAnswers: backendState.totalCorrectAnswers,
        coinBalance: backendState.coinBalance,
        coinLifetimeEarned: backendState.coinLifetimeEarned,
        ownedEncouragementPackIds: backendState.ownedEncouragementPackIds,
        activeEncouragementPackId: backendState.activeEncouragementPackId,
        ownedAvatarPresetIds: backendState.ownedAvatarPresetIds,
        extraHintCredits: backendState.extraHintCredits,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('GAMIFICATION: backend state refresh failed: $e');
    } finally {
      _stateRefreshFuture = null;
    }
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
      } else if (lastActive.isBefore(yesterday)) {
        updates['current_streak'] = 0;
      }
    } else {
      updates['current_streak'] = 1;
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
      xpTotal: 0,
    );
    await _db.collection('player_states').doc(uid).set(newState.toMap());
  }

  // ── Session & Gamification Logic ──

  void startQuizSession({String? sessionId}) {
    _quizStartTime = DateTime.now();
    _quizSessionId = sessionId;
    _sessionCorrectCount = 0;
    _currentStreak = 0;
    notifyListeners();
  }

  Future<void> awardCoins(int amount, String reason, String questionId) async {
    final uid = userId;
    if (uid == null) return;

    final eventId =
        "${_quizSessionId ?? _quizStartTime?.millisecondsSinceEpoch ?? 0}_${questionId}_$reason";
    await _api.awardCoins(
      userId: uid,
      amount: amount,
      reason: reason,
      eventId: eventId,
    );
  }

  void onAnswerSubmitted(bool isCorrect, String questionId) {
    awardCoins(2, 'any_answer', questionId);
    if (isCorrect) {
      _sessionCorrectCount++;
      _currentStreak++;
      awardCoins(5, 'correct_answer', questionId);
      if (_currentStreak > 0 && _currentStreak % 3 == 0) {
        awardCoins(5, 'streak_bonus', questionId);
      }
    } else {
      _currentStreak = 0;
    }
    notifyListeners();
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

    await awardCoins(10, 'session_completion', 'end');
    _quizStartTime = null;
    _quizSessionId = null;
    notifyListeners();
  }

  // ── XP and Accuracy Updates ──

  Future<void> updatePostQuizStats({
    required int correctCount,
    required int totalQuestions,
    required int xpEarned,
  }) async {
    // Backend gamification is the single source of truth for XP and accuracy.
    return;
  }
}
