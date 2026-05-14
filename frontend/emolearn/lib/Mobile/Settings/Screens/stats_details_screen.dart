import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/dashboard_provider.dart';
import '../../../themes/learning_pulse_theme.dart';
import '../Widgets/learning_pulse_shared_widgets.dart';

// ══════════════════════════════════════════════════════════════════════════
// STATS DETAILS SCREEN — Activity Breakdown
// ══════════════════════════════════════════════════════════════════════════

class StatsDetailsScreen extends StatefulWidget {
  const StatsDetailsScreen({super.key});

  @override
  State<StatsDetailsScreen> createState() => _StatsDetailsScreenState();
}

class _StatsDetailsScreenState extends State<StatsDetailsScreen> {
  String period = 'Week';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DashboardProvider>();
    final snapshot = provider.snapshot;

    if (snapshot == null) {
      return Scaffold(
        backgroundColor: LPColors.paper,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: LPColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            LPTopBar(
              title: 'Activity Details',
              eyebrow: "This week's snapshot",
              showBack: true,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _PeriodTabs(
                    period: period,
                    onChanged: (p) => setState(() => period = p),
                  ),
                  const SizedBox(height: 16),
                  _StatsChart(),
                  const SizedBox(height: 16),
                  _DetailRowWidget(
                    icon: Icons.menu_book_outlined,
                    tone: 'blue',
                    label: 'Study Sessions',
                    value: '${snapshot.player.totalStudyMinutes ~/ 60}',
                    unit: 'hours',
                  ),
                  const SizedBox(height: 10),
                  _DetailRowWidget(
                    icon: Icons.check_circle_outline,
                    tone: 'green',
                    label: 'Avg. Accuracy',
                    value: (snapshot.player.perfectSessions * 10).toString(),
                    unit: '%',
                  ),
                  const SizedBox(height: 10),
                  _DetailRowWidget(
                    icon: Icons.local_fire_department,
                    tone: 'amber',
                    label: 'Streak Momentum',
                    value: '${snapshot.streak.currentStreak}',
                    unit: 'days',
                  ),
                  const SizedBox(height: 10),
                  _DetailRowWidget(
                    icon: Icons.emoji_events_outlined,
                    tone: 'lilac',
                    label: 'Badges Earned',
                    value: '${snapshot.badges.unlockedCount}',
                    unit: 'of ${snapshot.badges.totalCount}',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodTabs extends StatelessWidget {
  final String period;
  final Function(String) onChanged;

  const _PeriodTabs({required this.period, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    const periods = ['Day', 'Week', 'Month', 'Year'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LPColors.paper,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: periods.map((p) {
          final isActive = p == period;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(p),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isActive ? LPColors.cardBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isActive ? Border.all(color: LPColors.line) : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  p,
                  style: LPText.base(
                    size: 12,
                    w: isActive ? FontWeight.w600 : FontWeight.w400,
                    color: isActive ? LPColors.ink : LPColors.muted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _StatsChart extends StatelessWidget {
  const _StatsChart();

  @override
  Widget build(BuildContext context) {
    const data = [2.1, 3.4, 1.8, 4.0, 5.2, 4.8, 4.2];
    const max = 6.0;
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return LPCard(
      title: 'Weekly Activity',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '25.5',
                style: LPText.base(size: 28, w: FontWeight.w600, letter: -0.5),
              ),
              const SizedBox(width: 6),
              Text(
                'hours this week',
                style: LPText.base(size: 13, color: LPColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '↑ 12% vs last week',
            style: LPText.base(size: 11.5, color: LPColors.green2),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(data.length, (i) {
                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: LPColors.greenAccent,
                            borderRadius: const BorderRadius.only(
                              topLeft: Radius.circular(4),
                              topRight: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(days[i], style: LPText.mono(size: 10)),
                    ],
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRowWidget extends StatelessWidget {
  final IconData icon;
  final String tone, label, value;
  final String? unit, sub;

  const _DetailRowWidget({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
    this.unit,
    this.sub,
  });

  @override
  Widget build(BuildContext context) {
    final pair = tonePairMap[tone] ?? [LPColors.greenSoft, LPColors.greenInk];
    final bgColor = pair[0] as dynamic;
    final iconColor = pair[1] as dynamic;

    return LPCard(
      title: '',
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: LPText.base(size: 12, color: LPColors.muted),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Text(
                      value,
                      style: LPText.base(size: 20, w: FontWeight.w600),
                    ),
                    if (unit != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        unit!,
                        style: LPText.base(size: 12, color: LPColors.muted),
                      ),
                    ],
                  ],
                ),
                if (sub != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    sub!,
                    style: LPText.mono(size: 10, color: LPColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
