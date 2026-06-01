import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class GenerationLoadingScreen<T> extends StatefulWidget {
  final String title;
  final List<String> messages;
  final Future<T> Function() task;
  final Duration timeout;
  final Duration successTransitionDelay;
  final String? cancelMessage;

  const GenerationLoadingScreen({
    super.key,
    required this.title,
    required this.messages,
    required this.task,
    this.timeout = const Duration(seconds: 30),
    this.successTransitionDelay = Duration.zero,
    this.cancelMessage,
  });

  @override
  State<GenerationLoadingScreen<T>> createState() =>
      _GenerationLoadingScreenState<T>();
}

class _GenerationLoadingScreenState<T> extends State<GenerationLoadingScreen<T>>
    with SingleTickerProviderStateMixin {
  static const Duration _messageInterval = Duration(seconds: 2);

  Timer? _messageTimer;
  int _messageIndex = 0;
  bool _loading = true;
  bool _success = false;
  String? _errorMessage;
  bool _canceled = false;

  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _startMessageCycle();
    _runTask();
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _startMessageCycle() {
    if (widget.messages.length <= 1) return;
    _messageTimer = Timer.periodic(_messageInterval, (_) {
      if (!mounted || !_loading) return;
      setState(() {
        _messageIndex = (_messageIndex + 1) % widget.messages.length;
      });
    });
  }

  Future<void> _runTask() async {
    setState(() {
      _loading = true;
      _success = false;
      _errorMessage = null;
    });

    try {
      final result = await widget.task().timeout(widget.timeout);
      if (!mounted || _canceled) return;

      if (widget.successTransitionDelay > Duration.zero) {
        setState(() {
          _loading = false;
          _success = true;
        });
        await Future.delayed(widget.successTransitionDelay);
        if (!mounted || _canceled) return;
      }

      Navigator.of(context).pop(result);
    } on TimeoutException {
      _setError(
        'Generation timed out after ${widget.timeout.inSeconds} seconds. Please try again.',
      );
    } catch (e) {
      _setError(e.toString());
    }
  }

  void _setError(String message) {
    if (!mounted || _canceled) return;
    setState(() {
      _loading = false;
      _success = false;
      _errorMessage = message;
    });
  }

  Future<bool> _confirmCancel() async {
    if (!_loading) return true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1B2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Cancel generation?',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          widget.cancelMessage ?? 'Are you sure? Generation will be cancelled.',
          style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Keep waiting',
              style: GoogleFonts.poppins(color: Colors.white70),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _canceled = true;
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = theme.colorScheme.surface;
    final gradientColors = [
      theme.colorScheme.primary,
      theme.colorScheme.secondary,
    ];

    return WillPopScope(
      onWillPop: _confirmCancel,
      child: Scaffold(
        backgroundColor: background,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    final pulse = 1 + (_pulseController.value * 0.06);
                    return Transform.scale(scale: pulse, child: child);
                  },
                  child: _buildBody(theme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_success) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle,
              color: Colors.white,
              size: 56,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Ready!',
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    }

    if (_errorMessage != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline,
              color: Colors.white,
              size: 52,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _errorMessage ?? 'Something went wrong.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _runTask,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: theme.colorScheme.primary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(
                'Try Again',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }

    final message = widget.messages.isEmpty
        ? 'Working...'
        : widget.messages[_messageIndex];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 104,
          height: 104,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.14),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.psychology_alt_outlined,
            color: Colors.white,
            size: 58,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          widget.title,
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 16),
        _ProgressDots(color: Colors.white),
      ],
    );
  }
}

class _ProgressDots extends StatefulWidget {
  final Color color;

  const _ProgressDots({required this.color});

  @override
  State<_ProgressDots> createState() => _ProgressDotsState();
}

class _ProgressDotsState extends State<_ProgressDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final value = _controller.value;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(3, (index) {
            final opacity = (value * 3 - index).clamp(0.0, 1.0);
            return AnimatedOpacity(
              opacity: opacity,
              duration: const Duration(milliseconds: 200),
              child: Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
