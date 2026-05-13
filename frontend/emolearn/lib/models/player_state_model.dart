import 'package:cloud_firestore/cloud_firestore.dart';

class PlayerStateModel {
  final String userId;
  final int xpTotal;
  final int level;
  final int currentStreak;
  final double accuracy;
  final int total_study_minutes;
  final String? lastLoginDate;

  PlayerStateModel({
    required this.userId,
    this.xpTotal = 0,
    this.level = 1,
    this.currentStreak = 0,
    this.accuracy = 0.0,
    this.total_study_minutes = 0,
    this.lastLoginDate,
  });

  factory PlayerStateModel.fromFirestore(Map<String, dynamic> data) {
    // Note: Backend uses 'consecutive_correct' and other fields.
    // We'll calculate accuracy locally or fetch from KS if available.
    return PlayerStateModel(
      userId: data['user_id'] ?? '',
      xpTotal: data['xp_total'] ?? 0,
      level: data['level'] ?? 1,
      currentStreak: data['current_streak'] ?? 0,
      total_study_minutes: data['total_study_minutes'] ?? 0,
      lastLoginDate: data['last_login_date'],
      // Fallback for accuracy if not directly in PlayerState
      accuracy: data['accuracy']?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'user_id': userId,
      'xp_total': xpTotal,
      'level': level,
      'current_streak': currentStreak,
      'total_study_minutes': total_study_minutes,
      'last_login_date': lastLoginDate,
      'accuracy': accuracy,
    };
  }
}
