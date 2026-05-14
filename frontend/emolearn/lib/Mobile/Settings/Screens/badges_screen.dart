import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../themes/learning_pulse.dart';
import '../../../models/dashboard_models.dart';
import '../../../providers/dashboard_provider.dart';

// ══════════════════════════════════════════════════════════════════════════
// BADGES SCREEN — All Earned & Locked Badges
// ══════════════════════════════════════════════════════════════════════════

class BadgesScreen extends StatefulWidget {
  final VoidCallback? onBack;
  const BadgesScreen({super.key, this.onBack});

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  String filter = 'All';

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

    final badges = snapshot.badges;
    final showEarned = filter != 'Locked';
    final showLocked = filter != 'Earned';

    return Scaffold(
      backgroundColor: LPColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            LPTopBar(
              title: 'Badges',
              eyebrow: '${badges.unlockedCount} of ${badges.totalCount} earned',
              showBack: true,
              onBack: widget.onBack,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  // Filter tabs
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: LPColors.paper,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: ['All', 'Earned', 'Locked'].map((tab) {
                        final isActive = tab == filter;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() => filter = tab),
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
                                tab,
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
                  // Earned badges
                  if (showEarned) ...[
                    Text(
                      'EARNED (${badges.unlocked.length})',
                      style: LPText.base(
                        size: 11,
                        w: FontWeight.w700,
                        letter: 0.8,
                        color: LPColors.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _BadgeGrid(items: badges.unlocked, earned: true),
                    const SizedBox(height: 24),
                  ],
                  // Locked badges
                  if (showLocked) ...[
                    Text(
                      'LOCKED (${badges.locked.length})',
                      style: LPText.base(
                        size: 11,
                        w: FontWeight.w700,
                        letter: 0.8,
                        color: LPColors.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _BadgeGrid(items: badges.locked, earned: false),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BadgeGrid extends StatelessWidget {
  final List<BadgeDefinitionModel> items;
  final bool earned;

  const _BadgeGrid({required this.items, required this.earned});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.85,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => _BigBadge(badge: items[i], earned: earned),
    );
  }
}

class _BigBadge extends StatelessWidget {
  final BadgeDefinitionModel badge;
  final bool earned;

  const _BigBadge({required this.badge, required this.earned});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: earned ? 1 : 0.65,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
        decoration: BoxDecoration(
          color: earned ? LPColors.cardBg : LPColors.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: earned ? LPColors.greenAccent : LPColors.line,
            width: earned ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: earned ? LPColors.greenSoft : const Color(0xFFEEECE4),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(
                badge.icon,
                style: TextStyle(
                  fontSize: 28,
                  color: earned ? null : Colors.black45,
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              badge.name,
              textAlign: TextAlign.center,
              style: LPText.base(
                size: 11,
                w: FontWeight.w600,
                color: earned ? LPColors.ink : Colors.black54,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              earned ? 'Earned' : 'Locked',
              style: LPText.mono(size: 9, color: LPColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
