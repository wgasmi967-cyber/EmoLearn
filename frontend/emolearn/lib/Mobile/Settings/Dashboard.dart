import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────
// DATA MODELS
// Replace these with your actual Firebase / API data later.
// ─────────────────────────────────────────────────────────────

/// A single badge. [isUnlocked] controls blur vs clear display.
class BadgeItem {
  final String emoji;
  final String label;
  final bool isUnlocked;
  const BadgeItem({
    required this.emoji,
    required this.label,
    required this.isUnlocked,
  });
}

/// One day in the weekly streak.
enum StreakStatus { hit, partial, missed, upcoming }

class StreakDay {
  final String dayName;
  final StreakStatus status;
  const StreakDay({required this.dayName, required this.status});
}

/// A course the user is currently taking or has finished.
class CourseProgress {
  final String emoji;
  final String name;
  final double progress; // 0.0 – 1.0
  const CourseProgress({
    required this.emoji,
    required this.name,
    required this.progress,
  });
}

/// A single entry in the points log.
class PointEntry {
  final String source;
  final int amount;
  const PointEntry({required this.source, required this.amount});
}

/// Affect/emotion percentage (0–100).
class AffectItem {
  final String label;
  final int percent;
  final Color color;
  const AffectItem({
    required this.label,
    required this.percent,
    required this.color,
  });
}

/// A moment of peak confusion in a lesson.
class ConfusionPeak {
  final String location;
  final String level; // "Low" | "High" | "Critical"
  const ConfusionPeak({required this.location, required this.level});
}

// ─────────────────────────────────────────────────────────────
// DASHBOARD WIDGET
// ─────────────────────────────────────────────────────────────

class Dashboard extends StatelessWidget {
  const Dashboard({super.key});

  // ── Overview stats ──────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/stats/
  static const int coursesDone = 7;
  static const int coursesInProgress = 3;
  static const int activeStreakDays = 14;
  static const int totalPoints = 4820;
  static const int pointsThisWeek = 320;

  // ── Rank ────────────────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/stats/rank
  static const String rankLabel = 'Gold II';
  static const double rankProgress = 0.68; // 0.0–1.0 toward next rank
  static const int pointsToNextRank = 180;
  static const String nextRankLabel = 'Platinum';

  // ── Badges ──────────────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/badges/
  static const List<BadgeItem> badges = [
    BadgeItem(emoji: '🏆', label: 'First finish', isUnlocked: true),
    BadgeItem(emoji: '🔥', label: '7-day streak', isUnlocked: true),
    BadgeItem(emoji: '⭐', label: 'Top scorer', isUnlocked: true),
    BadgeItem(emoji: '🧠', label: 'Mind master', isUnlocked: false),
    BadgeItem(emoji: '💎', label: 'Platinum', isUnlocked: false),
    BadgeItem(emoji: '🚀', label: 'Speed run', isUnlocked: false),
    BadgeItem(emoji: '📚', label: '10 courses', isUnlocked: false),
    BadgeItem(emoji: '🎯', label: 'Perfect score', isUnlocked: false),
    BadgeItem(emoji: '🌟', label: 'Rising star', isUnlocked: false),
  ];

  // ── Weekly streak ───────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/streaks/{date}
  static const List<StreakDay> weekStreak = [
    StreakDay(dayName: 'Mon', status: StreakStatus.hit),
    StreakDay(dayName: 'Tue', status: StreakStatus.hit),
    StreakDay(dayName: 'Wed', status: StreakStatus.hit),
    StreakDay(dayName: 'Thu', status: StreakStatus.partial),
    StreakDay(dayName: 'Fri', status: StreakStatus.missed),
    StreakDay(dayName: 'Sat', status: StreakStatus.upcoming),
    StreakDay(dayName: 'Sun', status: StreakStatus.upcoming),
  ];

  // ── Courses in progress ─────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/courses/
  static const List<CourseProgress> courses = [
    CourseProgress(emoji: '📐', name: 'Algebra Fundamentals', progress: 0.82),
    CourseProgress(emoji: '🔬', name: 'Physics — Motion', progress: 0.45),
    CourseProgress(emoji: '🌍', name: 'World History', progress: 0.20),
  ];

  // ── Points breakdown ─────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/points_log/
  static const List<PointEntry> pointsLog = [
    PointEntry(source: 'Assignment — Algebra Quiz 3', amount: 150),
    PointEntry(source: 'Daily streak bonus', amount: 50),
    PointEntry(source: 'Course completion — Physics', amount: 300),
    PointEntry(source: 'Peer review submitted', amount: 80),
  ];

  // ── Affect / emotion data ────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/affect_sessions/
  // or call backend GET /student/{uid}/affect-summary
  static final List<AffectItem> affectItems = [
    AffectItem(label: 'Engaged', percent: 78, color: const Color(0xFF639922)),
    AffectItem(label: 'Confident', percent: 65, color: const Color(0xFF7F77DD)),
    AffectItem(label: 'Confused', percent: 34, color: const Color(0xFFEF9F27)),
    AffectItem(
      label: 'Frustrated',
      percent: 18,
      color: const Color(0xFFE24B4A),
    ),
    AffectItem(label: 'Bored', percent: 12, color: const Color(0xFF888780)),
  ];

  // Valence & arousal: backend computes these from raw affect data
  // TODO: call GET /student/{uid}/valence-arousal
  static const double valence = 0.72; // -1 to 1
  static const double arousal = 0.58; // -1 to 1

  // ── Confusion peaks ──────────────────────────────────────────
  // TODO: fetch from Firestore → users/{uid}/affect_sessions/ where confusionPeaks != []
  static const List<ConfusionPeak> confusionPeaks = [
    ConfusionPeak(location: 'Module 3 — Lesson 4', level: 'High'),
    ConfusionPeak(location: 'Quiz 2 — Q7', level: 'Critical'),
    ConfusionPeak(location: 'Module 1 — Intro', level: 'Low'),
  ];

  // ── Engagement heatmap (by weekday 0=Mon…6=Sun) ─────────────
  // TODO: aggregate from Firestore → users/{uid}/streaks/
  // Each value is an engagement intensity 0.0–1.0
  static const List<double> engagementByDay = [
    0.9,
    0.6,
    1.0,
    0.8,
    0.5,
    0.0,
    0.0,
  ];

  // ─────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F0),
      appBar: AppBar(
        title: const Text(
          'My Dashboard',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: Colors.black12, height: 0.5),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sectionTitle('Overview'),
            const SizedBox(height: 8),
            _overviewGrid(),
            const SizedBox(height: 20),

            _sectionTitle('Rank'),
            const SizedBox(height: 8),
            _rankCard(),
            const SizedBox(height: 20),

            _sectionTitle('Badges'),
            const SizedBox(height: 8),
            _badgesGrid(),
            const SizedBox(height: 20),

            _sectionTitle('Weekly Streak'),
            const SizedBox(height: 8),
            _weeklyStreak(),
            const SizedBox(height: 6),
            _streakLegend(),
            const SizedBox(height: 20),

            _sectionTitle('Courses in Progress'),
            const SizedBox(height: 8),
            _coursesList(),
            const SizedBox(height: 20),

            _sectionTitle('Points Breakdown'),
            const SizedBox(height: 8),
            _pointsCard(),
            const SizedBox(height: 20),

            _sectionTitle('Emotion & Affect Tracking'),
            const SizedBox(height: 8),

            // Each emotion widget stands alone, stacked vertically
            _affectBarsCard(),
            const SizedBox(height: 12),
            _valenceArousalCard(),
            const SizedBox(height: 12),
            _engagementHeatmapCard(),
            const SizedBox(height: 12),
            _emotionBarChartCard(),
            const SizedBox(height: 12),
            _confusionPeaksCard(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // SECTION TITLE
  // ─────────────────────────────────────────────────────────────

  Widget _sectionTitle(String title) => Text(
    title.toUpperCase(),
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.8,
      color: Colors.black45,
    ),
  );

  // ─────────────────────────────────────────────────────────────
  // OVERVIEW — 2×2 grid (2 rows of 2 cards)
  // ─────────────────────────────────────────────────────────────

  Widget _overviewGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _metricCard(
                'Courses done',
                '$coursesDone',
                '+2 this month',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                'In progress',
                '$coursesInProgress',
                '2 due this week',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _metricCard(
                'Active streak',
                '$activeStreakDays 🔥',
                'Personal best',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _metricCard(
                'Total points',
                _fmt(totalPoints),
                '+$pointsThisWeek this week',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _metricCard(String label, String value, String sub) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black45),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            style: const TextStyle(fontSize: 11, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // RANK
  // ─────────────────────────────────────────────────────────────

  Widget _rankCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: Row(
        children: [
          // Rank pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEEEDFE),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              rankLabel,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF3C3489),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Progress bar
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: rankProgress,
                minHeight: 8,
                backgroundColor: const Color(0xFFEEEEEE),
                valueColor: const AlwaysStoppedAnimation(Color(0xFF7F77DD)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Next rank hint
          Text(
            '$pointsToNextRank pts → $nextRankLabel',
            style: const TextStyle(fontSize: 11, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // BADGES — 3 columns, 3 rows (locked = blurred)
  // ─────────────────────────────────────────────────────────────

  Widget _badgesGrid() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: badges.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, // 3 columns → 3 rows for 9 badges
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1,
        ),
        itemBuilder: (_, i) => _badgeTile(badges[i]),
      ),
    );
  }

  Widget _badgeTile(BadgeItem badge) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Blur locked badges using ImageFiltered / Opacity trick
        AnimatedOpacity(
          opacity: badge.isUnlocked ? 1.0 : 0.35,
          duration: const Duration(milliseconds: 300),
          child: ColorFiltered(
            // Grayscale matrix for locked badges
            colorFilter: badge.isUnlocked
                ? const ColorFilter.mode(Colors.transparent, BlendMode.multiply)
                : const ColorFilter.matrix([
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0.2126,
                    0.7152,
                    0.0722,
                    0,
                    0,
                    0,
                    0,
                    0,
                    1,
                    0,
                  ]),
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: badge.isUnlocked
                    ? const Color(0xFFEAF3DE)
                    : const Color(0xFFF1EFE8),
                border: Border.all(
                  color: badge.isUnlocked
                      ? const Color(0xFF639922)
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Center(
                child: Text(badge.emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          badge.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 10,
            color: badge.isUnlocked ? Colors.black54 : Colors.black26,
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────
  // WEEKLY STREAK
  // ─────────────────────────────────────────────────────────────

  Widget _weeklyStreak() {
    return Row(
      children: weekStreak
          .map((day) => Expanded(child: _streakDayTile(day)))
          .toList(),
    );
  }

  Widget _streakDayTile(StreakDay day) {
    // Color scheme per status
    final bg = _streakBg(day.status);
    final barColor = _streakBarColor(day.status);
    final labelColor = _streakLabelColor(day.status);
    final symbol = _streakSymbol(day.status);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            day.dayName,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: labelColor,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: 32,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: Text(symbol, style: TextStyle(fontSize: 12, color: bg)),
            ),
          ),
        ],
      ),
    );
  }

  Color _streakBg(StreakStatus s) {
    switch (s) {
      case StreakStatus.hit:
        return const Color(0xFFEAF3DE);
      case StreakStatus.partial:
        return const Color(0xFFFAEEDA);
      case StreakStatus.missed:
        return const Color(0xFFFCEBEB);
      case StreakStatus.upcoming:
        return const Color(0xFFF1EFE8);
    }
  }

  Color _streakBarColor(StreakStatus s) {
    switch (s) {
      case StreakStatus.hit:
        return const Color(0xFF639922);
      case StreakStatus.partial:
        return const Color(0xFFEF9F27);
      case StreakStatus.missed:
        return const Color(0xFFE24B4A);
      case StreakStatus.upcoming:
        return const Color(0xFFD3D1C7);
    }
  }

  Color _streakLabelColor(StreakStatus s) {
    switch (s) {
      case StreakStatus.hit:
        return const Color(0xFF3B6D11);
      case StreakStatus.partial:
        return const Color(0xFF854F0B);
      case StreakStatus.missed:
        return const Color(0xFFA32D2D);
      case StreakStatus.upcoming:
        return Colors.black38;
    }
  }

  String _streakSymbol(StreakStatus s) {
    switch (s) {
      case StreakStatus.hit:
        return '✓';
      case StreakStatus.partial:
        return '~';
      case StreakStatus.missed:
        return '✕';
      case StreakStatus.upcoming:
        return '–';
    }
  }

  Widget _streakLegend() {
    const items = [
      ('Goal hit', Color(0xFF3B6D11)),
      ('Partial', Color(0xFF854F0B)),
      ('Missed', Color(0xFFA32D2D)),
      ('Upcoming', Colors.black38),
    ];
    return Wrap(
      spacing: 12,
      children: items
          .map(
            (e) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: e.$2,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 4),
                Text(e.$1, style: TextStyle(fontSize: 11, color: e.$2)),
              ],
            ),
          )
          .toList(),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // COURSES IN PROGRESS
  // ─────────────────────────────────────────────────────────────

  Widget _coursesList() {
    return Column(children: courses.map((c) => _courseItem(c)).toList());
  }

  Widget _courseItem(CourseProgress course) {
    // Color progress bar based on completion
    final barColor = course.progress > 0.7
        ? const Color(0xFF639922)
        : course.progress > 0.4
        ? const Color(0xFFEF9F27)
        : const Color(0xFFE24B4A);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: Row(
        children: [
          Text(course.emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: course.progress,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFEEEEEE),
                    valueColor: AlwaysStoppedAnimation(barColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${(course.progress * 100).round()}%',
            style: const TextStyle(fontSize: 12, color: Colors.black45),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // POINTS BREAKDOWN
  // ─────────────────────────────────────────────────────────────

  Widget _pointsCard() {
    final total = pointsLog.fold(0, (sum, e) => sum + e.amount);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: Column(
        children: [
          ...pointsLog.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      e.source,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  Text(
                    '+${e.amount}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF639922),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 16, thickness: 0.5),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Total',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${_fmt(total)} pts',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF639922),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // EMOTION WIDGETS — each one is a standalone card
  // ─────────────────────────────────────────────────────────────

  // 1. Average affect bars
  Widget _affectBarsCard() {
    return _emotionCard(
      title: 'Avg affect this week',
      child: Column(
        children: affectItems
            .map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 72,
                      child: Text(
                        a.label,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: a.percent / 100,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFEEEEEE),
                          valueColor: AlwaysStoppedAnimation(a.color),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 30,
                      child: Text(
                        '${a.percent}%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black38,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  // 2. Valence & arousal
  Widget _valenceArousalCard() {
    return _emotionCard(
      title: 'Valence & arousal',
      child: Column(
        children: [
          _affectBarRow('Valence', valence, const Color(0xFF7F77DD)),
          const SizedBox(height: 8),
          _affectBarRow('Arousal', arousal, const Color(0xFFD4537E)),
          const SizedBox(height: 8),
          // Small explanation
          const Text(
            'Valence = positive/negative mood. Arousal = energy/excitement.',
            style: TextStyle(fontSize: 11, color: Colors.black38),
          ),
        ],
      ),
    );
  }

  Widget _affectBarRow(String label, double value, Color color) {
    // value is -1 to 1, map to 0–1 for the bar
    final normalized = (value + 1) / 2;
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: normalized,
              minHeight: 7,
              backgroundColor: const Color(0xFFEEEEEE),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Text(
            value.toStringAsFixed(2),
            style: const TextStyle(fontSize: 11, color: Colors.black38),
          ),
        ),
      ],
    );
  }

  // 3. Engagement heatmap by day
  Widget _engagementHeatmapCard() {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return _emotionCard(
      title: 'Engagement heatmap — this week',
      child: Column(
        children: [
          Row(
            children: List.generate(
              7,
              (i) => Expanded(
                child: Center(
                  child: Text(
                    days[i],
                    style: const TextStyle(fontSize: 10, color: Colors.black38),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(7, (i) {
              final intensity = engagementByDay[i];
              final color = intensity == 0
                  ? const Color(0xFFEEEEEE)
                  : Color.lerp(
                      const Color(0xFFC0DD97),
                      const Color(0xFF27500A),
                      intensity,
                    )!;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          // Legend
          Row(
            children: [
              const Text(
                'Low',
                style: TextStyle(fontSize: 10, color: Colors.black38),
              ),
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    gradient: const LinearGradient(
                      colors: [Color(0xFFC0DD97), Color(0xFF27500A)],
                    ),
                  ),
                ),
              ),
              const Text(
                'High',
                style: TextStyle(fontSize: 10, color: Colors.black38),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4. Emotion distribution bar chart
  Widget _emotionBarChartCard() {
    final maxPct = affectItems
        .map((a) => a.percent)
        .reduce((a, b) => a > b ? a : b);
    return _emotionCard(
      title: 'Emotion distribution during lessons',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: affectItems.map((a) {
          final barH = 80.0 * a.percent / maxPct;
          return Expanded(
            child: Column(
              children: [
                Container(
                  height: barH,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: a.color,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 9, color: Colors.black45),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // 5. Confusion peaks
  Widget _confusionPeaksCard() {
    return _emotionCard(
      title: 'Peak confusion moments',
      child: Column(
        children: confusionPeaks.map((peak) {
          final pillColor = _confusionPillColor(peak.level);
          final textColor = _confusionTextColor(peak.level);
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    peak.location,
                    style: const TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    peak.level,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Color _confusionPillColor(String level) {
    switch (level) {
      case 'Critical':
        return const Color(0xFFFCEBEB);
      case 'High':
        return const Color(0xFFFAEEDA);
      default:
        return const Color(0xFFEAF3DE);
    }
  }

  Color _confusionTextColor(String level) {
    switch (level) {
      case 'Critical':
        return const Color(0xFFA32D2D);
      case 'High':
        return const Color(0xFF854F0B);
      default:
        return const Color(0xFF3B6D11);
    }
  }

  // ─────────────────────────────────────────────────────────────
  // SHARED EMOTION CARD WRAPPER
  // ─────────────────────────────────────────────────────────────

  Widget _emotionCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────

  /// Format large numbers with a comma separator.
  String _fmt(int n) {
    return n.toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
  }
}
