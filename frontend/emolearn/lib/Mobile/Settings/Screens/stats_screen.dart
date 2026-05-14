import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../themes/learning_pulse.dart';
import '../../../providers/dashboard_provider.dart';

class StatsDetailsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  const StatsDetailsScreen({super.key, this.onBack});

  @override
  State<StatsDetailsScreen> createState() => _StatsDetailsScreenState();
}

class _StatsDetailsScreenState extends State<StatsDetailsScreen> {
  String period = 'Week';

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

            return Column(
              children: [
                LPTopBar(
                  title: 'Activity Details',
                  eyebrow: "This $period's snapshot",
                  onBack: widget.onBack,
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        _PeriodTabs(
                          selected: period,
                          onChanged: (value) {
                            setState(() => period = value);
                          },
                        ),
                        const SizedBox(height: 16),
                        _StatsChart(),
                        const SizedBox(height: 16),
                        LPSectionHead(title: 'Metrics'),
                        _DetailRowWidget(
                          icon: Icons.menu_book,
                          tone: 'green',
                          label: 'Courses Joined',
                          value: '${snapshot.player.joinedCoursesCount}',
                        ),
                        const SizedBox(height: 8),
                        _DetailRowWidget(
                          icon: Icons.gps_fixed,
                          tone: 'amber',
                          label: 'Completed',
                          value: '${snapshot.player.completedCoursesCount}',
                        ),
                        const SizedBox(height: 8),
                        _DetailRowWidget(
                          icon: Icons.trending_up,
                          tone: 'blue',
                          label: 'Perfect Sessions',
                          value: '${snapshot.player.perfectSessions}',
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PeriodTabs extends StatelessWidget {
  final String selected;
  final Function(String) onChanged;
  const _PeriodTabs({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final periods = ['Week', 'Month', 'Year'];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LPColors.paper,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: periods.map((period) {
          final isSelected = selected == period;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(period),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? LPColors.cardBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isSelected ? Border.all(color: LPColors.line) : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  period,
                  style: LPText.base(
                    size: 13,
                    w: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected ? LPColors.ink : LPColors.muted,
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
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return LPCard(
      title: '',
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
  final String tone;
  final String label;
  final String value;

  const _DetailRowWidget({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final pair = tonePairMap[tone] ?? [LPColors.greenSoft, LPColors.greenInk];
    final bgColor = pair[0] as Color;
    final iconColor = pair[1] as Color;

    return LPCard(
      title: '',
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
                const SizedBox(height: 2),
                Text(value, style: LPText.base(size: 16, w: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
