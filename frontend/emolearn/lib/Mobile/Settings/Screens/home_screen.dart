import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../../../themes/learning_pulse.dart';
import '../../../models/dashboard_models.dart';
import '../../../providers/dashboard_provider.dart';

class LearningPulseHomeScreen extends StatelessWidget {
  final VoidCallback? onViewStats;
  final VoidCallback? onViewBadges;
  final VoidCallback? onViewLeaderboard;

  const LearningPulseHomeScreen({
    super.key,
    this.onViewStats,
    this.onViewBadges,
    this.onViewLeaderboard,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LPColors.paper,
      body: SafeArea(
        child: Consumer<DashboardProvider>(
          builder: (context, provider, _) {
            final snapshot = provider.snapshot;
            if (snapshot == null) {
              return const Center(child: CircularProgressIndicator());
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LPTopBar(
                    title: 'Learning Pulse',
                    eyebrow: 'Your stats',
                    showBack: false,
                  ),
                  const SizedBox(height: 8),
                  _HeroCard(snapshot: snapshot),
                  const SizedBox(height: 16),
                  LPSectionHead(title: 'Quick Stats'),
                  _OverviewStats(snapshot: snapshot),
                  const SizedBox(height: 16),
                  _StreakMeter(streak: snapshot.streak),
                  const SizedBox(height: 16),
                  _BadgesSection(
                    badges: snapshot.badges,
                    onViewAll: onViewBadges,
                  ),
                  const SizedBox(height: 16),
                  _MiniLeaderboard(
                    snapshot: snapshot,
                    onViewAll: onViewLeaderboard,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  final DashboardSnapshot snapshot;
  const _HeroCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final xp = snapshot.xpProgress;
    final progress = xp.xpCurrentLevel / xp.xpNeededNext;
    final user = FirebaseAuth.instance.currentUser;
    final learnerName = (user?.displayName?.trim().isNotEmpty == true)
        ? user!.displayName!.trim()
        : (user?.email?.split('@').first.trim().isNotEmpty == true)
        ? user!.email!.split('@').first.trim()
        : 'Learner';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: LPColors.greenDeep,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: LPColors.greenAccent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.bolt,
                  color: Color(0xFFF5C26B),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Level ${snapshot.player.level}',
                      style: LPText.base(
                        size: 11,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                    Text(
                      learnerName,
                      style: LPText.base(
                        size: 16,
                        w: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              LPPill(
                text: 'Active',
                bgColor: LPColors.greenAccent.withValues(alpha: 0.2),
                textColor: LPColors.greenAccent,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${formatNumber(xp.xpCurrentLevel)}',
                style: LPText.base(
                  size: 32,
                  w: FontWeight.w600,
                  color: Colors.white,
                  letter: -1,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '/ ${formatNumber(xp.xpNeededNext)} XP',
                style: LPText.base(
                  size: 13,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(),
              Text(
                '${formatNumber(xp.xpNeededNext - xp.xpCurrentLevel)} to next',
                style: LPText.base(
                  size: 12,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation(LPColors.greenAccent),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LV ${snapshot.player.level}',
                style: LPText.mono(
                  size: 11,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              Text(
                'LV ${snapshot.player.level + 1}',
                style: LPText.mono(
                  size: 11,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewStats extends StatelessWidget {
  final DashboardSnapshot snapshot;
  const _OverviewStats({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.trending_up,
                label: 'Total XP',
                value: formatNumber(snapshot.player.xpTotal),
                tone: 'green',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: Icons.emoji_events,
                label: 'Badges',
                value: '${snapshot.badges.unlockedCount}',
                tone: 'amber',
                unit: '/ ${snapshot.badges.totalCount}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: Icons.gps_fixed,
                label: 'Completed',
                value: '${snapshot.player.completedCoursesCount}',
                tone: 'blue',
                unit: 'completed',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: Icons.access_time,
                label: 'Study Time',
                value: '${snapshot.player.totalStudyMinutes ~/ 60}',
                tone: 'lilac',
                unit: 'min',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String tone;
  final String? unit;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.tone,
    this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final pair = tonePairMap[tone] ?? [LPColors.greenSoft, LPColors.greenInk];
    final bg = pair[0];
    final ink = pair[1];

    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 15, color: (ink as Color).withValues(alpha: 0.85)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: LPText.base(
                  size: 22,
                  w: FontWeight.w600,
                  color: ink,
                  letter: -0.4,
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(
                  unit!,
                  style: LPText.base(
                    size: 10,
                    color: (ink as Color).withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: LPText.base(
              size: 11,
              color: (ink as Color).withValues(alpha: 0.7),
            ),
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
        LPSectionHead(
          title: 'Badges ${badges.unlockedCount}/${badges.totalCount}',
          action: 'View all',
          onAction: onViewAll,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LPSectionHead(
          title: 'Leaderboard',
          action: 'View all',
          onAction: onViewAll,
        ),
        LPCard(
          title: '',
          padding: const EdgeInsets.all(12),
          child: Column(
            children: top.map((entry) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Text(
                      '#${entry.rank}',
                      style: LPText.mono(
                        size: 12,
                        w: FontWeight.w600,
                        color: entry.rank <= 3
                            ? LPColors.green2
                            : LPColors.muted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.displayName ?? 'Unknown',
                        style: LPText.base(size: 13, w: FontWeight.w500),
                      ),
                    ),
                    Text(
                      '${formatNumber(entry.xpTotal)} XP',
                      style: LPText.mono(size: 11, color: LPColors.muted),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
