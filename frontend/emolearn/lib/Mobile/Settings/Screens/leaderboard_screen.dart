import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../themes/learning_pulse.dart';
import '../../../models/dashboard_models.dart';
import '../../../providers/dashboard_provider.dart';

// ══════════════════════════════════════════════════════════════════════════
// LEADERBOARD SCREEN — Global & Monthly Rankings
// ══════════════════════════════════════════════════════════════════════════

class LeaderboardScreen extends StatefulWidget {
  final VoidCallback? onBack;
  const LeaderboardScreen({super.key, this.onBack});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  String tab = 'Global';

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

    final leaderboard = tab == 'Global'
        ? snapshot.globalLeaderboard
        : snapshot.monthlyLeaderboard;
    final top3 = leaderboard.entries.take(3).toList();

    return Scaffold(
      backgroundColor: LPColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            LPTopBar(
              title: 'Leaderboard',
              eyebrow: 'Season ends in 12 days',
              showBack: true,
              onBack: widget.onBack,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  // Tab selector
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: LPColors.paper,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: ['Global', 'Monthly'].map((t) {
                        final isActive = t == tab;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => tab = t),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? LPColors.cardBg
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: isActive
                                    ? Border.all(color: LPColors.line)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                t,
                                style: LPText.base(
                                  size: 12,
                                  w: isActive
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isActive
                                      ? LPColors.ink
                                      : LPColors.muted,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Podium (top 3)
                  if (top3.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: List.generate(top3.length, (i) {
                          final entry = top3[i];
                          final heights = [140.0, 180.0, 110.0];
                          final color = tab == 'Global'
                              ? LPColors.greenAccent
                              : const Color(0xFFC9A16B);
                          return Expanded(
                            child: _Podium(
                              entry: entry,
                              pos: i + 1,
                              height: heights[i],
                              color: color,
                            ),
                          );
                        }),
                      ),
                    ),
                  const SizedBox(height: 24),
                  // Full list
                  LPCard(
                    title: 'Full Rankings',
                    child: Column(
                      children: leaderboard.entries
                          .skip(3)
                          .map((entry) => _LeaderRow(entry: entry))
                          .toList(),
                    ),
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

class _Podium extends StatelessWidget {
  final LeaderboardEntryModel entry;
  final int pos;
  final double height;
  final Color color;

  const _Podium({
    required this.entry,
    required this.pos,
    required this.height,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final initials =
        entry.displayName?.split(' ').map((s) => s[0]).join() ?? 'U';
    return Column(
      children: [
        if (pos == 1)
          const Icon(Icons.emoji_events, size: 20, color: LPColors.amber),
        if (pos == 1) const SizedBox(height: 4),
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: LPColors.paper,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: LPText.base(
              size: 15,
              w: FontWeight.w600,
              color: LPColors.ink2,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          entry.displayName ?? 'Unknown Player',
          overflow: TextOverflow.ellipsis,
          style: LPText.base(size: 12, w: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          '${formatNumber(entry.xpTotal)} XP',
          style: LPText.mono(size: 10.5, color: LPColors.muted),
        ),
        const SizedBox(height: 6),
        Container(
          height: height,
          width: double.infinity,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(10),
              topRight: Radius.circular(10),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            '#$pos',
            style: LPText.mono(
              size: 18,
              w: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

class _LeaderRow extends StatelessWidget {
  final LeaderboardEntryModel entry;

  const _LeaderRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    final initials =
        entry.displayName?.split(' ').map((s) => s[0]).join() ?? 'U';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              '#${entry.rank}',
              style: LPText.mono(
                size: 12,
                w: FontWeight.w600,
                color: entry.rank <= 3 ? LPColors.green2 : LPColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: LPColors.paper,
              shape: BoxShape.circle,
              border: Border.all(color: LPColors.line),
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: LPText.base(
                size: 11,
                w: FontWeight.w600,
                color: LPColors.ink2,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              entry.displayName ?? 'Unknown Player',
              style: LPText.base(size: 13, w: FontWeight.w500),
            ),
          ),
          Text(
            '${formatNumber(entry.xpTotal)} XP',
            style: LPText.mono(
              size: 12,
              w: FontWeight.w600,
              color: LPColors.ink2,
            ),
          ),
        ],
      ),
    );
  }
}
