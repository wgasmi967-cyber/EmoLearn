import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/dashboard_models.dart';
import 'backend_config.dart';

class DashboardApiException implements Exception {
  final String message;
  const DashboardApiException(this.message);

  @override
  String toString() => message;
}

class DashboardApiService {
  DashboardApiService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  Uri _uri(String path, [Map<String, dynamic>? queryParameters]) {
    return Uri.parse('${BackendConfig.baseUrl}$path').replace(
      queryParameters: queryParameters?.map(
        (key, value) => MapEntry(key, value.toString()),
      ),
    );
  }

  Future<Map<String, dynamic>> _getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    print('[LEADERBOARD] 📡 Calling dashboard API endpoint: $path');
    print('[LEADERBOARD] 🔍 Query params: ${queryParameters ?? const {}}');
    final response = await _client.get(
      _uri(path, queryParameters),
      headers: const {'Accept': 'application/json'},
    );

    print(
      '[LEADERBOARD] 📦 Raw response size: ${response.bodyBytes.length} bytes',
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      print('[LEADERBOARD] ❌ HTTP ${response.statusCode} for $path');
      throw DashboardApiException(
        'Request failed (${response.statusCode}) for $path: ${response.body}',
      );
    }

    print('[LEADERBOARD] ✅ HTTP ${response.statusCode} for $path');

    final dynamic decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw DashboardApiException('Unexpected response shape for $path');
    }
    return decoded;
  }

  Future<PlayerStateModel> fetchPlayerState(String userId) async {
    final json = await _getJson('/gamification/player/$userId');
    return PlayerStateModel.fromJson(json);
  }

  Future<XpProgressModel> fetchXpProgress(String userId) async {
    final json = await _getJson('/gamification/player/$userId/xp');
    return XpProgressModel.fromJson(json);
  }

  Future<BadgeCollectionModel> fetchPlayerBadges(String userId) async {
    final json = await _getJson('/gamification/player/$userId/badges');
    return BadgeCollectionModel.fromJson(json);
  }

  Future<StreakInfoModel> fetchStreakInfo(String userId) async {
    final json = await _getJson('/gamification/player/$userId/streak');
    return StreakInfoModel.fromJson(json);
  }

  Future<LeaderboardModel> fetchGlobalLeaderboard({int limit = 20}) async {
    final json = await _getJson(
      '/gamification/leaderboard/global',
      queryParameters: {'limit': limit},
    );
    return LeaderboardModel.fromJson(json);
  }

  Future<LeaderboardModel> fetchMonthlyLeaderboard({int limit = 20}) async {
    final json = await _getJson(
      '/gamification/leaderboard/monthly',
      queryParameters: {'limit': limit},
    );
    return LeaderboardModel.fromJson(json);
  }

  Future<AffectHealthModel> fetchAffectHealth() async {
    final json = await _getJson('/affect/health');
    return AffectHealthModel.fromJson(json);
  }

  Future<DashboardSnapshot> fetchDashboardSnapshot(
    String userId, {
    int leaderboardLimit = 20,
  }) async {
    final stopwatch = Stopwatch()..start();
    print('[LEADERBOARD] 📡 Fetching dashboard snapshot — userId: $userId');
    final result = await Future.wait<dynamic>([
      fetchPlayerState(userId),
      fetchXpProgress(userId),
      fetchPlayerBadges(userId),
      fetchStreakInfo(userId),
      fetchGlobalLeaderboard(limit: leaderboardLimit),
      fetchMonthlyLeaderboard(limit: leaderboardLimit),
      fetchAffectHealth(),
    ]);

    return DashboardSnapshot(
      player: result[0] as PlayerStateModel,
      xpProgress: result[1] as XpProgressModel,
      badges: result[2] as BadgeCollectionModel,
      streak: result[3] as StreakInfoModel,
      globalLeaderboard: result[4] as LeaderboardModel,
      monthlyLeaderboard: result[5] as LeaderboardModel,
      affectHealth: result[6] as AffectHealthModel,
    );

    // Unreachable cleanup/logging removed; snapshot is returned above.
  }
}
