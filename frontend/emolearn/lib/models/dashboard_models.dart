class PlayerStateModel {
  final String userId;
  final int xpTotal;
  final int level;
  final int xpCurrentLevel;
  final int xpNeededNext;
  final int currentStreak;
  final int longestStreak;
  final String? lastLoginDate;
  final int totalStudyMinutes;
  final List<String> unlockedBadges;
  final int uploadedDocumentsCount;
  final int completedCoursesCount;
  final int joinedCoursesCount;
  final int consecutiveCorrect;
  final int perfectSessions;
  final int failedThenAcedCount;
  final int speedRoundsCompleted;
  final int monthlyXp;
  final String? monthlyXpResetAt;
  final Map<String, int> courseXp;

  const PlayerStateModel({
    required this.userId,
    required this.xpTotal,
    required this.level,
    required this.xpCurrentLevel,
    required this.xpNeededNext,
    required this.currentStreak,
    required this.longestStreak,
    required this.lastLoginDate,
    required this.totalStudyMinutes,
    required this.unlockedBadges,
    required this.uploadedDocumentsCount,
    required this.completedCoursesCount,
    required this.joinedCoursesCount,
    required this.consecutiveCorrect,
    required this.perfectSessions,
    required this.failedThenAcedCount,
    required this.speedRoundsCompleted,
    required this.monthlyXp,
    required this.monthlyXpResetAt,
    required this.courseXp,
  });

  factory PlayerStateModel.fromJson(Map<String, dynamic> json) {
    final rawCourseXp = json['course_xp'];
    final courseXp = <String, int>{};
    if (rawCourseXp is Map) {
      for (final entry in rawCourseXp.entries) {
        final value = entry.value;
        if (value is num) {
          courseXp[entry.key.toString()] = value.toInt();
        }
      }
    }

    return PlayerStateModel(
      userId: json['user_id']?.toString() ?? '',
      xpTotal: (json['xp_total'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      xpCurrentLevel: (json['xp_current_level'] as num?)?.toInt() ?? 0,
      xpNeededNext: (json['xp_needed_next'] as num?)?.toInt() ?? 0,
      currentStreak: (json['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
      lastLoginDate: json['last_login_date']?.toString(),
      totalStudyMinutes: (json['total_study_minutes'] as num?)?.toInt() ?? 0,
      unlockedBadges: (json['unlocked_badges'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      uploadedDocumentsCount:
          (json['uploaded_documents_count'] as num?)?.toInt() ?? 0,
      completedCoursesCount:
          (json['completed_courses_count'] as num?)?.toInt() ?? 0,
      joinedCoursesCount: (json['joined_courses_count'] as num?)?.toInt() ?? 0,
      consecutiveCorrect: (json['consecutive_correct'] as num?)?.toInt() ?? 0,
      perfectSessions: (json['perfect_sessions'] as num?)?.toInt() ?? 0,
      failedThenAcedCount:
          (json['failed_then_aced_count'] as num?)?.toInt() ?? 0,
      speedRoundsCompleted:
          (json['speed_rounds_completed'] as num?)?.toInt() ?? 0,
      monthlyXp: (json['monthly_xp'] as num?)?.toInt() ?? 0,
      monthlyXpResetAt: json['monthly_xp_reset_at']?.toString(),
      courseXp: courseXp,
    );
  }
}

class XpProgressModel {
  final int xpTotal;
  final int level;
  final int xpCurrentLevel;
  final int xpNeededNext;
  final double progressPercentage;

  const XpProgressModel({
    required this.xpTotal,
    required this.level,
    required this.xpCurrentLevel,
    required this.xpNeededNext,
    required this.progressPercentage,
  });

  factory XpProgressModel.fromJson(Map<String, dynamic> json) {
    return XpProgressModel(
      xpTotal: (json['xp_total'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      xpCurrentLevel: (json['xp_current_level'] as num?)?.toInt() ?? 0,
      xpNeededNext: (json['xp_needed_next'] as num?)?.toInt() ?? 0,
      progressPercentage:
          (json['progress_percentage'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class BadgeDefinitionModel {
  final String id;
  final String name;
  final String description;
  final String category;
  final String icon;

  const BadgeDefinitionModel({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.icon,
  });

  factory BadgeDefinitionModel.fromJson(Map<String, dynamic> json) {
    return BadgeDefinitionModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      icon: json['icon']?.toString() ?? '',
    );
  }
}

class BadgeCollectionModel {
  final List<BadgeDefinitionModel> unlocked;
  final List<BadgeDefinitionModel> locked;
  final int unlockedCount;
  final int totalCount;

  const BadgeCollectionModel({
    required this.unlocked,
    required this.locked,
    required this.unlockedCount,
    required this.totalCount,
  });

  factory BadgeCollectionModel.fromJson(Map<String, dynamic> json) {
    List<BadgeDefinitionModel> parseList(String key) {
      final raw = json[key];
      if (raw is! List) {
        return const [];
      }
      return raw
          .whereType<Map>()
          .map(
            (item) =>
                BadgeDefinitionModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    }

    return BadgeCollectionModel(
      unlocked: parseList('unlocked'),
      locked: parseList('locked'),
      unlockedCount: (json['unlocked_count'] as num?)?.toInt() ?? 0,
      totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class StreakInfoModel {
  final int currentStreak;
  final int longestStreak;
  final String? lastLoginDate;

  const StreakInfoModel({
    required this.currentStreak,
    required this.longestStreak,
    required this.lastLoginDate,
  });

  factory StreakInfoModel.fromJson(Map<String, dynamic> json) {
    return StreakInfoModel(
      currentStreak: (json['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longest_streak'] as num?)?.toInt() ?? 0,
      lastLoginDate: json['last_login_date']?.toString(),
    );
  }
}

class LeaderboardEntryModel {
  final int rank;
  final String userId;
  final int xpTotal;
  final int level;
  final String? displayName;

  const LeaderboardEntryModel({
    required this.rank,
    required this.userId,
    required this.xpTotal,
    required this.level,
    required this.displayName,
  });

  factory LeaderboardEntryModel.fromJson(Map<String, dynamic> json) {
    final userId = json['user_id']?.toString() ?? '';
    print(
      '[LEADERBOARD] 🔎 Parsing user doc: ${userId.isEmpty ? '(missing id)' : userId}',
    );
    print('[LEADERBOARD] 📄 Raw data: $json');

    if (!json.containsKey('xp_total')) {
      print(
        '[LEADERBOARD] ⚠️ Missing field "xp_total" for doc: ${userId.isEmpty ? '(missing id)' : userId} — defaulting to 0',
      );
    }
    if (!json.containsKey('display_name')) {
      print(
        '[LEADERBOARD] ⚠️ Missing field "display_name" for doc: ${userId.isEmpty ? '(missing id)' : userId} — using fallback name',
      );
    }

    final model = LeaderboardEntryModel(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      userId: userId,
      xpTotal: (json['xp_total'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      displayName: json['display_name']?.toString(),
    );

    print(
      '[LEADERBOARD] ✅ Parsed user: name=${model.displayName ?? 'Unknown'}, xp=${model.xpTotal}, rank=${model.rank}',
    );
    return model;
  }
}

class LeaderboardModel {
  final List<LeaderboardEntryModel> entries;
  final int totalPlayers;

  const LeaderboardModel({required this.entries, required this.totalPlayers});

  factory LeaderboardModel.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'];
    final entries = rawEntries is List
        ? rawEntries
              .whereType<Map>()
              .map(
                (item) => LeaderboardEntryModel.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList()
        : const <LeaderboardEntryModel>[];

    final sortedEntries = [...entries]
      ..sort((a, b) => a.rank.compareTo(b.rank));
    print('[LEADERBOARD] 🔢 Sorting ${sortedEntries.length} users by XP...');
    if (sortedEntries.isNotEmpty) {
      print(
        '[LEADERBOARD] 🏆 Rank 1: ${sortedEntries[0].displayName ?? sortedEntries[0].userId} — ${sortedEntries[0].xpTotal} XP',
      );
    }
    if (sortedEntries.length > 1) {
      print(
        '[LEADERBOARD] 🥈 Rank 2: ${sortedEntries[1].displayName ?? sortedEntries[1].userId} — ${sortedEntries[1].xpTotal} XP',
      );
    }
    if (sortedEntries.length > 2) {
      print(
        '[LEADERBOARD] 🥉 Rank 3: ${sortedEntries[2].displayName ?? sortedEntries[2].userId} — ${sortedEntries[2].xpTotal} XP',
      );
    }

    return LeaderboardModel(
      entries: entries,
      totalPlayers: (json['total_players'] as num?)?.toInt() ?? entries.length,
    );
  }
}

class AffectHealthModel {
  final String status;
  final String? model;

  const AffectHealthModel({required this.status, required this.model});

  factory AffectHealthModel.fromJson(Map<String, dynamic> json) {
    return AffectHealthModel(
      status: json['status']?.toString() ?? 'unknown',
      model: json['model']?.toString(),
    );
  }
}

class DashboardSnapshot {
  final PlayerStateModel player;
  final XpProgressModel xpProgress;
  final BadgeCollectionModel badges;
  final StreakInfoModel streak;
  final LeaderboardModel globalLeaderboard;
  final LeaderboardModel monthlyLeaderboard;
  final AffectHealthModel affectHealth;

  const DashboardSnapshot({
    required this.player,
    required this.xpProgress,
    required this.badges,
    required this.streak,
    required this.globalLeaderboard,
    required this.monthlyLeaderboard,
    required this.affectHealth,
  });
}
