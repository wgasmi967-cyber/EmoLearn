import 'package:emolearn/providers/gamification_provider.dart';
import 'package:emolearn/services/dashboard_api_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/dashboard_models.dart';
import '../../../models/player_state_model.dart' as live_player;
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
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _HeroCard(
            key: ValueKey<int>(snapshot.player.xpTotal),
            snapshot: snapshot,
            provider: provider,
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: _XpLevelCard(
            key: ValueKey<double>(snapshot.xpProgress.progressPercentage),
            xp: snapshot.xpProgress,
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: _OverviewStats(
            key: ValueKey<int>(snapshot.player.totalStudyMinutes),
            player: snapshot.player,
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: _StreakMeter(
            key: ValueKey<int>(snapshot.streak.currentStreak),
            streak: snapshot.streak,
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: _BadgesSection(
            key: ValueKey<int>(snapshot.badges.unlockedCount),
            badges: snapshot.badges,
            onViewAll: onViewBadges,
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: _MiniLeaderboard(
            key: ValueKey<int>(
              snapshot.globalLeaderboard.entries.isEmpty
                  ? 0
                  : snapshot.globalLeaderboard.entries.first.xpTotal,
            ),
            snapshot: snapshot,
            onViewAll: onViewLeaderboard,
          ),
        ),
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

  const _HeroCard({Key? key, required this.snapshot, required this.provider})
    : super(key: key);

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
                Row(
                  children: [
                    Text(
                      '${formatNumber(snapshot.player.xpTotal)} total XP',
                      style: LPText.base(
                        size: 12,
                        color: const Color(0xFFD8EFD8),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(width: 1, height: 10, color: Colors.white24),
                    const SizedBox(width: 12),
                    const Icon(
                      Icons.monetization_on,
                      color: Color(0xFFFFE8A5),
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${formatNumber(snapshot.player.coinBalance)} coins',
                      style: LPText.base(
                        size: 12,
                        color: const Color(0xFFD8EFD8),
                      ),
                    ),
                  ],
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
          IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const EncouragementStoreScreen(),
                ),
              );
            },
            icon: const Icon(
              Icons.shopping_bag_rounded,
              color: Colors.white,
              size: 24,
            ),
            tooltip: 'Store',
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

// ── Rewards Store Screen ──

class EncouragementStoreScreen extends StatefulWidget {
  const EncouragementStoreScreen({super.key});

  @override
  State<EncouragementStoreScreen> createState() =>
      _EncouragementStoreScreenState();
}

class _EncouragementStoreScreenState extends State<EncouragementStoreScreen>
    with SingleTickerProviderStateMixin {
  late Future<List<StoreItemModel>> _itemsFuture;
  late TabController _tabController;
  final DashboardApiService _api = DashboardApiService();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _itemsFuture = _api.fetchStoreItems();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gamification = context.watch<GamificationProvider>();
    final player = gamification.state;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text(
          'Rewards Store',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF4F46E5),
          unselectedLabelColor: Colors.grey.shade600,
          indicatorColor: const Color(0xFF4F46E5),
          tabs: const [
            Tab(text: 'Messages'),
            Tab(text: 'Avatars'),
            Tab(text: 'Hints'),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildBalanceHeader(
            player?.coinBalance ?? 0,
            player?.extraHintCredits ?? 0,
          ),
          Expanded(
            child: FutureBuilder<List<StoreItemModel>>(
              future: _itemsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError || !snapshot.hasData) {
                  return const Center(
                    child: Text('Failed to load store items'),
                  );
                }

                final items = snapshot.data!;
                final messages = items
                    .where((item) => item.category == 'encouragement_pack')
                    .toList();
                final avatars = items
                    .where((item) => item.category == 'avatar_preset')
                    .take(6)
                    .toList();
                final hintItem = items.firstWhere(
                  (item) => item.category == 'hint_credit',
                  orElse: () => const StoreItemModel(
                    id: 'hint_credit_single',
                    name: 'Hint Credit',
                    description: 'Unlock one extra hint on any question.',
                    price: 40,
                    category: 'hint_credit',
                    previewColor: '#FFC107',
                    animationType: 'pulse',
                    equippable: false,
                    consumable: true,
                  ),
                );

                return TabBarView(
                  controller: _tabController,
                  children: [
                    _buildStoreGrid(messages, player, StoreTab.messages),
                    _buildStoreGrid(avatars, player, StoreTab.avatars),
                    _buildHintTab(hintItem, player),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoreGrid(
    List<StoreItemModel> items,
    live_player.PlayerStateModel? player,
    StoreTab tab,
  ) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.75,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final isMessage = tab == StoreTab.messages;
        final ownedAvatars = player?.ownedAvatarPresetIds ?? const [];
        final isOwned = isMessage
            ? player?.ownedEncouragementPackIds.contains(item.id) ?? false
            : item.avatarPresetId != null &&
                  ownedAvatars.contains(item.avatarPresetId);
        final isActive =
            isMessage && player?.activeEncouragementPackId == item.id;

        return _StoreItemCard(
          item: item,
          isOwned: isOwned,
          isActive: isActive,
          canAfford: (player?.coinBalance ?? 0) >= item.price,
          showLockOverlay: tab == StoreTab.avatars && !isOwned,
          onPurchase: () => _purchase(item),
          onEquip: isMessage ? () => _equip(item) : null,
        );
      },
    );
  }

  Widget _buildHintTab(
    StoreItemModel item,
    live_player.PlayerStateModel? player,
  ) {
    final canAfford = (player?.coinBalance ?? 0) >= item.price;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: Colors.amber.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.lightbulb_rounded,
                      color: Colors.amber,
                      size: 34,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          item.description,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Current credits: ${player?.extraHintCredits ?? 0}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 18),
              _ActionButton(
                label: 'Buy for ${item.price} Coins',
                color: canAfford ? Colors.amber.shade800 : Colors.grey.shade400,
                onPressed: canAfford ? () => _purchase(item) : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBalanceHeader(int balance, int hintCredits) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.monetization_on, color: Colors.amber, size: 30),
          const SizedBox(width: 8),
          Text(
            '$balance',
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: Colors.black87,
            ),
          ),
          const SizedBox(width: 18),
          Container(width: 1, height: 28, color: Colors.grey.shade200),
          const SizedBox(width: 18),
          const Icon(Icons.lightbulb_rounded, color: Colors.orange, size: 26),
          const SizedBox(width: 8),
          Text(
            '$hintCredits credits',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _purchase(StoreItemModel item) async {
    final gamification = context.read<GamificationProvider>();
    final uid = gamification.userId;
    if (uid == null) return;

    final success = await _api.purchaseItem(uid, item.id);
    if (!mounted) return;
    if (success) {
      await gamification.refreshFromBackend();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Purchased ${item.name}!')));
      setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Purchase failed. Not enough coins?')),
      );
    }
  }

  Future<void> _equip(StoreItemModel item) async {
    final gamification = context.read<GamificationProvider>();
    final uid = gamification.userId;
    if (uid == null) return;

    final success = await _api.equipItem(uid, item.id);
    if (!mounted) return;
    if (success) {
      await gamification.refreshFromBackend();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Equipped ${item.name}!')));
      setState(() {});
    }
  }
}

enum StoreTab { messages, avatars, hints }

class _StoreItemCard extends StatelessWidget {
  final StoreItemModel item;
  final bool isOwned;
  final bool isActive;
  final bool canAfford;
  final bool showLockOverlay;
  final VoidCallback onPurchase;
  final VoidCallback? onEquip;

  const _StoreItemCard({
    required this.item,
    required this.isOwned,
    required this.isActive,
    required this.canAfford,
    required this.showLockOverlay,
    required this.onPurchase,
    required this.onEquip,
  });

  @override
  Widget build(BuildContext context) {
    final color = _parseColor(item.previewColor);
    final icon = item.category == 'avatar_preset'
        ? Icons.face_retouching_natural_rounded
        : Icons.auto_awesome;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, color: color, size: 48),
                  if (showLockOverlay)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.42),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.lock_rounded,
                          color: Colors.white,
                          size: 30,
                        ),
                      ),
                    ),
                  if (isActive || isOwned && item.category == 'avatar_preset')
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check,
                          color: Colors.white,
                          size: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 12),
                if (isActive)
                  _ActionButton(
                    label: 'Active',
                    color: Colors.green.shade600,
                    onPressed: null,
                  )
                else if (isOwned && onEquip != null)
                  _ActionButton(
                    label: 'Equip',
                    color: Colors.blue.shade600,
                    onPressed: onEquip,
                  )
                else if (isOwned)
                  _ActionButton(
                    label: 'Unlocked',
                    color: Colors.green.shade600,
                    onPressed: null,
                  )
                else
                  _ActionButton(
                    label: '${item.price} Coins',
                    color: canAfford
                        ? Colors.amber.shade800
                        : Colors.grey.shade400,
                    onPressed: canAfford ? onPurchase : null,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _parseColor(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return Colors.blue;
    }
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback? onPressed;

  const _ActionButton({
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          disabledBackgroundColor: color.withOpacity(0.3),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class _XpLevelCard extends StatelessWidget {
  final XpProgressModel xp;

  const _XpLevelCard({Key? key, required this.xp}) : super(key: key);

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

  const _OverviewStats({Key? key, required this.player}) : super(key: key);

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

  const _TinyMetric(this.label, this.value, this.accent, {Key? key})
    : super(key: key);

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

  const _StreakMeter({Key? key, required this.streak}) : super(key: key);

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

  const _BadgesSection({Key? key, required this.badges, this.onViewAll})
    : super(key: key);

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

  const _MiniLeaderboard({Key? key, required this.snapshot, this.onViewAll})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    final top = snapshot.globalLeaderboard.entries.take(3).toList();
    final currentUserEntry = snapshot.globalLeaderboard.entries.where(
      (e) => e.userId == snapshot.player.userId,
    );
    final myRank = currentUserEntry.isEmpty
        ? null
        : currentUserEntry.first.rank;
    // Podium-style leaderboard: center is #1, left is #2, right is #3.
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  children: [
                    // Podium row
                    SizedBox(
                      height: 160,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Second place (left)
                          Expanded(
                            child: _PodiumSlot(
                              entry: top.length > 1 ? top[1] : null,
                              position: 2,
                            ),
                          ),
                          const SizedBox(width: 10),
                          // First place (center) larger
                          Expanded(
                            child: _PodiumSlot(
                              entry: top.isNotEmpty ? top[0] : null,
                              position: 1,
                              highlight: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Third place (right)
                          Expanded(
                            child: _PodiumSlot(
                              entry: top.length > 2 ? top[2] : null,
                              position: 3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Compact list preview for ranks 4..6
                    if (snapshot.globalLeaderboard.entries.length > 3)
                      Column(
                        children: snapshot.globalLeaderboard.entries
                            .skip(3)
                            .take(3)
                            .map(
                              (entry) => Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '#${entry.rank}',
                                        style: LPText.mono(
                                          size: 12,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        entry.displayName ?? entry.userId,
                                        style: LPText.base(size: 13),
                                      ),
                                    ),
                                    Text(
                                      '${formatNumber(entry.xpTotal)} XP',
                                      style: LPText.mono(
                                        size: 12,
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PodiumSlot extends StatelessWidget {
  final LeaderboardEntryModel? entry;
  final int position; // 1,2,3
  final bool highlight;

  const _PodiumSlot({
    Key? key,
    this.entry,
    required this.position,
    this.highlight = false,
  }) : super(key: key);

  Color _bgFor(int pos) {
    switch (pos) {
      case 1:
        return const Color(0xFFFFD60A); // gold
      case 2:
        return const Color(0xFFC0C0C0); // silver
      case 3:
      default:
        return const Color(0xFFB87333); // bronze
    }
  }

  double _heightFor(int pos) {
    switch (pos) {
      case 1:
        return 110;
      case 2:
      case 3:
      default:
        return 82;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (entry == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            height: _heightFor(position),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '#$position',
            style: LPText.base(size: 12, color: Colors.black54),
          ),
        ],
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Container(
          height: _heightFor(position),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: highlight
                ? _bgFor(position).withOpacity(0.15)
                : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _bgFor(position).withOpacity(0.25)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 8,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                entry!.displayName ?? entry!.userId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: LPText.base(
                  size: highlight ? 14 : 12,
                  w: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${formatNumber(entry!.xpTotal)} XP',
                style: LPText.mono(size: 12, color: Colors.black54),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: _bgFor(position),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  position == 1
                      ? '🥇'
                      : position == 2
                      ? '🥈'
                      : '🥉',
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '#$position',
              style: LPText.base(size: 12, color: Colors.black54),
            ),
          ],
        ),
      ],
    );
  }
}
