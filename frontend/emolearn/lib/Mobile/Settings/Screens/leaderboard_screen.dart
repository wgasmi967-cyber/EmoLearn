import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/dashboard_models.dart';
import '../../../providers/dashboard_provider.dart';
import '../../../themes/learning_pulse.dart';

enum _LeaderboardState { initial, loading, success, error }

class _LeaderboardMockUser {
  final int rank;
  final String name;
  final int xp;
  final int streak;
  final String avatar;
  final String movement;
  final List<String> badges;

  const _LeaderboardMockUser({
    required this.rank,
    required this.name,
    required this.xp,
    required this.streak,
    required this.avatar,
    required this.movement,
    required this.badges,
  });
}

const List<_LeaderboardMockUser> _mockLeaderboard = [
  _LeaderboardMockUser(
    rank: 1,
    name: 'Alex Champion',
    //username: '@alex_c',
    xp: 4200,
    streak: 12,
    avatar: 'assets/avatars/default1.png',
    movement: 'up',
    badges: ['on_fire'],
  ),
  _LeaderboardMockUser(
    rank: 2,
    name: 'Sara Learner',
    //username: '@sara_l',
    xp: 3800,
    streak: 7,
    avatar: 'assets/avatars/default2.png',
    movement: 'same',
    badges: ['on_fire'],
  ),
  _LeaderboardMockUser(
    rank: 3,
    name: 'Mohamed Pro',
    //username: '@med_pro',
    xp: 3200,
    streak: 5,
    avatar: 'assets/avatars/default3.png',
    movement: 'down',
    badges: [],
  ),
  _LeaderboardMockUser(
    rank: 4,
    name: 'Lina Smart',
    //username: '@lina_s',
    xp: 2900,
    streak: 3,
    avatar: 'assets/avatars/default4.png',
    movement: 'up',
    badges: ['rising'],
  ),
  _LeaderboardMockUser(
    rank: 5,
    name: 'Karim Focus',
    //username: '@karim_f',
    xp: 2400,
    streak: 8,
    avatar: 'assets/avatars/default5.png',
    movement: 'up',
    badges: ['on_fire', 'rising'],
  ),
];

class LeaderboardScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const LeaderboardScreen({super.key, this.onBack});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with TickerProviderStateMixin {
  String _selectedFilter = 'Global';
  bool _hasBuiltOnce = false;
  bool _podiumAnimated = false;
  String? _lastTop3Signature;
  _LeaderboardState _lastLoggedState = _LeaderboardState.initial;

  late final List<AnimationController> _blockControllers;
  late final List<Animation<Offset>> _blockSlides;
  late final List<AnimationController> _avatarControllers;
  late final List<Animation<double>> _avatarFades;
  late final AnimationController _crownBounce;
  late final AnimationController _glowPulse;
  late final AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _blockControllers = List.generate(
      3,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 400),
      ),
    );
    _blockSlides = _blockControllers
        .map(
          (controller) => Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: controller, curve: Curves.easeOut)),
        )
        .toList();

    _avatarControllers = List.generate(
      3,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 300),
      ),
    );
    _avatarFades = _avatarControllers
        .map(
          (controller) =>
              CurvedAnimation(parent: controller, curve: Curves.easeOut),
        )
        .toList();

    _crownBounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _glowPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    print('[LEADERBOARD] 🚀 Screen initialized');
    print(
      '[LEADERBOARD] 📦 Loading mock data — count: ${_mockLeaderboard.length}',
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _hasBuiltOnce = true;
      });
      _runPodiumAnimation();
    });
  }

  @override
  void dispose() {
    print('[LEADERBOARD] 🧹 Disposing screen — cancelling listeners');
    for (final controller in [..._blockControllers, ..._avatarControllers]) {
      controller.dispose();
    }
    _crownBounce.dispose();
    _glowPulse.dispose();
    _shimmerController.dispose();
    print('[LEADERBOARD] ✅ Screen disposed cleanly');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DashboardProvider>();
    final currentUserId = FirebaseAuth.instance.currentUser?.uid;
    final currentFilter = _selectedFilter;
    final fetchState = _resolveState(provider);
    final mockUsers = _mockLeaderboard
        .map((user) => _LeaderboardUiUser.fromMock(user, isCurrentUser: false))
        .toList();

    final realUsers = provider.snapshot == null
        ? const <_LeaderboardUiUser>[]
        : _mapLeaderboardToUiUsers(
            provider.snapshot!,
            currentUserId: currentUserId,
          );

    final users = fetchState == _LeaderboardState.success
        ? realUsers
        : mockUsers;
    final leaderboardUsers = currentFilter == 'Global' ? users : users;

    final sortedUsers = [...leaderboardUsers]
      ..sort((a, b) => a.rank.compareTo(b.rank));
    final top3 = sortedUsers.take(3).toList();
    final rest = sortedUsers.skip(3).toList();
    final top3Signature = top3
        .map((user) => '${user.userId}:${user.xp}:${user.rank}')
        .join('|');

    _logStateOnce(fetchState, currentUserId, currentFilter, provider);
    _logRankingDetails(sortedUsers, currentUserId);
    _schedulePodiumAnimationIfNeeded(top3Signature, fetchState);

    final contentKey = fetchState == _LeaderboardState.success
        ? 'real-$currentFilter-$top3Signature'
        : 'mock-$currentFilter';

    final showLoadingOverlay = fetchState == _LeaderboardState.loading;
    final showErrorBanner = fetchState == _LeaderboardState.error;

    return Scaffold(
      backgroundColor: _kDarkBg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: 420,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: _LeaderboardBody(
                    key: ValueKey(contentKey),
                    selectedFilter: _selectedFilter,
                    onFilterChanged: (newFilter) =>
                        _onFilterChanged(context, provider, newFilter),
                    onBack: widget.onBack,
                    currentUserId: currentUserId,
                    podiumUsers: top3,
                    showErrorBanner: showErrorBanner,
                    showLoadingOverlay: showLoadingOverlay,
                    shimmerController: _shimmerController,
                    blockSlides: _blockSlides,
                    crownBounce: _crownBounce,
                    glowPulse: _glowPulse,
                    buildPodiumSlot: _buildPodiumSlot,
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: _buildYourRankBanner(currentUserId, sortedUsers),
            ),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.only(top: 12),
                decoration: const BoxDecoration(
                  color: LPColors.paper,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: LPCard(
                  title: 'Full Rankings',
                  child: Column(
                    children: [
                      Builder(
                        builder: (_) {
                          print(
                            '[LEADERBOARD] 📋 Building ranking list with ${rest.length} rows',
                          );
                          return const SizedBox.shrink();
                        },
                      ),
                      ...rest.map(
                        (user) => _LeaderRow(
                          entry: user,
                          isMe: user.userId == currentUserId,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  _LeaderboardState _resolveState(DashboardProvider provider) {
    if (!_hasBuiltOnce) {
      return _LeaderboardState.initial;
    }
    if (provider.error != null) {
      return _LeaderboardState.error;
    }
    if (provider.isLoading) {
      return _LeaderboardState.loading;
    }
    if (provider.lastUpdatedAt != null && provider.snapshot != null) {
      return _LeaderboardState.success;
    }
    return _LeaderboardState.initial;
  }

  List<_LeaderboardUiUser> _mapLeaderboardToUiUsers(
    DashboardSnapshot snapshot, {
    required String? currentUserId,
  }) {
    final source = _selectedFilter == 'Monthly'
        ? snapshot.monthlyLeaderboard.entries
        : snapshot.globalLeaderboard.entries;

    return source.map((entry) {
      print('[LEADERBOARD] 🔎 Parsing user doc: ${entry.userId}');
      print(
        '[LEADERBOARD] 📄 Raw data: {rank: ${entry.rank}, userId: ${entry.userId}, xpTotal: ${entry.xpTotal}, level: ${entry.level}, displayName: ${entry.displayName}}',
      );
      final displayName = entry.displayName?.trim().isNotEmpty == true
          ? entry.displayName!.trim()
          : 'Player ${entry.rank}';
      if (entry.displayName == null || entry.displayName!.trim().isEmpty) {
        print(
          '[LEADERBOARD] ⚠️ Missing field "display_name" for doc: ${entry.userId} — using fallback name',
        );
      }
      //final username = '@${_slugify(displayName)}';
      final badges = entry.rank == 1
          ? ['on_fire']
          : entry.rank <= 3
          ? ['rising']
          : const <String>[];
      print(
        '[LEADERBOARD] ⚠️ Missing field "avatar" for doc: ${entry.userId} — using generated avatar',
      );
      print(
        '[LEADERBOARD] ⚠️ Missing field "streak" for doc: ${entry.userId} — defaulting to ${(entry.level * 2).clamp(0, 99)}',
      );
      print(
        '[LEADERBOARD] ✅ Parsed user: name=$displayName, xp=${entry.xpTotal}, rank=${entry.rank}',
      );
      return _LeaderboardUiUser(
        rank: entry.rank,
        name: displayName,
        xp: entry.xpTotal,
        streak: (entry.level * 2).clamp(0, 99),
        avatar: 'generated',
        movement: entry.rank == 1
            ? 'up'
            : entry.rank == 2
            ? 'same'
            : 'down',
        badges: badges,
        userId: entry.userId,
        level: entry.level,
        isCurrentUser: entry.userId == currentUserId,
      );
    }).toList();
  }

  void _logStateOnce(
    _LeaderboardState state,
    String? currentUserId,
    String selectedFilter,
    DashboardProvider provider,
  ) {
    if (state == _lastLoggedState) {
      return;
    }
    final previous = _lastLoggedState;
    _lastLoggedState = state;

    print('[LEADERBOARD] 🔄 State changed: $previous → $state');
    print('[LEADERBOARD] 👤 Current userId: $currentUserId');
    print('[LEADERBOARD] 📅 Selected filter: $selectedFilter');

    switch (state) {
      case _LeaderboardState.initial:
        print('[LEADERBOARD] 📌 State: initial → showing mock data');
        break;
      case _LeaderboardState.loading:
        print('[LEADERBOARD] 📌 State: loading → shimmer overlay active');
        break;
      case _LeaderboardState.success:
        print('[LEADERBOARD] 📌 State: success → real data rendered');
        break;
      case _LeaderboardState.error:
        print(
          '[LEADERBOARD] 📌 State: error → fallback to mock + banner shown',
        );
        print('[LEADERBOARD] ❌ Fetch failed — error: ${provider.error}');
        print('[LEADERBOARD] 🔄 Falling back to mock data');
        break;
    }
  }

  void _logRankingDetails(
    List<_LeaderboardUiUser> sortedUsers,
    String? currentUserId,
  ) {
    if (sortedUsers.isEmpty) {
      print('[LEADERBOARD] ⚠️ Fetch returned 0 documents — showing mock data');
      return;
    }

    print('[LEADERBOARD] 🔢 Sorting ${sortedUsers.length} users by XP...');
    print(
      '[LEADERBOARD] 🏆 Rank 1: ${sortedUsers[0].name} — ${sortedUsers[0].xp} XP',
    );
    if (sortedUsers.length > 1) {
      print(
        '[LEADERBOARD] 🥈 Rank 2: ${sortedUsers[1].name} — ${sortedUsers[1].xp} XP',
      );
    }
    if (sortedUsers.length > 2) {
      print(
        '[LEADERBOARD] 🥉 Rank 3: ${sortedUsers[2].name} — ${sortedUsers[2].xp} XP',
      );
    }

    final currentUserIndex = sortedUsers.indexWhere(
      (user) => user.userId == currentUserId,
    );
    print('[LEADERBOARD] 👤 Current user position in list: $currentUserIndex');
  }

  void _schedulePodiumAnimationIfNeeded(
    String signature,
    _LeaderboardState state,
  ) {
    if (_lastTop3Signature == signature) {
      return;
    }
    _lastTop3Signature = signature;
    if (state != _LeaderboardState.success && _podiumAnimated) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      print('[LEADERBOARD] 🎬 Starting podium animation...');
      _runPodiumAnimation();
    });
  }

  Future<void> _runPodiumAnimation() async {
    if (_podiumAnimated) {
      return;
    }
    _podiumAnimated = true;
    for (final index in [2, 1, 0]) {
      _blockControllers[index].forward(from: 0);
      await Future.delayed(const Duration(milliseconds: 150));
      _avatarControllers[index].forward(from: 0);
      await Future.delayed(const Duration(milliseconds: 150));
    }
  }

  void _onFilterChanged(
    BuildContext context,
    DashboardProvider provider,
    String newFilter,
  ) {
    if (newFilter == _selectedFilter) {
      return;
    }
    final oldFilter = _selectedFilter;
    print('[LEADERBOARD] 🔄 Filter changed: $oldFilter → $newFilter');
    print('[LEADERBOARD] 🗑 Clearing current data...');

    setState(() {
      _selectedFilter = newFilter;
      _podiumAnimated = false;
      _lastTop3Signature = null;
    });

    print('[LEADERBOARD] 📡 Re-fetching for filter: $newFilter');
    if (!provider.isLoading) {
      provider.refresh();
    } else {
      print('[LEADERBOARD] ⏳ Refresh skipped — fetch already running');
    }
  }

  String _slugify(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  Widget _buildYourRankBanner(
    String? currentUserId,
    List<_LeaderboardUiUser> users,
  ) {
    if (currentUserId == null) {
      return const SizedBox.shrink();
    }

    final myEntry = users.cast<_LeaderboardUiUser?>().firstWhere(
      (user) => user?.userId == currentUserId,
      orElse: () => null,
    );
    if (myEntry == null) {
      return const SizedBox.shrink();
    }

    final nextRankEntry = users.cast<_LeaderboardUiUser?>().firstWhere(
      (user) => user?.rank == myEntry.rank - 1,
      orElse: () => null,
    );
    final nextXp = nextRankEntry?.xp ?? (myEntry.xp + 500);
    final progress = (myEntry.xp / nextXp).clamp(0.0, 1.0);

    print(
      '[LEADERBOARD] 🪪 Rendering "Your Rank" banner — rank: ${myEntry.rank}',
    );

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kPurple.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kPurple, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🎯 Your Rank',
            style: LPText.base(size: 10, w: FontWeight.w600, color: _kPurple),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: _kPurple,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  _initials(myEntry.name),
                  style: LPText.base(
                    size: 13,
                    w: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      myEntry.name,
                      style: LPText.base(
                        size: 13,
                        w: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '#${myEntry.rank}',
                    style: LPText.mono(
                      size: 20,
                      w: FontWeight.w700,
                      color: _kPurple,
                    ),
                  ),
                  Text(
                    '${myEntry.streak} day streak',
                    style: LPText.mono(size: 9, color: Colors.white54),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white.withOpacity(0.12),
              valueColor: const AlwaysStoppedAnimation<Color>(_kPurple),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${formatNumber(myEntry.xp)} XP',
                style: LPText.mono(size: 9, color: Colors.white38),
              ),
              Text(
                'Next: ${formatNumber(nextXp)} XP',
                style: LPText.mono(size: 9, color: Colors.white38),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPodiumSlot({
    required _LeaderboardUiUser? entry,
    required int pos,
    required double blockHeight,
    required double avatarSize,
    required int blockIndex,
    required Color color,
    required Color colorDark,
    required String medalEmoji,
    required String? currentUserId,
    bool isCenter = false,
  }) {
    const double infoHeight = 130;
    const double baseHeight = 0;

    if (entry == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          const SizedBox(height: infoHeight),
          SlideTransition(
            position: _blockSlides[blockIndex],
            child: Container(
              height: blockHeight,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.06),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(10),
                  topRight: Radius.circular(10),
                ),
              ),
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '#$pos',
                style: LPText.mono(size: 14, color: Colors.white38),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: blockHeight * 0.72,
            height: baseHeight,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.14),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ],
      );
    }

    final isMe = entry.userId == currentUserId || entry.isCurrentUser;

    final double avatarSizeLocal = (infoHeight - 26).clamp(24.0, avatarSize);

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: infoHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isCenter)
                AnimatedBuilder(
                  animation: _crownBounce,
                  builder: (_, __) => Transform.translate(
                    offset: Offset(0, -3 * _crownBounce.value),
                    child: const Text('👑', style: TextStyle(fontSize: 16)),
                  ),
                )
              else
                Text(medalEmoji, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 2),
              if (isCenter)
                AnimatedBuilder(
                  animation: _glowPulse,
                  builder: (_, child) => Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: color.withOpacity(
                            0.15 + 0.2 * _glowPulse.value,
                          ),
                          blurRadius: 18,
                          spreadRadius: 6,
                        ),
                      ],
                    ),
                    child: child,
                  ),
                  child: _buildAvatar(
                    initials: _initials(entry.name),
                    size: avatarSize,
                    borderColor: color,
                    isMe: isMe,
                    avatarIndex: blockIndex,
                  ),
                )
              else
                _buildAvatar(
                  initials: _initials(entry.name),
                  size: avatarSize,
                  borderColor: color,
                  isMe: isMe,
                  avatarIndex: blockIndex,
                ),
              const SizedBox(height: 2),
              Text(
                isMe ? '${entry.name} 🎯' : entry.name,
                overflow: TextOverflow.ellipsis,
                style: LPText.base(
                  size: 9,
                  w: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SlideTransition(
          position: _blockSlides[blockIndex],
          child: Container(
            height: blockHeight,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color, colorDark],
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(10),
                topRight: Radius.circular(10),
              ),
            ),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '#$pos',
              style: LPText.mono(
                size: 15,
                w: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: blockHeight * 0.72,
          height: baseHeight,
          decoration: BoxDecoration(
            color: colorDark.withOpacity(0.95),
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: colorDark.withOpacity(0.3),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar({
    required String initials,
    required double size,
    required Color borderColor,
    required bool isMe,
    required int avatarIndex,
  }) {
    return FadeTransition(
      opacity: _avatarFades[avatarIndex],
      child: ScaleTransition(
        scale: _avatarFades[avatarIndex],
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isMe ? _kPurple.withOpacity(0.3) : LPColors.paper,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: 3),
          ),
          alignment: Alignment.center,
          child: Text(
            initials,
            style: LPText.base(
              size: size * 0.22,
              w: FontWeight.w700,
              color: LPColors.ink2,
            ),
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final tokens = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) {
      return 'U';
    }
    if (tokens.length == 1) {
      return tokens.first.characters.first.toUpperCase();
    }
    return '${tokens.first.characters.first}${tokens.last.characters.first}'
        .toUpperCase();
  }
}

class _LeaderboardBody extends StatelessWidget {
  final String selectedFilter;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback? onBack;
  final String? currentUserId;
  final List<_LeaderboardUiUser> podiumUsers;
  final bool showErrorBanner;
  final bool showLoadingOverlay;
  final AnimationController shimmerController;
  final List<Animation<Offset>> blockSlides;
  final AnimationController crownBounce;
  final AnimationController glowPulse;
  final Widget Function({
    required _LeaderboardUiUser? entry,
    required int pos,
    required double blockHeight,
    required double avatarSize,
    required int blockIndex,
    required Color color,
    required Color colorDark,
    required String medalEmoji,
    required String? currentUserId,
    bool isCenter,
  })
  buildPodiumSlot;

  const _LeaderboardBody({
    super.key,
    required this.selectedFilter,
    required this.onFilterChanged,
    required this.onBack,
    required this.currentUserId,
    required this.podiumUsers,
    required this.showErrorBanner,
    required this.showLoadingOverlay,
    required this.shimmerController,
    required this.blockSlides,
    required this.crownBounce,
    required this.glowPulse,
    required this.buildPodiumSlot,
  });

  @override
  Widget build(BuildContext context) {
    print('[LEADERBOARD] 🎨 Building podium with ${podiumUsers.length} users');

    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF6C63FF), _kDarkBg],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(child: _ParticleField()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          GestureDetector(
                            onTap: onBack,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.12),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.arrow_back_ios_new,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Column(
                            children: [
                              Text(
                                '🏆 Leaderboard',
                                style: LPText.base(
                                  size: 16,
                                  w: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                'Season ends in 12 days',
                                style: LPText.base(
                                  size: 10,
                                  color: Colors.white54,
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          const SizedBox(width: 36),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: ['Global', 'Monthly'].map((filter) {
                          final active = filter == selectedFilter;
                          return Expanded(
                            child: GestureDetector(
                              onTap: () => onFilterChanged(filter),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? _kPurple
                                      : Colors.white.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  filter,
                                  style: LPText.base(
                                    size: 12,
                                    w: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: active
                                        ? Colors.white
                                        : Colors.white60,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 240,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: buildPodiumSlot(
                                entry: podiumUsers.length > 1
                                    ? podiumUsers[1]
                                    : null,
                                pos: 2,
                                blockHeight: 70,
                                avatarSize: 58,
                                blockIndex: 1,
                                color: const Color(0xFFC0C0C0),
                                colorDark: const Color(0xFFA9A9A9),
                                medalEmoji: '🥈',
                                currentUserId: currentUserId,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: buildPodiumSlot(
                                entry: podiumUsers.isNotEmpty
                                    ? podiumUsers[0]
                                    : null,
                                pos: 1,
                                blockHeight: 98,
                                avatarSize: 72,
                                blockIndex: 0,
                                color: const Color(0xFFFFD700),
                                colorDark: const Color(0xFFFFA500),
                                medalEmoji: '👑',
                                isCenter: true,
                                currentUserId: currentUserId,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: buildPodiumSlot(
                                entry: podiumUsers.length > 2
                                    ? podiumUsers[2]
                                    : null,
                                pos: 3,
                                blockHeight: 48,
                                avatarSize: 52,
                                blockIndex: 2,
                                color: const Color(0xFFCD7F32),
                                colorDark: const Color(0xFFA0522D),
                                medalEmoji: '🥉',
                                currentUserId: currentUserId,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showErrorBanner)
            Positioned(
              left: 12,
              right: 12,
              top: 8,
              child: _SubtleBanner(
                message: 'Showing sample data — check your connection 🌐',
              ),
            ),
          if (showLoadingOverlay)
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: shimmerController,
                  builder: (_, __) {
                    return Stack(
                      children: [
                        Container(color: Colors.black.withOpacity(0.03)),
                        Transform.translate(
                          offset: Offset(
                            220 * shimmerController.value - 110,
                            0,
                          ),
                          child: Container(
                            width: 140,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  Colors.transparent,
                                  Colors.white.withOpacity(0.16),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SubtleBanner extends StatelessWidget {
  final String message;

  const _SubtleBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B28).withOpacity(0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 16, color: Colors.white70),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: LPText.base(size: 11, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

const Color _kDarkBg = Color(0xFF1E1B2E);
const Color _kPurple = Color(0xFF6C63FF);

class _ParticleField extends StatefulWidget {
  const _ParticleField();

  @override
  State<_ParticleField> createState() => _ParticleFieldState();
}

class _ParticleFieldState extends State<_ParticleField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => CustomPaint(
        painter: _ParticlePainter(_ctrl.value),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ParticlePainter extends CustomPainter {
  final double t;

  _ParticlePainter(this.t);

  static const _dots = [
    (0.1, 0.2),
    (0.8, 0.15),
    (0.25, 0.55),
    (0.55, 0.25),
    (0.7, 0.65),
    (0.9, 0.45),
    (0.4, 0.8),
    (0.15, 0.75),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.18);
    for (var i = 0; i < _dots.length; i++) {
      final (fx, fy) = _dots[i];
      final offset = (i % 2 == 0 ? 1 : -1) * 6.0;
      final dy = offset * (t - 0.5);
      canvas.drawCircle(
        Offset(fx * size.width, fy * size.height + dy),
        i.isEven ? 2.5 : 2.0,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) => oldDelegate.t != t;
}

class _LeaderRow extends StatelessWidget {
  final _LeaderboardUiUser entry;
  final bool isMe;

  const _LeaderRow({required this.entry, this.isMe = false});

  String _initials(String name) {
    final tokens = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) {
      return 'U';
    }
    if (tokens.length == 1) {
      return tokens.first.characters.first.toUpperCase();
    }
    return '${tokens.first.characters.first}${tokens.last.characters.first}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final (rankColor, borderColor, bgColor) = switch (entry.rank) {
      1 => (
        const Color(0xFFC8860A),
        const Color(0xFFFFD700),
        const Color(0xFFFFF8E7),
      ),
      2 => (
        const Color(0xFF8A8A8A),
        const Color(0xFFC0C0C0),
        const Color(0xFFF5F5F5),
      ),
      3 => (
        const Color(0xFFA0522D),
        const Color(0xFFCD7F32),
        const Color(0xFFF5EDD8),
      ),
      _ => (LPColors.muted, LPColors.line, Colors.transparent),
    };

    final rowBg = isMe
        ? _kPurple.withOpacity(0.07)
        : (entry.rank <= 3 ? bgColor : null);

    return Container(
      decoration: BoxDecoration(
        color: rowBg,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      margin: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '#${entry.rank}',
              style: LPText.mono(
                size: 12,
                w: FontWeight.w700,
                color: isMe ? _kPurple : rankColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isMe ? _kPurple : LPColors.paper,
              shape: BoxShape.circle,
              border: Border.all(
                color: isMe ? _kPurple.withOpacity(0.5) : borderColor,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              _initials(entry.name),
              style: LPText.base(
                size: 11,
                w: FontWeight.w600,
                color: isMe ? Colors.white : LPColors.ink2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? '${entry.name} 🎯' : entry.name,
                  style: LPText.base(
                    size: 13,
                    w: FontWeight.w500,
                    color: isMe ? _kPurple : LPColors.ink,
                  ),
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _Badge(
                      label: '${entry.streak}d',
                      bg: _kPurple.withOpacity(0.12),
                      fg: _kPurple,
                    ),
                    _Badge(
                      label: entry.movement,
                      bg: Colors.black12,
                      fg: LPColors.ink2,
                    ),
                    for (final badge in entry.badges)
                      _Badge(
                        label: badge,
                        bg: Colors.black12,
                        fg: LPColors.ink2,
                      ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${formatNumber(entry.xp)} XP',
                style: LPText.mono(
                  size: 12,
                  w: FontWeight.w600,
                  color: isMe ? _kPurple : LPColors.ink2,
                ),
              ),
              Text(
                'Lv ${entry.level}',
                style: LPText.mono(size: 9, color: LPColors.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final double size;

  const _Badge({
    required this.label,
    required this.bg,
    required this.fg,
    this.size = 9,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 2, right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: LPText.base(size: size, w: FontWeight.w600, color: fg),
      ),
    );
  }
}

class _LeaderboardUiUser {
  final int rank;
  final String name;
  final int xp;
  final int streak;
  final String avatar;
  final String movement;
  final List<String> badges;
  final String userId;
  final int level;
  final bool isCurrentUser;

  const _LeaderboardUiUser({
    required this.rank,
    required this.name,
    required this.xp,
    required this.streak,
    required this.avatar,
    required this.movement,
    required this.badges,
    required this.userId,
    required this.level,
    required this.isCurrentUser,
  });

  factory _LeaderboardUiUser.fromMock(
    _LeaderboardMockUser user, {
    required bool isCurrentUser,
  }) {
    return _LeaderboardUiUser(
      rank: user.rank,
      name: user.name,
      xp: user.xp,
      streak: user.streak,
      avatar: user.avatar,
      movement: user.movement,
      badges: user.badges,
      userId: 'mock_${user.rank}',
      level: user.rank + 5,
      isCurrentUser: isCurrentUser,
    );
  }
}
