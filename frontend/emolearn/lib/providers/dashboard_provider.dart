import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/dashboard_models.dart';
import '../services/dashboard_api_service.dart';

class DashboardProvider extends ChangeNotifier {
  DashboardProvider({
    required this.userId,
    required DashboardApiService api,
    this.refreshInterval = const Duration(seconds: 30),
  }) : _api = api;

  final String userId;
  final DashboardApiService _api;
  final Duration refreshInterval;

  DashboardSnapshot? _snapshot;
  bool _isLoading = false;
  String? _error;
  DateTime? _lastUpdatedAt;
  Timer? _pollingTimer;
  bool _isDisposed = false;

  DashboardSnapshot? get snapshot => _snapshot;
  bool get isLoading => _isLoading;
  String? get error => _error;
  DateTime? get lastUpdatedAt => _lastUpdatedAt;

  Future<void> initialize() async {
    if (_isDisposed) return;
    print('[LEADERBOARD] 🚀 Provider initialized — userId: $userId');
    // Provide an immediate zero-initialized snapshot so UI can render optimistically.
    _snapshot = _emptySnapshot();
    print(
      '[LEADERBOARD] 📦 Loading mock data — count: ${_snapshot?.globalLeaderboard.entries.length ?? 0}',
    );
    print('[LEADERBOARD] 📌 State: initial → showing mock data');
    _isLoading = true;
    notifyListeners();

    // Load actual snapshot in background and keep polling.
    load();
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(refreshInterval, (_) {
      refresh();
    });
  }

  DashboardSnapshot _emptySnapshot() {
    // Sample badges to display in design mode. All shown as unlocked.
    final sampleBadges = List<BadgeDefinitionModel>.generate(
      8,
      (i) => BadgeDefinitionModel(
        id: 'badge_${i + 1}',
        name: 'Badge ${i + 1}',
        description: 'Awarded for milestone ${i + 1}',
        category: 'general',
        icon: '⭐',
      ),
    );

    // Sample leaderboard entries for design/preview purposes.
    final sampleLeaderboard = List<LeaderboardEntryModel>.generate(
      10,
      (i) => LeaderboardEntryModel(
        rank: i + 1,
        userId: 'user_${i + 1}',
        xpTotal: (10 - i) * 1250,
        level: (10 - i) % 10 + 1,
        displayName: 'Player ${i + 1}',
      ),
    );

    return DashboardSnapshot(
      player: PlayerStateModel(
        userId: userId,
        xpTotal: 0,
        level: 1,
        xpCurrentLevel: 0,
        xpNeededNext: 0,
        currentStreak: 0,
        longestStreak: 0,
        lastLoginDate: null,
        totalStudyMinutes: 0,
        totalQuestionsAnswered: 0,
        totalCorrectAnswers: 0,
        unlockedBadges: sampleBadges.map((b) => b.id).toList(),
        uploadedDocumentsCount: 0,
        completedCoursesCount: 0,
        joinedCoursesCount: 0,
        consecutiveCorrect: 0,
        perfectSessions: 0,
        failedThenAcedCount: 0,
        speedRoundsCompleted: 0,
        monthlyXp: 0,
        monthlyXpResetAt: null,
        courseXp: const {},
        coinBalance: 0,
        coinLifetimeEarned: 0,
        ownedEncouragementPackIds: const [
          "classic_coach",
          "focus_pulse",
          "streak_sparks",
          "calm_reset",
        ],
        activeEncouragementPackId: "classic_coach",
        ownedAvatarPresetIds: const ["boy1", "boy2", "girl1", "girl2"],
        extraHintCredits: 0,
      ),
      xpProgress: XpProgressModel(
        xpTotal: 0,
        level: 1,
        xpCurrentLevel: 0,
        xpNeededNext: 0,
        progressPercentage: 0.0,
      ),
      badges: BadgeCollectionModel(
        unlocked: sampleBadges,
        locked: const [],
        unlockedCount: sampleBadges.length,
        totalCount: sampleBadges.length,
      ),
      streak: StreakInfoModel(
        currentStreak: 0,
        longestStreak: 0,
        lastLoginDate: null,
      ),
      globalLeaderboard: LeaderboardModel(
        entries: sampleLeaderboard,
        totalPlayers: sampleLeaderboard.length,
      ),
      monthlyLeaderboard: LeaderboardModel(
        entries: sampleLeaderboard,
        totalPlayers: sampleLeaderboard.length,
      ),
      affectHealth: AffectHealthModel(status: 'unknown', model: null),
    );
  }

  Future<void> load() async {
    if (_isDisposed) return;
    final stopwatch = Stopwatch()..start();
    print('[LEADERBOARD] 🔄 Starting Firebase fetch...');
    print(
      '[LEADERBOARD] 📡 Calling dashboard API snapshot for userId: $userId',
    );
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _snapshot = await _api.fetchDashboardSnapshot(userId);
      _lastUpdatedAt = DateTime.now();
      _logSnapshotSummary(_snapshot!);
      print(
        '[LEADERBOARD] ⏱ Fetch duration: ${stopwatch.elapsedMilliseconds}ms',
      );
    } catch (e, stackTrace) {
      _error = e.toString();
      print('[LEADERBOARD] ❌ Fetch failed — error: $e');
      print('[LEADERBOARD] ❌ Stack trace: $stackTrace');
      print('[LEADERBOARD] 🔄 Falling back to mock data');
    } finally {
      stopwatch.stop();
      _isLoading = false;
      if (!_isDisposed) {
        notifyListeners();
      }
    }
  }

  Future<void> refresh() async {
    if (_isDisposed) return;
    final stopwatch = Stopwatch()..start();
    print('[LEADERBOARD] 🔄 Refresh requested — userId: $userId');
    try {
      final nextSnapshot = await _api.fetchDashboardSnapshot(userId);
      _snapshot = nextSnapshot;
      _lastUpdatedAt = DateTime.now();
      _error = null;
      _logSnapshotSummary(nextSnapshot);
      print(
        '[LEADERBOARD] ⏱ Fetch duration: ${stopwatch.elapsedMilliseconds}ms',
      );
      if (!_isDisposed) {
        notifyListeners();
      }
    } catch (e, stackTrace) {
      _error = e.toString();
      print('[LEADERBOARD] ❌ Fetch failed — error: $e');
      print('[LEADERBOARD] ❌ Stack trace: $stackTrace');
      print('[LEADERBOARD] 🔄 Falling back to mock data');
      if (!_isDisposed) {
        notifyListeners();
      }
    } finally {
      stopwatch.stop();
    }
  }

  void _logSnapshotSummary(DashboardSnapshot snapshot) {
    final leaderboard = [...snapshot.globalLeaderboard.entries]
      ..sort((a, b) => a.rank.compareTo(b.rank));
    print(
      '[LEADERBOARD] ✅ Fetch success — documents received: ${leaderboard.length}',
    );
    if (leaderboard.isEmpty) {
      print('[LEADERBOARD] ⚠️ Fetch returned 0 documents — showing mock data');
      return;
    }

    if (leaderboard.isNotEmpty) {
      print(
        '[LEADERBOARD] 🏆 Rank 1: ${leaderboard[0].displayName ?? leaderboard[0].userId} — ${leaderboard[0].xpTotal} XP',
      );
    }
    if (leaderboard.length > 1) {
      print(
        '[LEADERBOARD] 🥈 Rank 2: ${leaderboard[1].displayName ?? leaderboard[1].userId} — ${leaderboard[1].xpTotal} XP',
      );
    }
    if (leaderboard.length > 2) {
      print(
        '[LEADERBOARD] 🥉 Rank 3: ${leaderboard[2].displayName ?? leaderboard[2].userId} — ${leaderboard[2].xpTotal} XP',
      );
    }

    final currentUserEntry = leaderboard
        .where((entry) => entry.userId == userId)
        .toList();
    print(
      '[LEADERBOARD] 👤 Current user rank: ${currentUserEntry.isNotEmpty ? currentUserEntry.first.rank : -1}',
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    _pollingTimer?.cancel();
    super.dispose();
  }
}
