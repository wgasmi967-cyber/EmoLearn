class PlayerStateModel {
  final String userId;
  final int xpTotal;
  final int currentStreak;
  final int totalStudyMinutes;
  final String? lastActiveDate;
  final int totalQuestionsAnswered;
  final int totalCorrectAnswers;

  final int coinBalance;
  final int coinLifetimeEarned;
  final List<String> ownedEncouragementPackIds;
  final String activeEncouragementPackId;
  final List<String> ownedAvatarPresetIds;
  final int extraHintCredits;

  PlayerStateModel({
    required this.userId,
    this.xpTotal = 0,
    this.currentStreak = 0,
    this.totalStudyMinutes = 0,
    this.lastActiveDate,
    this.totalQuestionsAnswered = 0,
    this.totalCorrectAnswers = 0,
    this.coinBalance = 0,
    this.coinLifetimeEarned = 0,
    this.ownedEncouragementPackIds = const [
      "classic_coach",
      "focus_pulse",
      "streak_sparks",
      "calm_reset",
    ],
    this.activeEncouragementPackId = "classic_coach",
    this.ownedAvatarPresetIds = const ["boy1", "boy2", "girl1", "girl2"],
    this.extraHintCredits = 0,
  });

  double get accuracy => totalQuestionsAnswered > 0
      ? (totalCorrectAnswers / totalQuestionsAnswered)
      : 0.0;

  int get level => (xpTotal / 500).floor() + 1;

  double get levelProgress => (xpTotal % 500) / 500;

  String get rank {
    if (level < 5) return 'Explorer';
    if (level < 10) return 'Scholar';
    if (level < 20) return 'Master';
    return 'Grandmaster';
  }

  factory PlayerStateModel.fromFirestore(Map<String, dynamic> data) {
    return PlayerStateModel(
      userId: data['user_id'] ?? '',
      xpTotal: data['xp_total'] ?? 0,
      currentStreak: data['current_streak'] ?? 0,
      totalStudyMinutes: data['total_study_minutes'] ?? 0,
      lastActiveDate: data['last_active_date'],
      totalQuestionsAnswered: data['total_questions_answered'] ?? 0,
      totalCorrectAnswers: data['total_correct_answers'] ?? 0,
      coinBalance: data['coin_balance'] ?? 0,
      coinLifetimeEarned: data['coin_lifetime_earned'] ?? 0,
      ownedEncouragementPackIds: List<String>.from(
        data['owned_encouragement_pack_ids'] ??
            ["classic_coach", "focus_pulse", "streak_sparks", "calm_reset"],
      ),
      activeEncouragementPackId:
          data['active_encouragement_pack_id'] ?? "classic_coach",
      ownedAvatarPresetIds: List<String>.from(
        data['owned_avatar_preset_ids'] ?? ["boy1", "boy2", "girl1", "girl2"],
      ),
      extraHintCredits: data['extra_hint_credits'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'user_id': userId,
      'xp_total': xpTotal,
      'current_streak': currentStreak,
      'total_study_minutes': totalStudyMinutes,
      'last_active_date': lastActiveDate,
      'total_questions_answered': totalQuestionsAnswered,
      'total_correct_answers': totalCorrectAnswers,
      'coin_balance': coinBalance,
      'coin_lifetime_earned': coinLifetimeEarned,
      'owned_encouragement_pack_ids': ownedEncouragementPackIds,
      'active_encouragement_pack_id': activeEncouragementPackId,
      'owned_avatar_preset_ids': ownedAvatarPresetIds,
      'extra_hint_credits': extraHintCredits,
    };
  }
}
