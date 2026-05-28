import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';

import '../../services/course_flashcard_service.dart';
import '../../providers/gamification_provider.dart';
import 'package:emolearn/services/my_learning_service.dart';

class FlashcardsScreen extends StatefulWidget {
  final String courseId;
  final String courseTitle;
  final String language;
  final String difficulty;
  final FlashcardDeckData? initialDeck;
  final bool forceRegenerate;
  final bool syncProgress;
  final String? myLearningCourseId;
  final Map<String, dynamic>? myLearningCourseData;

  const FlashcardsScreen({
    super.key,
    required this.courseId,
    required this.courseTitle,
    this.language = 'en',
    this.difficulty = 'medium',
    this.initialDeck,
    this.forceRegenerate = false,
    this.syncProgress = true,
    this.myLearningCourseId,
    this.myLearningCourseData,
  });

  @override
  State<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends State<FlashcardsScreen>
    with SingleTickerProviderStateMixin {
  FlashcardDeckData? _deck;
  bool _loading = true;
  bool _starting = false;
  bool _resumeAvailable = false;
  String? _errorMessage;
  bool _showHint = false;
  int _currentIndex = 0;
  bool _sessionCompleted = false;
  bool _sessionStarted = false;
  bool _reviewOnlyWeak = false;
  List<int> _weakReviewIds = [];
  List<int> _knownCards = [];
  List<int> _sessionCardIds = [];
  List<FlashcardData> _sessionCards = [];
  Offset _dragOffset = Offset.zero;
  bool _isDragging = false;
  bool _showFront = true;
  String? _statusMessage;
  bool _syncBusy = false;

  late final AnimationController _flipController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 10000),
  );

  static const Duration _storageFlushDelay = Duration(milliseconds: 1000);
  Timer? _persistDebounce;

  String get _storageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    return 'flashcards_session_${widget.courseId}_$uid';
  }

  @override
  void initState() {
    super.initState();
    _flipController.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        if (mounted) {
          setState(() {
            _showFront = status == AnimationStatus.dismissed;
          });
        }
      }
    });
    _bootstrap();
  }

  @override
  void dispose() {
    _persistNow();
    _persistDebounce?.cancel();
    _flipController.dispose();
    // Stop the learning session timer
    try {
      Provider.of<GamificationProvider>(
        context,
        listen: false,
      ).stopQuizSession();
    } catch (e) {
      debugPrint('Error stopping quiz session: $e');
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);
    if (saved != null) {
      try {
        final decoded = jsonDecode(saved);
        if (decoded is Map<String, dynamic>) {
          _resumeAvailable =
              decoded['sessionCompleted'] == false &&
              (decoded['sessionStarted'] == true);
        }
      } catch (_) {}
    }

    if (widget.initialDeck != null) {
      _deck = widget.initialDeck;
      _loading = false;
      _applyLoadedDeck(widget.initialDeck!);
      return;
    }

    await _loadDeck();
  }

  Future<void> _loadDeck({bool forceRegenerate = false}) async {
    setState(() {
      _loading = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw const FlashcardServiceException('Please sign in first.');
      }

      final deck = await CourseFlashcardService.instance.fetchFlashcards(
        courseId: widget.courseId,
        userId: currentUser.uid,
        language: widget.language,
        difficulty: widget.difficulty,
        forceRegenerate: forceRegenerate,
      );

      if (!mounted) return;
      setState(() {
        _deck = deck;
        _loading = false;
      });
      _applyLoadedDeck(deck);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e is TimeoutException
            ? 'Flashcards generation timed out after 2 minutes. Please try again.'
            : e.toString();
      });
    }
  }

  void _applyLoadedDeck(FlashcardDeckData deck) {
    _sessionCards = deck.flashcards;
    _sessionCardIds = deck.flashcards.map((card) => card.id).toList();
    _currentIndex = 0;
    _sessionCompleted = false;
    _knownCards = [];
    _sessionStarted = false;
    _showFront = true;
    _dragOffset = Offset.zero;
    _reviewOnlyWeak = false;
    _weakReviewIds = [];
    _showHint = false;
    _statusMessage = null;
    _restoreSessionIfAvailable();
    _persistNow();
  }

  Future<void> _restoreSessionIfAvailable() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);
    if (saved == null) return;

    try {
      final decoded = jsonDecode(saved);
      if (decoded is! Map<String, dynamic>) return;

      final completed = decoded['sessionCompleted'] == true;
      if (completed) return;

      final savedDeck = decoded['deck'] as List? ?? const [];
      if (savedDeck.isEmpty) return;

      final cards = savedDeck
          .whereType<Map>()
          .map(
            (item) => FlashcardData.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();

      if (cards.isEmpty) return;

      if (!mounted) return;
      setState(() {
        _sessionCards = cards;
        _currentIndex = int.tryParse(decoded['currentIndex'].toString()) ?? 0;
        _knownCards = (decoded['knownCards'] as List? ?? const [])
            .map((item) => int.tryParse(item.toString()) ?? 0)
            .where((item) => item > 0)
            .toSet()
            .toList();
        _sessionCompleted = false;
        _sessionStarted = true;
        _resumeAvailable = true;
        _showFront = true;
        _showHint = false;
        _weakReviewIds = [];
      });
    } catch (_) {}
  }

  void _schedulePersist({bool syncBackend = true}) {
    _persistDebounce?.cancel();
    _persistDebounce = Timer(_storageFlushDelay, () {
      _persistNow(syncBackend: syncBackend);
    });
  }

  Future<void> _persistNow({bool syncBackend = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final currentUser = FirebaseAuth.instance.currentUser;
    final deck = _deck;
    if (deck == null || currentUser == null) return;

    final payload = {
      'courseId': widget.courseId,
      'userId': currentUser.uid,
      'courseTitle': widget.courseTitle,
      'deck': _sessionCards.map((card) => card.toJson()).toList(),
      'currentIndex': _currentIndex,
      'knownCards': _uniqueKnownCards,
      'learningCards': _pendingLearningCardIds,
      'sessionCompleted': _sessionCompleted,
      'sessionStarted': _sessionStarted,
      'totalCards': deck.totalCards,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    await prefs.setString(_storageKey, jsonEncode(payload));

    if (!widget.syncProgress || !syncBackend || _syncBusy) return;
    _syncBusy = true;
    try {
      await CourseFlashcardService.instance.saveProgress(
        courseId: widget.courseId,
        userId: currentUser.uid,
        payload: FlashcardProgressPayload(
          knownCards: _uniqueKnownCards,
          learningCards: _pendingLearningCardIds,
          sessionCompleted: _sessionCompleted,
          totalCardsReviewed:
              _uniqueKnownCards.length + _pendingLearningCardIds.length,
          totalCards: deck.totalCards,
        ),
      );
    } catch (_) {
      // Local progress is still preserved.
    } finally {
      _syncBusy = false;
    }
  }

  FlashcardDeckData? get _deckData => _deck;

  List<int> get _uniqueKnownCards => _knownCards.toSet().toList();

  int get _knownCount => _uniqueKnownCards.length;

  List<int> get _pendingLearningCardIds {
    final knownSet = _uniqueKnownCards.toSet();
    return _sessionCards
        .map((card) => card.id)
        .where((cardId) => !knownSet.contains(cardId))
        .toList();
  }

  List<FlashcardData> get _activeCards {
    if (_reviewOnlyWeak) {
      final weakIds =
          (_weakReviewIds.isNotEmpty ? _weakReviewIds : _pendingLearningCardIds)
              .toSet();
      return _sessionCards.where((card) => weakIds.contains(card.id)).toList();
    }
    return _sessionCards;
  }

  FlashcardData? get _currentCard {
    final cards = _activeCards;
    if (cards.isEmpty || _currentIndex < 0 || _currentIndex >= cards.length) {
      return null;
    }
    return cards[_currentIndex];
  }

  int get _deckLength => _activeCards.length;

  void _startSession({bool resume = false}) {
    final deck = _deckData;
    if (deck == null || deck.totalCards == 0) return;

    setState(() {
      _starting = true;
      _statusMessage = null;
      _sessionCompleted = false;
      _sessionStarted = true;
      if (!resume) {
        _currentIndex = 0;
        _knownCards = [];
      }
      _showFront = true;
      _dragOffset = Offset.zero;
      _reviewOnlyWeak = false;
    });

    Future.delayed(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      setState(() => _starting = false);
      _schedulePersist();
    });
  }

  void _restartAll() {
    setState(() {
      _currentIndex = 0;
      _knownCards = [];
      _sessionCompleted = false;
      _sessionStarted = true;
      _showFront = true;
      _showHint = false;
      _weakReviewIds = [];
      _reviewOnlyWeak = false;
      _dragOffset = Offset.zero;
      _statusMessage = null;
    });
    _schedulePersist();
  }

  void _retryWeak() {
    final weakIds = _pendingLearningCardIds;
    if (weakIds.isEmpty) return;
    setState(() {
      _weakReviewIds = List<int>.from(weakIds);
      _reviewOnlyWeak = true;
      _currentIndex = 0;
      _showFront = true;
      _showHint = false;
      _dragOffset = Offset.zero;
      _statusMessage = null;
      _sessionCompleted = false;
      _sessionStarted = true;
    });
    _schedulePersist();
  }

  Future<void> _completeSession() async {
    final deck = _deckData;
    final currentUser = FirebaseAuth.instance.currentUser;
    if (deck == null || currentUser == null) return;

    setState(() {
      _sessionCompleted = true;
      _sessionStarted = true;
      _statusMessage = 'Session complete';
    });
    _persistDebounce?.cancel();
    await _persistNow(syncBackend: true);

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
    if (!mounted) return;

    // Finalize MyLearning flashcard session (best-effort)
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await MyLearningService.instance.finalizeFlashcardSession(
          userId: currentUser.uid,
          courseId: widget.myLearningCourseId ?? widget.courseId,
          cardsSeenInSession: _knownCount,
          totalCardsInDeck: deck.totalCards,
          courseData: widget.myLearningCourseData,
        );
      }
    } catch (e) {
      debugPrint('MyLearning finalizeFlashcardSession error: $e');
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'You earned XP for finishing ${deck.totalCards} flashcards.',
        ),
      ),
    );
  }

  void _flipCard() {
    if (_currentCard == null) return;
    if (_flipController.isAnimating) return;

    if (_showFront) {
      _flipController.forward(from: 0.0);
    } else {
      _flipController.reverse(from: 1.0);
    }
  }

  Future<void> _goToCard(int newIndex, {bool markKnown = false}) async {
    final card = _currentCard;
    final deck = _deckData;
    if (card == null || deck == null) return;

    if (markKnown) {
      if (!_knownCards.contains(card.id)) {
        _knownCards.add(card.id);
      }
    }

    setState(() {
      _statusMessage = markKnown ? 'Marked as known' : null;
      _dragOffset = Offset.zero;
      _showFront = true;
      _showHint = false;
      _currentIndex = newIndex;
    });

    _flipController.reset();

    _schedulePersist();

    if (_currentIndex >= _deckLength) {
      await _completeSession();
    }
  }

  Future<void> _goNext({bool markKnown = false}) async {
    final nextIndex = _currentIndex < _deckLength - 1
        ? _currentIndex + 1
        : _deckLength;
    await _goToCard(nextIndex, markKnown: markKnown);
    // Record a flashcard swipe for MyLearning (best-effort)
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser != null) {
        await MyLearningService.instance.recordFlashcardSwipe(
          userId: currentUser.uid,
          courseId: widget.myLearningCourseId ?? widget.courseId,
          courseData: widget.myLearningCourseData,
        );
      }
    } catch (e) {
      debugPrint('MyLearning recordFlashcardSwipe error: $e');
    }
  }

  Future<void> _goPrevious() async {
    if (_currentIndex <= 0) {
      setState(() {
        _dragOffset = Offset.zero;
        _showFront = true;
        _showHint = false;
      });
      return;
    }
    await _goToCard(_currentIndex - 1);
  }

  void _handleSwipe(DragEndDetails details) {
    if (!_showFront) {
      _goNext();
      return;
    }

    final width = MediaQuery.of(context).size.width;
    final threshold = width * 0.22;

    if (_dragOffset.dx.abs() < threshold) {
      setState(() => _dragOffset = Offset.zero);
      return;
    }

    final isRightSwipe =
        _dragOffset.dx > 0 ||
        (details.primaryVelocity != null && details.primaryVelocity! > 0);

    if (isRightSwipe) {
      _goPrevious();
    } else {
      _goNext();
    }
  }

  String _typeLabel(String? type) {
    switch ((type ?? 'definition').toLowerCase()) {
      case 'true_false':
        return 'TRUE / FALSE';
      case 'fill_blank':
        return 'FILL IN THE BLANK';
      case 'application':
        return 'APPLICATION';
      case 'definition':
      default:
        return 'DEFINITION';
    }
  }

  Color _typeColor(String? type) {
    switch ((type ?? 'definition').toLowerCase()) {
      case 'true_false':
        return const Color(0xFF8E5BFF);
      case 'fill_blank':
        return const Color(0xFFFFA447);
      case 'application':
        return const Color(0xFF43E6C5);
      case 'definition':
      default:
        return const Color(0xFF4F8CFF);
    }
  }

  Color _difficultyColor(String? difficulty) {
    switch ((difficulty ?? 'medium').toLowerCase()) {
      case 'easy':
        return const Color(0xFF31C16F);
      case 'hard':
        return const Color(0xFFFF5D5D);
      case 'medium':
      default:
        return const Color(0xFFF2C94C);
    }
  }

  String _timeLabel(int seconds) {
    final minutes = (seconds / 60).ceil();
    return '⏱ $minutes min study';
  }

  Widget _buildEntryScreen(FlashcardDeckData deck) {
    return OrientationBuilder(
      builder: (context, orientation) {
        final wide = orientation == Orientation.landscape;
        final content = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF43E6C5)],
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Center(
                child: Text(
                  deck.flashcards.isEmpty ? '🃏' : deck.flashcards.first.emoji,
                  style: GoogleFonts.poppins(fontSize: 40),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              deck.title,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF10172A),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${deck.totalCards} cards ready',
              style: GoogleFonts.poppins(
                fontSize: 16,
                color: const Color(0xFF5A6478),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _timeLabel(deck.estimatedStudyTimeSeconds),
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: const Color(0xFF6C63FF),
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_resumeAvailable) ...[
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  'A previous session is saved locally. You can resume it.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: const Color(0xFF27415F),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 26),
            SizedBox(
              width: wide ? 340 : double.infinity,
              child: ElevatedButton(
                onPressed: _starting
                    ? null
                    : () => _startSession(resume: _resumeAvailable),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6C63FF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Text(
                  _resumeAvailable
                      ? 'Resume Flashcards 🃏'
                      : 'Start Flashcards 🃏',
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
            if (_resumeAvailable) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: wide ? 340 : double.infinity,
                child: OutlinedButton(
                  onPressed: _starting
                      ? null
                      : () {
                          setState(() {
                            _resumeAvailable = false;
                          });
                          _restartAll();
                          _startSession(resume: false);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF6C63FF),
                    side: const BorderSide(color: Color(0xFF6C63FF)),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: Text(
                    'Start New Deck',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 48 : 24,
            vertical: 18,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: content,
            ),
          ),
        );
      },
    );
  }

  Widget _buildEndScreen(FlashcardDeckData deck) {
    final known = _knownCount;
    final total = math.max(1, deck.totalCards);
    final remaining = math.max(0, total - known);
    final percent = (known / total).clamp(0.0, 1.0);

    return OrientationBuilder(
      builder: (context, orientation) {
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            orientation == Orientation.landscape ? 20 : 24,
            20,
            24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6C63FF), Color(0xFF43E6C5)],
                      ),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'You knew $known out of $total cards 🎉',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: percent,
                            minHeight: 10,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.18,
                            ),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${(known * 100 / total).round()}% success rate',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.9),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _statCard(
                          'Known',
                          known,
                          const Color(0xFF31C16F),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _statCard(
                          'Remaining',
                          remaining,
                          const Color(0xFFFF5D5D),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Topics covered',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF10172A),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: deck.topicsCovered
                              .map(
                                (topic) => Chip(
                                  label: Text(
                                    topic,
                                    style: GoogleFonts.poppins(
                                      fontSize: 12,
                                      color: const Color(0xFF394258),
                                    ),
                                  ),
                                  backgroundColor: const Color(0xFFF2F4F9),
                                  side: BorderSide.none,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _restartAll,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6C63FF),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    child: Text(
                      'Retry All',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _pendingLearningCardIds.isEmpty
                        ? null
                        : _retryWeak,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10172A),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    child: Text(
                      'Retry Unmarked',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF6C63FF),
                      side: const BorderSide(color: Color(0xFF6C63FF)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    child: Text(
                      'Back to Course',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _statCard(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            value.toString(),
            style: GoogleFonts.poppins(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF394258),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardFace(FlashcardData card, {required bool front}) {
    final body = front ? card.front : card.back;
    final accent = _typeColor(card.type);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF181B23) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 26,
            offset: const Offset(0, 18),
          ),
        ],
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE7EAF3),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Column(
          children: [
            Container(
              height: 14,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [accent, const Color(0xFF43E6C5)],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _typeLabel(card.type),
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _difficultyColor(card.difficulty),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Text(
                        card.emoji,
                        style: GoogleFonts.poppins(fontSize: 48),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Expanded(
                      child: Center(
                        child: Text(
                          body,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: front ? 26 : 21,
                            height: 1.35,
                            fontWeight: front
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: dark
                                ? Colors.white
                                : const Color(0xFF10172A),
                          ),
                        ),
                      ),
                    ),
                    if (!front &&
                        (card.hint != null &&
                            card.hint!.trim().isNotEmpty)) ...[
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          '💡 ${card.hint}',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: const Color(0xFF6C63FF),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudyScreen(FlashcardDeckData deck) {
    final card = _currentCard;
    if (card == null) {
      return _buildEndScreen(deck);
    }

    final cards = _activeCards;
    final progress = cards.isEmpty
        ? 0.0
        : math.min((_currentIndex + 1) / cards.length, 1.0);

    return OrientationBuilder(
      builder: (context, orientation) {
        final wide = orientation == Orientation.landscape;
        final cardHeight = wide ? 340.0 : 480.0;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 10,
                          backgroundColor: const Color(0xFFE9EDF6),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF6C63FF),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Card ${_currentIndex + 1} of ${cards.length}',
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF374151),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Swipe left for next card. Swipe right to go back.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: const Color(0xFF6B7280),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _statusMessage!,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: const Color(0xFF6C63FF),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: _flipCard,
                      onPanStart: (_) => setState(() => _isDragging = true),
                      onPanUpdate: (details) {
                        setState(() {
                          _dragOffset += details.delta;
                        });
                      },
                      onPanEnd: (details) {
                        setState(() => _isDragging = false);
                        _handleSwipe(details);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        transform: Matrix4.identity()
                          ..translate(_dragOffset.dx, _dragOffset.dy)
                          ..rotateZ((_dragOffset.dx / 280).clamp(-0.16, 0.16)),
                        width: wide
                            ? math.min(
                                MediaQuery.of(context).size.width * 0.6,
                                520,
                              )
                            : double.infinity,
                        height: cardHeight,
                        child: AnimatedBuilder(
                          animation: _flipController,
                          builder: (context, child) {
                            final flip = Curves.easeInOutCubic.transform(
                              _flipController.value,
                            );
                            final angle = flip * math.pi;
                            final wave = math.sin(flip * math.pi);
                            final lift = -12.0 * wave;
                            final scale = 1.0 - (0.04 * wave);
                            final showFrontFace = flip < 0.5;

                            return Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0019)
                                ..translate(0.0, lift)
                                ..scale(scale, scale),
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.0019)
                                  ..rotateY(angle),
                                child: showFrontFace
                                    ? _buildCardFace(card, front: true)
                                    : Transform(
                                        alignment: Alignment.center,
                                        transform: Matrix4.identity()
                                          ..rotateY(math.pi),
                                        child: _buildCardFace(
                                          card,
                                          front: false,
                                        ),
                                      ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _goNext(markKnown: true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF31C16F),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      'Got it',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: const Color(0xFFFF5D5D).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline,
                size: 44,
                color: Color(0xFFFF5D5D),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _errorMessage ?? 'Could not load flashcards.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF10172A),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => _loadDeck(forceRegenerate: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6C63FF),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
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

  @override
  Widget build(BuildContext context) {
    final deck = _deckData;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? _buildErrorState()
          : deck == null || deck.totalCards == 0
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No flashcards available for this course yet',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF394258),
                  ),
                ),
              ),
            )
          : !_sessionStarted
          ? _buildEntryScreen(deck)
          : _sessionCompleted
          ? _buildEndScreen(deck)
          : _buildStudyScreen(deck),
    );
  }
}
