import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:emolearn/Mobile/Chat/ChatProvider.dart';
import 'package:emolearn/Mobile/Chat/ChatInputBar.dart';
import 'package:emolearn/Mobile/Course/QuizScreen.dart';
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
                                                    ).withOpacity(0.4),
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
                                    msg.showQuizButton
                                        ? "Here is your quiz:"
                                        : msg.text,
                                    style: TextStyle(
                                      color: msg.isMe
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),

                                if (!msg.isMe &&
                                    msg.showQuizButton &&
                                    msg.documentId != null)
                                  Container(
                                    width: double.infinity,
                                    margin: const EdgeInsets.only(top: 10),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.05),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                      border: Border.all(
                                        color: const Color(
                                          0xFF5C6BC0,
                                        ).withOpacity(0.12),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if ((msg.courseName ?? '')
                                            .trim()
                                            .isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 12,
                                            ),
                                            child: Text(
                                              msg.courseName ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF1F2937),
                                              ),
                                            ),
                                          ),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 48,
                                          child: ElevatedButton(
                                            onPressed: chat.isGeneratingQuiz
                                                ? null
                                                : () async {
                                                    try {
                                                      final quizSession =
                                                          await context
                                                              .read<
                                                                ChatProvider
                                                              >()
                                                              .startQuizForDocument(
                                                                msg.documentId ??
                                                                    '',
                                                              );

                                                      if (!context.mounted) {
                                                        return;
                                                      }

                                                      Navigator.push(
                                                        context,
                                                        MaterialPageRoute(
                                                          builder: (_) => QuizScreen(
                                                            sessionData:
                                                                quizSession['sessionData']
                                                                    as Map<
                                                                      String,
                                                                      dynamic
                                                                    >,
                                                            questionData:
                                                                quizSession['questionData']
                                                                    as Map<
                                                                      String,
                                                                      dynamic
                                                                    >,
                                                          ),
                                                        ),
                                                      );
                                                    } catch (error) {
                                                      if (!context.mounted) {
                                                        return;
                                                      }

                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            error.toString(),
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(
                                                0xFF5C6BC0,
                                              ),
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: chat.isGeneratingQuiz
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white,
                                                        ),
                                                  )
                                                : const Text(
                                                    'Start Quiz',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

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
                          label: const Text('New session'),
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
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (c, i) {
                                  // show newest first
                                  final s = sessions[sessions.length - 1 - i];
                                  return ListTile(
                                    leading: const Icon(
                                      Icons.chat_bubble_outline,
                                    ),
                                    title: Text(s['name'] ?? 'Session'),
                                    subtitle: Text(s['createdAt'] ?? ''),
                                    onTap: () async {
                                      Navigator.of(ctx).pop();
                                      await chat.loadSession(s['id'] as String);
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
