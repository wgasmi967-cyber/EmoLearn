import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/dashboard_models.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../themes/learning_pulse_theme.dart';
import '../Widgets/learning_pulse_shared_widgets.dart';

// ══════════════════════════════════════════════════════════════════════════
// HOME SCREEN — Main Learning Pulse Dashboard
// ══════════════════════════════════════════════════════════════════════════

class LPHomeScreen extends StatelessWidget {
  final VoidCallback? onViewStats;
  final VoidCallback? onViewBadges;
  final VoidCallback? onViewLeaderboard;

  const LPHomeScreen({
    super.key,
    this.onViewStats,
    this.onViewBadges,
    this.onViewLeaderboard,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DashboardProvider>();

    return Scaffold(
      backgroundColor: LPColors.paper,
      appBar: AppBar(
        title: const Text(
          'Learning Pulse',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: LPColors.ink,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.black12, height: 0.5),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: provider.refresh,
        child: _buildContent(provider, context),
      ),
    );
  }

  Widget _buildContent(DashboardProvider provider, BuildContext context) {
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
        _HeroCard(snapshot: snapshot, provider: provider),
        const SizedBox(height: 14),
        _XpLevelCard(xp: snapshot.xpProgress),
        const SizedBox(height: 14),
        _OverviewStats(player: snapshot.player),
        const SizedBox(height: 14),
        _StreakMeter(streak: snapshot.streak),
        const SizedBox(height: 14),
        _BadgesSection(badges: snapshot.badges, onViewAll: onViewBadges),
        const SizedBox(height: 14),
        _MiniLeaderboard(snapshot: snapshot, onViewAll: onViewLeaderboard),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// CARD COMPONENTS
// ══════════════════════════════════════════════════════════════════════════

class _HeroCard extends StatelessWidget {
  final DashboardSnapshot snapshot;
  final DashboardProvider provider;

  const _HeroCard({required this.snapshot, required this.provider});

  @override
  Widget build(BuildContext context) {
    final lastUpdated = provider.lastUpdatedAt;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [LPColors.greenDeep, LPColors.green2],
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
                  style: LPText.base(
                    size: 18,
                    w: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatNumber(snapshot.player.xpTotal)} total XP',
                  style: LPText.base(size: 12, color: const Color(0xFFD8EFD8)),
                ),
                const SizedBox(height: 4),
                Text(
                  lastUpdated == null
                      ? 'Waiting for update'
                      : 'Updated ${formatTime(lastUpdated)}',
                  style: LPText.base(size: 11, color: const Color(0xFFBED9C1)),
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
}

class _XpLevelCard extends StatelessWidget {
  final XpProgressModel xp;

  const _XpLevelCard({required this.xp});

  @override
  Widget build(BuildContext context) {
    final ratio = xp.xpNeededNext > 0
        ? (xp.xpCurrentLevel / xp.xpNeededNext).clamp(0.0, 1.0)
        : 1.0;

    return LPCard(
      title: 'XP Progress',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LPPill(text: 'Level ${xp.level}'),
              const SizedBox(width: 8),
              Text(
                '${xp.xpCurrentLevel}/${xp.xpNeededNext} XP',
                style: LPText.base(size: 12, color: Colors.black54),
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
              valueColor: const AlwaysStoppedAnimation(LPColors.greenAccent),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${xp.progressPercentage.toStringAsFixed(1)}% to next level',
            style: LPText.base(size: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _OverviewStats extends StatelessWidget {
  final PlayerStateModel player;

  const _OverviewStats({required this.player});

  @override
  Widget build(BuildContext context) {
    return LPCard(
      title: 'Activity Snapshot',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          _TinyMetric(
            'Study time',
            '${(player.totalStudyMinutes / 60).toStringAsFixed(1)}h',
            const Color(0xFF4A7B46),
          ),
          _TinyMetric(
            'Courses joined',
            '${player.joinedCoursesCount}',
            const Color(0xFF9A6A2F),
          ),
          _TinyMetric(
            'Courses done',
            '${player.completedCoursesCount}',
            const Color(0xFFB04A3E),
          ),
          _TinyMetric(
            'Docs uploaded',
            '${player.uploadedDocumentsCount}',
            const Color(0xFF295A87),
          ),
          _TinyMetric(
            'Perfect sessions',
            '${player.perfectSessions}',
            const Color(0xFF6F4AA5),
          ),
          _TinyMetric(
            'Best correct streak',
            '${player.consecutiveCorrect}',
            const Color(0xFF2D6C5A),
          ),
        ],
      ),
    );
  }
}

class _TinyMetric extends StatelessWidget {
  final String label, value;
  final Color accent;

  const _TinyMetric(this.label, this.value, this.accent);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: LPText.base(size: 11, color: Colors.black54)),
          const SizedBox(height: 3),
          Text(
            value,
            style: LPText.base(size: 18, w: FontWeight.w700, color: accent),
          ),
        ],
      ),
    );
  }
}

class _StreakMeter extends StatelessWidget {
  final StreakInfoModel streak;

  const _StreakMeter({required this.streak});

  @override
  Widget build(BuildContext context) {
    final active = streak.currentStreak.clamp(0, 7);
    return LPCard(
      title: 'Streak Momentum',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LPPill(text: '${streak.currentStreak} day current'),
              const SizedBox(width: 8),
              Text(
                'Longest: ${streak.longestStreak} days',
                style: LPText.base(size: 12, color: Colors.black54),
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
                    color: lit ? LPColors.greenAccent : const Color(0xFFE2E0D7),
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
            style: LPText.base(size: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}

class _BadgesSection extends StatelessWidget {
  final BadgeCollectionModel badges;
  final VoidCallback? onViewAll;

  const _BadgesSection({required this.badges, this.onViewAll});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 0, right: 0),
          child: LPSectionHead(
            title: 'Badges ${badges.unlockedCount}/${badges.totalCount}',
            action: 'View all',
            onAction: onViewAll,
          ),
        ),
        LPCard(
          title: '',
          padding: const EdgeInsets.all(8),
          child: badges.unlocked.isEmpty
              ? const Text(
                  'No badges earned yet.',
                  style: TextStyle(color: Colors.black54),
                )
              : GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: badges.unlocked.take(6).length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.88,
                  ),
                  itemBuilder: (_, index) {
                    final badge = badges.unlocked[index];
                    return Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7F1E7),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: LPColors.green2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            badge.icon,
                            style: const TextStyle(fontSize: 24),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            badge.name,
                            textAlign: TextAlign.center,
                            style: LPText.base(size: 10, w: FontWeight.w600),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MiniLeaderboard extends StatelessWidget {
  final DashboardSnapshot snapshot;
  final VoidCallback? onViewAll;

  const _MiniLeaderboard({required this.snapshot, this.onViewAll});

  @override
  Widget build(BuildContext context) {
    final top = snapshot.globalLeaderboard.entries.take(3).toList();
    final currentUserEntry = snapshot.globalLeaderboard.entries.where(
      (e) => e.userId == snapshot.player.userId,
    );
    final myRank = currentUserEntry.isEmpty
        ? null
        : currentUserEntry.first.rank;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LPSectionHead(
          title: 'Global Leaderboard',
          action: 'View all',
          onAction: onViewAll,
        ),
        LPCard(
          title: '',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (myRank != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: LPPill(
                    text: 'Your rank: #$myRank',
                    bgColor: LPColors.greenSoft,
                    textColor: LPColors.greenInk,
                  ),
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
                              style: LPText.mono(
                                size: 12,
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
                                valueColor: const AlwaysStoppedAnimation(
                                  LPColors.greenAccent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${formatNumber(entry.xpTotal)} XP',
                            style: LPText.mono(size: 11, color: Colors.black54),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
