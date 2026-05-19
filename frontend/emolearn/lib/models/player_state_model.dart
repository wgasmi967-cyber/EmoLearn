import 'package:cloud_firestore/cloud_firestore.dart';

class PlayerStateModel {
  final String userId;
  final int xpTotal;
  final int currentStreak;
  final int total_study_minutes;
  final String? lastActiveDate;
  final int totalQuestionsAnswered;
  final int totalCorrectAnswers;

  PlayerStateModel({
    required this.userId,
    this.xpTotal = 0,
    this.currentStreak = 0,
    this.total_study_minutes = 0,
    this.lastActiveDate,
    this.totalQuestionsAnswered = 0,
    this.totalCorrectAnswers = 0,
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
      total_study_minutes: data['total_study_minutes'] ?? 0,
      lastActiveDate: data['last_active_date'],
      totalQuestionsAnswered: data['total_questions_answered'] ?? 0,
      totalCorrectAnswers: data['total_correct_answers'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'user_id': userId,
      'xp_total': xpTotal,
      'current_streak': currentStreak,
      'total_study_minutes': total_study_minutes,
      'last_active_date': lastActiveDate,
      'total_questions_answered': totalQuestionsAnswered,
      'total_correct_answers': totalCorrectAnswers,
    };
  }
}
