import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shimmer/shimmer.dart';
import 'package:provider/provider.dart';

import '../../services/course_summary_service.dart';
import '../../providers/gamification_provider.dart';
import 'package:emolearn/services/my_learning_service.dart';

class CourseSummaryBottomSheet extends StatefulWidget {
  final String courseId;
  final String userId;
  final String language;
  final CourseSummaryData? initialSummary;
  final bool forceRegenerate;
  final VoidCallback? onLoaded;
  final VoidCallback? onError;
  final String? myLearningCourseId;
  final Map<String, dynamic>? myLearningCourseData;

  const CourseSummaryBottomSheet({
    super.key,
    required this.courseId,
    required this.userId,
    this.language = 'en',
    this.initialSummary,
    this.forceRegenerate = false,
    this.onLoaded,
    this.onError,
    this.myLearningCourseId,
    this.myLearningCourseData,
  });

  @override
  State<CourseSummaryBottomSheet> createState() =>
      _CourseSummaryBottomSheetState();
}

class _CourseSummaryBottomSheetState extends State<CourseSummaryBottomSheet> {
  CourseSummaryData? _summary;
  bool _loading = true;
  bool _showAllConcepts = false;
  String? _errorMessage;
  late final DateTime _openedAt;

  @override
  void initState() {
    super.initState();
    _openedAt = DateTime.now();
    // Record that summary was opened (best-effort)
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await MyLearningService.instance.recordSummaryOpened(
          userId: widget.userId,
          courseId: widget.myLearningCourseId ?? widget.courseId,
          courseData: widget.myLearningCourseData,
        );
      } catch (e) {
        debugPrint('MyLearning recordSummaryOpened error: $e');
      }
    });
    if (widget.initialSummary != null) {
      _summary = widget.initialSummary;
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onLoaded?.call();
      });
    } else {
      _loadSummary(forceRegenerate: widget.forceRegenerate);
    }
  }

  @override
  void dispose() {
    // Stop the learning session timer
    try {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).stopQuizSession();
    } catch (e) {
      debugPrint('Error stopping quiz session: $e');
    }

    // Record elapsed time spent on summary (best-effort)
    try {
      final elapsed = DateTime.now().difference(_openedAt).inSeconds;
      if (elapsed > 0) {
        MyLearningService.instance.recordSummaryElapsed(
          userId: widget.userId,
          courseId: widget.myLearningCourseId ?? widget.courseId,
          elapsedSeconds: elapsed,
          courseData: widget.myLearningCourseData,
        );
      }
    } catch (e) {
      debugPrint('MyLearning recordSummaryElapsed error: $e');
    }
    super.dispose();
  }

  Future<void> _loadSummary({bool forceRegenerate = false}) async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final summary = await CourseSummaryService.instance.fetchSummary(
        courseId: widget.courseId,
        userId: widget.userId,
        language: widget.language,
        forceRegenerate: forceRegenerate,
      );

      if (!mounted) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
      widget.onLoaded?.call();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = "Couldn't generate summary. Please try again.";
      });
      widget.onError?.call();
    }
  }

  Color _difficultyDot(String value) {
    switch (value.toLowerCase()) {
      case 'green':
        return const Color(0xFF41D47D);
      case 'red':
        return const Color(0xFFFF6B6B);
      case 'yellow':
      default:
        return const Color(0xFFFFC94D);
    }
  }

  String _readTimeLabel(int seconds) {
    if (seconds < 60) {
      return '< 1 min read';
    }
    final minutes = (seconds / 60).ceil();
    return '⏱ $minutes min read';
  }

  String _summaryShareText(CourseSummaryData summary) {
    final buffer = StringBuffer();
    buffer.writeln('${summary.emoji} ${summary.title}');
    buffer.writeln();
    for (final concept in summary.cheatsheet.keyConcepts) {
      buffer.writeln('${concept.term}: ${concept.definition}');
    }
    buffer.writeln();
    buffer.writeln(summary.cheatsheet.takeaway);
    return buffer.toString();
  }

  Future<void> _copySummary() async {
    final summary = _summary;
    if (summary == null) return;
    await Clipboard.setData(ClipboardData(text: _summaryShareText(summary)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Summary copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF1E1B2E),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: SafeArea(
              top: false,
              child: _loading
                  ? _buildLoadingState(scrollController)
                  : _errorMessage != null
                  ? _buildErrorState()
                  : _buildSummaryState(scrollController),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader({required CourseSummaryData summary}) {
    final difficulty = _difficultyDot(
      summary.difficultyColor.isEmpty ? 'yellow' : summary.difficultyColor,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF6C63FF), Color(0xFF43E6C5)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: Text(
                summary.emoji,
                style: GoogleFonts.poppins(fontSize: 28),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        summary.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: difficulty,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _readTimeLabel(summary.estimatedReadTimeSeconds),
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _copySummary,
            icon: const Icon(Icons.share_outlined, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryState(ScrollController scrollController) {
    final summary = _summary!;
    final concepts = summary.cheatsheet.keyConcepts;
    final visibleConcepts = _showAllConcepts
        ? concepts
        : concepts.take(6).toList();

    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(summary: summary),
          const SizedBox(height: 16),
          _sectionTitle('Key Concepts', Icons.lightbulb_outline),
          const SizedBox(height: 10),
          ...visibleConcepts.map(
            (concept) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _flashcard(concept.term, concept.definition),
            ),
          ),
          if (concepts.length > 6)
            Center(
              child: TextButton(
                onPressed: () {
                  setState(() {
                    _showAllConcepts = !_showAllConcepts;
                  });
                },
                child: Text(
                  _showAllConcepts ? 'Show less' : 'Show more',
                  style: GoogleFonts.poppins(
                    color: const Color(0xFF43E6C5),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          _divider(),
          const SizedBox(height: 14),
          _sectionTitle('Must Know Rules', Icons.warning_amber_rounded),
          const SizedBox(height: 8),
          ...summary.cheatsheet.mustKnowRules.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ruleRow(entry.key + 1, entry.value),
            ),
          ),
          const SizedBox(height: 8),
          _divider(),
          const SizedBox(height: 14),
          _sectionTitle('Quick Tips', Icons.tips_and_updates_outlined),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: summary.cheatsheet.quickTips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final tip = summary.cheatsheet.quickTips[index];
                return _tipChip(tip);
              },
            ),
          ),
          if (summary.cheatsheet.keyFormulaOrSyntax.isNotEmpty) ...[
            const SizedBox(height: 16),
            _divider(),
            const SizedBox(height: 14),
            _sectionTitle('Formula / Syntax', Icons.code),
            const SizedBox(height: 10),
            ...summary.cheatsheet.keyFormulaOrSyntax.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _codeBlock(item.label, item.value),
              ),
            ),
          ],
          const SizedBox(height: 16),
          _takeawayBox(summary.cheatsheet.takeaway),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: summary.sectionsCovered
                .map(
                  (item) => Chip(
                    label: Text(
                      item,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                    backgroundColor: const Color(0xFF2B2742),
                    side: BorderSide.none,
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: const Color(0xFFFF6B6B).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline,
                color: Color(0xFFFF6B6B),
                size: 42,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _errorMessage ?? "Couldn't generate summary. Please try again.",
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 15,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => _loadSummary(forceRegenerate: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Retry',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(ScrollController scrollController) {
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLoadingHeader(),
          const SizedBox(height: 16),
          _buildLoadingSection(titleWidth: 180),
          const SizedBox(height: 14),
          _buildLoadingSection(titleWidth: 150),
          const SizedBox(height: 14),
          _buildLoadingSection(titleWidth: 130),
        ],
      ),
    );
  }

  Widget _buildLoadingHeader() {
    return Shimmer.fromColors(
      baseColor: const Color(0xFF2E2944),
      highlightColor: const Color(0xFF423B61),
      child: Container(
        height: 132,
        decoration: BoxDecoration(
          color: const Color(0xFF2A263D),
          borderRadius: BorderRadius.circular(24),
        ),
      ),
    );
  }

  Widget _buildLoadingSection({required double titleWidth}) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFF2E2944),
      highlightColor: const Color(0xFF423B61),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: titleWidth,
            height: 18,
            decoration: BoxDecoration(
              color: const Color(0xFF2A263D),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(height: 12),
          ...List.generate(
            3,
            (index) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFF2A263D),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF43E6C5)),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _flashcard(String term, String definition) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF2A263D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF43E6C5),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  term,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  definition,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    height: 1.4,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ruleRow(int index, String rule) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: const Color(0xFFFFC94D).withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '$index',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: const Color(0xFFFFC94D),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xFFFFC94D),
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            rule,
            style: GoogleFonts.poppins(
              fontSize: 13,
              height: 1.45,
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _tipChip(String tip) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF43E6C5).withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: const Color(0xFF43E6C5).withValues(alpha: 0.25),
        ),
      ),
      child: Center(
        child: Text(
          tip,
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: const Color(0xFFB9FFF3),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _codeBlock(String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF171525),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF43E6C5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 12,
              height: 1.45,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _takeawayBox(String takeaway) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF26223A),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF6C63FF).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Takeaway',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF43E6C5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '“$takeaway”',
            style: GoogleFonts.poppins(
              fontSize: 13,
              height: 1.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() {
    return Divider(color: Colors.white.withValues(alpha: 0.07), height: 1);
  }
}
