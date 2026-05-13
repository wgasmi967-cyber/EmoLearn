import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/dashboard_models.dart';
import '../../providers/dashboard_provider.dart';
import '../../services/dashboard_api_service.dart';

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dashboard')),
        body: const Center(
          child: Text('You must be signed in to view dashboard.'),
        ),
      );
    }

    return ChangeNotifierProvider<DashboardProvider>(
      create: (_) =>
          DashboardProvider(userId: user.uid, api: DashboardApiService())
            ..initialize(),
      child: const _DashboardView(),
    );
  }
}

class _DashboardView extends StatelessWidget {
  const _DashboardView();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DashboardProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFFF3F1EA),
      appBar: AppBar(
        title: const Text(
          'Learning Pulse',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1F1D18),
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.black12, height: 0.5),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: provider.refresh,
        child: _buildBody(provider),
      ),
    );
  }

  Widget _buildBody(DashboardProvider provider) {
    if (provider.isLoading && provider.snapshot == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 180),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }

    if (provider.error != null && provider.snapshot == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 120),
          const Icon(
            Icons.wifi_off_rounded,
            size: 44,
            color: Color(0xFFC65D4B),
          ),
          const SizedBox(height: 10),
          const Text(
            'Could not load dashboard data',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            provider.error ?? 'Unknown error',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      );
    }

    final snapshot = provider.snapshot;
    if (snapshot == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 180),
          Center(child: Text('No dashboard data available yet.')),
        ],
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _header(snapshot: snapshot, provider: provider),
        const SizedBox(height: 14),
        _xpLevelCard(snapshot.xpProgress),
        const SizedBox(height: 14),
        _overviewStats(snapshot.player),
        const SizedBox(height: 14),
        _streakMeter(snapshot.streak),
        const SizedBox(height: 14),
        _badgesGrid(snapshot.badges),
        const SizedBox(height: 14),
        _leaderboardCard(
          title: 'Global Leaderboard',
          accent: const Color(0xFF4A7B46),
          leaderboard: snapshot.globalLeaderboard,
          userId: snapshot.player.userId,
        ),
        const SizedBox(height: 14),
        _leaderboardCard(
          title: 'Monthly Leaderboard',
          accent: const Color(0xFF9A6A2F),
          leaderboard: snapshot.monthlyLeaderboard,
          userId: snapshot.player.userId,
        ),
        const SizedBox(height: 14),
        _courseXpCard(snapshot.player.courseXp),
        const SizedBox(height: 14),
        _serviceStatusCard(snapshot.affectHealth),
      ],
    );
  }

  Widget _header({
    required DashboardSnapshot snapshot,
    required DashboardProvider provider,
  }) {
    final lastUpdated = provider.lastUpdatedAt;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF1E3923), Color(0xFF446D47)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.bolt_rounded, color: Color(0xFFFFE8A5), size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Level ${snapshot.player.level} learner',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_fmt(snapshot.player.xpTotal)} total XP',
                  style: const TextStyle(
                    color: Color(0xFFD8EFD8),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lastUpdated == null
                      ? 'Waiting for update'
                      : 'Updated ${_clock(lastUpdated)}',
                  style: const TextStyle(
                    color: Color(0xFFBED9C1),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (provider.isLoading)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation(Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  Widget _xpLevelCard(XpProgressModel xp) {
    final ratio = xp.xpNeededNext > 0
        ? (xp.xpCurrentLevel / xp.xpNeededNext).clamp(0.0, 1.0)
        : 1.0;
    return _card(
      title: 'XP Progress',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _pill('Level ${xp.level}'),
              const SizedBox(width: 8),
              Text(
                '${xp.xpCurrentLevel}/${xp.xpNeededNext} XP',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: const Color(0xFFDFDED7),
              valueColor: const AlwaysStoppedAnimation(Color(0xFF4A7B46)),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${xp.progressPercentage.toStringAsFixed(1)}% to next level',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _overviewStats(PlayerStateModel player) {
    return _card(
      title: 'Activity Snapshot',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _tinyMetric(
            'Study time',
            '${(player.totalStudyMinutes / 60).toStringAsFixed(1)}h',
            const Color(0xFF4A7B46),
          ),
          _tinyMetric(
            'Courses joined',
            '${player.joinedCoursesCount}',
            const Color(0xFF9A6A2F),
          ),
          _tinyMetric(
            'Courses done',
            '${player.completedCoursesCount}',
            const Color(0xFFB04A3E),
          ),
          _tinyMetric(
            'Docs uploaded',
            '${player.uploadedDocumentsCount}',
            const Color(0xFF295A87),
          ),
          _tinyMetric(
            'Perfect sessions',
            '${player.perfectSessions}',
            const Color(0xFF6F4AA5),
          ),
          _tinyMetric(
            'Best correct streak',
            '${player.consecutiveCorrect}',
            const Color(0xFF2D6C5A),
          ),
        ],
      ),
    );
  }

  Widget _streakMeter(StreakInfoModel streak) {
    final active = streak.currentStreak.clamp(0, 7);
    return _card(
      title: 'Streak Momentum',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _pill('${streak.currentStreak} day current'),
              const SizedBox(width: 8),
              Text(
                'Longest: ${streak.longestStreak} days',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: List.generate(7, (index) {
              final lit = index < active;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  height: 18,
                  decoration: BoxDecoration(
                    color: lit
                        ? const Color(0xFF4A7B46)
                        : const Color(0xFFE2E0D7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            streak.lastLoginDate == null
                ? 'Last login not yet recorded.'
                : 'Last login: ${streak.lastLoginDate}',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _badgesGrid(BadgeCollectionModel badges) {
    final allBadges = <BadgeDefinitionModel>[
      ...badges.unlocked,
      ...badges.locked,
    ];
    return _card(
      title: 'Badges ${badges.unlockedCount}/${badges.totalCount}',
      child: allBadges.isEmpty
          ? const Text(
              'No badges available.',
              style: TextStyle(color: Colors.black54),
            )
          : GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: allBadges.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.88,
              ),
              itemBuilder: (_, index) {
                final badge = allBadges[index];
                final unlocked = badges.unlocked.any((b) => b.id == badge.id);
                return Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: unlocked
                        ? const Color(0xFFE7F1E7)
                        : const Color(0xFFEEECE4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: unlocked
                          ? const Color(0xFF4A7B46)
                          : const Color(0xFFD7D4CA),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        badge.icon,
                        style: TextStyle(
                          fontSize: 24,
                          color: unlocked ? null : Colors.black45,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        badge.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: unlocked ? Colors.black87 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _leaderboardCard({
    required String title,
    required Color accent,
    required LeaderboardModel leaderboard,
    required String userId,
  }) {
    final top = leaderboard.entries.take(5).toList();
    final currentUserEntry = leaderboard.entries.where(
      (e) => e.userId == userId,
    );
    final myRank = currentUserEntry.isEmpty
        ? null
        : currentUserEntry.first.rank;

    return _card(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (myRank != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _pill('Your rank: #$myRank / ${leaderboard.totalPlayers}'),
            ),
          if (top.isEmpty)
            const Text(
              'No leaderboard data yet.',
              style: TextStyle(color: Colors.black54),
            )
          else
            Column(
              children: top.map((entry) {
                final widthFactor = top.first.xpTotal == 0
                    ? 0.0
                    : (entry.xpTotal / top.first.xpTotal).clamp(0.0, 1.0);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 30,
                        child: Text(
                          '#${entry.rank}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: widthFactor,
                            minHeight: 16,
                            backgroundColor: const Color(0xFFE5E2D8),
                            valueColor: AlwaysStoppedAnimation(accent),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${entry.xpTotal} XP',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _courseXpCard(Map<String, int> courseXp) {
    final entries = courseXp.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _card(
      title: 'Course XP Footprint',
      child: entries.isEmpty
          ? const Text(
              'No course-specific XP yet. Start a course session to populate this section.',
              style: TextStyle(color: Colors.black54),
            )
          : Column(
              children: entries.take(6).map((entry) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${entry.value} XP',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4A7B46),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _serviceStatusCard(AffectHealthModel affectHealth) {
    final ok = affectHealth.status.toLowerCase() == 'ok';
    return _card(
      title: 'Affect Service',
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: ok ? const Color(0xFF4A7B46) : const Color(0xFFB04A3E),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Status: ${affectHealth.status}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              affectHealth.model == null ? '' : 'Model: ${affectHealth.model}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: Colors.black45,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _pill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE5EEE3),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF29522E),
        ),
      ),
    );
  }

  Widget _tinyMetric(String label, String value, Color accent) {
    return Container(
      width: 150,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  static String _fmt(int value) {
    return value.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => ',',
    );
  }

  static String _clock(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }
}
