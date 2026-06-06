import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:emolearn/Mobile/Chat/ChatProvider.dart';
import 'package:emolearn/Mobile/Chat/ChatInputBar.dart';
import 'package:emolearn/Mobile/Assignment/Card.dart';
import 'package:emolearn/Mobile/Course/course_summary_bottom_sheet.dart';
import 'package:emolearn/Mobile/Course/flashcards_bottom_sheet.dart';
import 'package:emolearn/services/course_flashcard_service.dart';
import 'package:emolearn/services/course_summary_service.dart';
import 'package:open_file/open_file.dart';
import 'dart:io';

class ChatScreen extends StatelessWidget {
  // FIX 1: require a userId so each user gets their own chat history
  final String userId;
  const ChatScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      // FIX 1: create a provider scoped to this user
      create: (_) => ChatProvider(userId: userId),
      child: const _ChatView(),
    );
  }
}

class _ChatView extends StatelessWidget {
  const _ChatView();

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Chat'),
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Sessions',
            icon: const Icon(
              Icons.vertical_split_outlined,
              color: Colors.black87,
            ),
            onPressed: () => _showSessionsSheet(context, chat),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: chat.messages.isEmpty
                  ? const Center(
                      child: Text(
                        'No messages yet',
                        style: TextStyle(color: Colors.grey),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      reverse: true,
                      itemCount: chat.messages.length,
                      itemBuilder: (context, index) {
                        final msg =
                            chat.messages[chat.messages.length - 1 - index];

                        return Align(
                          alignment: msg.isMe
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.75,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: msg.isMe
                                  ? const Color(0xFF5C6BC0)
                                  : Colors.grey.shade200,
                              borderRadius: msg.isMe
                                  ? const BorderRadius.only(
                                      topLeft: Radius.circular(16),
                                      topRight: Radius.circular(16),
                                      bottomLeft: Radius.circular(16),
                                    )
                                  : const BorderRadius.only(
                                      topLeft: Radius.circular(16),
                                      topRight: Radius.circular(16),
                                      bottomRight: Radius.circular(16),
                                    ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // ── Files ────────────────────────
                                if (msg.isFile)
                                  ...List.generate(msg.fileNames.length, (i) {
                                    final isImage =
                                        i < msg.fileTypes.length &&
                                        msg.fileTypes[i] == 'image';
                                    final path = i < msg.filePaths.length
                                        ? msg.filePaths[i]
                                        : '';
                                    final fileExists =
                                        path.isNotEmpty &&
                                        File(path).existsSync();

                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: isImage
                                          ? GestureDetector(
                                              // FIX 3: open fullscreen viewer instead of OpenFile
                                              onTap: () {
                                                if (fileExists) {
                                                  _openFullscreenImage(
                                                    context,
                                                    path,
                                                  );
                                                }
                                              },
                                              child: ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                child: fileExists
                                                    ? Image.file(
                                                        File(path),
                                                        width: double.infinity,
                                                        height: 160,
                                                        fit: BoxFit.cover,
                                                        // FIX 3: force re-decode from disk
                                                        cacheWidth: null,
                                                      )
                                                    : Container(
                                                        height: 60,
                                                        color: Colors.white24,
                                                        child: const Center(
                                                          child: Icon(
                                                            Icons
                                                                .image_not_supported,
                                                            color:
                                                                Colors.white54,
                                                          ),
                                                        ),
                                                      ),
                                              ),
                                            )
                                          : ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                foregroundColor: const Color(
                                                  0xFF5C6BC0,
                                                ),
                                                elevation: 0,
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  side: BorderSide(
                                                    color: const Color(
                                                      0xFF5C6BC0,
                                                    ).withValues(alpha: 0.4),
                                                  ),
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 8,
                                                    ),
                                              ),
                                              icon: const Icon(
                                                Icons.picture_as_pdf,
                                                size: 18,
                                              ),
                                              label: Text(
                                                msg.fileNames[i],
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                              onPressed: () async {
                                                if (fileExists) {
                                                  await OpenFile.open(path);
                                                } else {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        'File no longer available',
                                                      ),
                                                    ),
                                                  );
                                                }
                                              },
                                            ),
                                    );
                                  }),

                                // ── Text ─────────────────────────
                                if (msg.text.isNotEmpty)
                                  Text(
                                    msg.text,
                                    style: TextStyle(
                                      color: msg.isMe
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),

                                if (!msg.isMe && msg.actions.isNotEmpty)
                                  _buildStudyActionPanel(context, chat, msg),

                                // ── Timestamp ────────────────────
                                const SizedBox(height: 4),
                                Align(
                                  alignment: Alignment.bottomRight,
                                  child: Text(
                                    '${msg.time.hour}:${msg.time.minute.toString().padLeft(2, '0')}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: msg.isMe
                                          ? Colors.white70
                                          : Colors.grey,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // ── Input bar ─────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: const ChatInputBar(),
            ),
          ],
        ),
      ),
    );
  }

  void _showSessionsSheet(BuildContext context, ChatProvider chat) {
    final sessions = chat.sessions;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Sessions',
      pageBuilder: (ctx, anim1, anim2) {
        return Align(
          alignment: Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.7,
            heightFactor: 1.0,
            child: Material(
              color: Colors.white,
              elevation: 12,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chat Sessions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 40,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('New chat'),
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await chat.startNewSession();
                          },
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Saved session preview (most recent saved)
                      /*if (sessions.isNotEmpty) ...[
                        const Text(
                          'Saved session',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Card(
                          elevation: 2,
                          child: ListTile(
                            leading: const Icon(Icons.save_alt),
                            title: Text(
                              sessions.last['name'] ?? 'Saved session',
                            ),
                            subtitle: Text(sessions.last['createdAt'] ?? ''),
                            trailing: TextButton(
                              child: const Text('Load'),
                              onPressed: () async {
                                Navigator.of(ctx).pop();
                                await chat.loadSession(
                                  sessions.last['id'] as String,
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],*/
                      const Text(
                        'Recent sessions',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),

                      Expanded(
                        child: sessions.isEmpty
                            ? const Center(child: Text('No recent sessions'))
                            : ListView.separated(
                                itemCount: sessions.length,
                                separatorBuilder: (context, index) =>
                                    const Divider(height: 1),
                                itemBuilder: (c, i) {
                                  // show newest first
                                  final s = sessions[i];
                                  return ListTile(
                                    leading: const Icon(
                                      Icons.chat_bubble_outline,
                                    ),
                                    title: Text(
                                      (s['title'] ?? 'New chat').toString(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      [
                                            (s['last_message_preview'] ?? '')
                                                .toString()
                                                .trim(),
                                            (s['last_update'] ?? '')
                                                .toString()
                                                .replaceFirst('T', ' ')
                                                .split('.')
                                                .first,
                                          ]
                                          .where((part) => part.isNotEmpty)
                                          .join(' • '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    onTap: () async {
                                      Navigator.of(ctx).pop();
                                      await chat.loadSession(
                                        (s['conversation_id'] ?? '').toString(),
                                      );
                                    },
                                  );
                                },
                              ),
                      ),

                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              child: const Text('Close'),
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (ctx, anim1, anim2, child) {
        return SlideTransition(
          position: Tween(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeInOut)),
          child: child,
        );
      },
    );
  }

  // FIX 3: fullscreen image viewer with pinch-to-zoom & close button
  void _openFullscreenImage(BuildContext context, String path) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullscreenImageViewer(imagePath: path),
      ),
    );
  }

  Widget _buildStudyActionPanel(
    BuildContext context,
    ChatProvider chat,
    ChatMessage message,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFCF3), Color(0xFFF6F8FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF5C6BC0).withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5C6BC0).withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFB74D), Color(0xFF5C6BC0)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.messageType == 'study_result'
                          ? 'Your study pack is ready'
                          : 'Choose your study vibe',
                      style: const TextStyle(
                        color: Color(0xFF1D274D),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message.messageType == 'study_result'
                          ? 'Open the format that fits how you want to review this material.'
                          : 'I can reshape this PDF into something fast, focused, and easier to remember.',
                      style: TextStyle(
                        color: const Color(0xFF42526E).withValues(alpha: 0.92),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...message.actions.map(
            (action) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildStudyActionTile(context, chat, message, action),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudyActionTile(
    BuildContext context,
    ChatProvider chat,
    ChatMessage message,
    ChatActionData action,
  ) {
    final visual = _studyActionVisual(action);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _handleChatAction(context, chat, message, action),
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [visual.tint.withValues(alpha: 0.18), Colors.white],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: visual.tint.withValues(alpha: 0.28)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: visual.tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(visual.icon, color: visual.tint, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        action.label,
                        style: const TextStyle(
                          color: Color(0xFF1D274D),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        visual.description,
                        style: TextStyle(
                          color: const Color(
                            0xFF51607E,
                          ).withValues(alpha: 0.95),
                          fontSize: 12.5,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: visual.tint.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          visual.badge,
                          style: TextStyle(
                            color: visual.tint,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.arrow_forward_rounded, color: visual.tint),
              ],
            ),
          ),
        ),
      ),
    );
  }

  _StudyActionVisual _studyActionVisual(ChatActionData action) {
    final rawMode = (action.payload?['mode'] ?? action.label).toString();
    final mode = rawMode.toLowerCase();

    if (mode.contains('quiz')) {
      return const _StudyActionVisual(
        icon: Icons.bolt_rounded,
        tint: Color(0xFFF59E0B),
        badge: 'Assignment mode',
        description:
            'Turn the PDF into a focused assignment to test recall and spot weak areas fast.',
      );
    }

    if (mode.contains('flash')) {
      return const _StudyActionVisual(
        icon: Icons.layers_rounded,
        tint: Color(0xFF0F9D8A),
        badge: 'Memory mode',
        description:
            'Build swipeable flashcards for definitions, concepts, and spaced review.',
      );
    }

    return const _StudyActionVisual(
      icon: Icons.menu_book_rounded,
      tint: Color(0xFF5C6BC0),
      badge: 'Clarity mode',
      description:
          'Get the key ideas distilled into a clean, readable summary you can scan quickly.',
    );
  }

  Future<void> _handleChatAction(
    BuildContext context,
    ChatProvider chat,
    ChatMessage message,
    ChatActionData action,
  ) async {
    if (action.actionType == 'study_mode') {
      final mode = (action.payload?['mode'] ?? action.label).toString();
      await chat.sendMessage(mode);
      return;
    }

    if (action.actionType == 'open_study_result' &&
        message.studyResult != null) {
      await _openStudyResult(context, chat, message.studyResult!);
    }
  }

  Future<void> _openStudyResult(
    BuildContext context,
    ChatProvider chat,
    ChatStudyResultData result,
  ) async {
    if (result.type == 'quiz') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(result.title)),
            body: CardWidget(quiz: result.payload),
          ),
        ),
      );
      return;
    }

    if (result.type == 'flashcards') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FlashcardsScreen(
            courseId: result.documentIds.isNotEmpty
                ? result.documentIds.first
                : result.title,
            courseTitle: result.title,
            initialDeck: FlashcardDeckData.fromJson(result.payload),
            syncProgress: false,
          ),
        ),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => CourseSummaryBottomSheet(
        courseId: result.documentIds.isNotEmpty
            ? result.documentIds.first
            : result.title,
        userId: chat.userId,
        initialSummary: CourseSummaryData.fromJson(result.payload),
      ),
    );
  }
}

// ── Fullscreen photo viewer ───────────────────────────────────────
class _FullscreenImageViewer extends StatelessWidget {
  final String imagePath;
  const _FullscreenImageViewer({required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.file(
            File(imagePath),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) =>
                const Icon(Icons.broken_image, color: Colors.white54, size: 64),
          ),
        ),
      ),
    );
  }
}

class _StudyActionVisual {
  final IconData icon;
  final Color tint;
  final String badge;
  final String description;

  const _StudyActionVisual({
    required this.icon,
    required this.tint,
    required this.badge,
    required this.description,
  });
}
