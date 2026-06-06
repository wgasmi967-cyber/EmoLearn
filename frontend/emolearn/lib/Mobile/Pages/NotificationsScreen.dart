import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:lottie/lottie.dart';
import 'package:shimmer/shimmer.dart';
import 'package:timeago/timeago.dart' as timeago;

import '../../services/backend_config.dart';

class NotificationModel {
  final String id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final Timestamp createdAt;

  const NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.isRead,
    required this.createdAt,
  });

  factory NotificationModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data()!;
    return NotificationModel(
      id: doc.id,
      title: data['title'] ?? '',
      body: data['body'] ?? '',
      type: data['type'] ?? 'info',
      isRead: data['isRead'] ?? false,
      createdAt: data['createdAt'] ?? Timestamp.now(),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _auth = FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;
  final Set<String> _busyIds = <String>{};

  late Stream<List<NotificationModel>> _notificationsStream;

  @override
  void initState() {
    super.initState();
    _setupNotificationsStream();
  }

  void _setupNotificationsStream() {
    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    _notificationsStream = _firestore
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => NotificationModel.fromFirestore(doc))
              .toList(),
        );
  }

  Future<void> _markAsRead(NotificationModel notif) async {
    if (notif.isRead || _busyIds.contains(notif.id)) return;

    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    setState(() => _busyIds.add(notif.id));

    try {
      final response = await http
          .patch(
            Uri.parse(
              '${BackendConfig.baseUrl}/notifications/$userId/${notif.id}/read',
            ),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_extractErrorMessage(response));
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not mark notification as read: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(notif.id));
      }
    }
  }

  Future<void> _deleteNotification(NotificationModel notif) async {
    if (_busyIds.contains(notif.id)) return;

    final userId = _auth.currentUser?.uid;
    if (userId == null) return;

    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete notification?'),
        content: const Text(
          'This will permanently remove the notification from your Firebase inbox.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldDelete != true) return;

    setState(() => _busyIds.add(notif.id));

    try {
      final response = await http
          .delete(
            Uri.parse(
              '${BackendConfig.baseUrl}/notifications/$userId/${notif.id}',
            ),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_extractErrorMessage(response));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Notification deleted')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete notification: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(notif.id));
      }
    }
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          return detail;
        }
      }
    } catch (_) {}
    return 'HTTP ${response.statusCode}';
  }

  Map<String, List<NotificationModel>> _groupByDate(
    List<NotificationModel> notifs,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final groups = <String, List<NotificationModel>>{};

    for (final notif in notifs) {
      final notifDate = notif.createdAt.toDate();
      final notifDay = DateTime(notifDate.year, notifDate.month, notifDate.day);

      String key;
      if (notifDay == today) {
        key = 'Today';
      } else if (notifDay == yesterday) {
        key = 'Yesterday';
      } else {
        key = 'Earlier';
      }

      groups.putIfAbsent(key, () => []).add(notif);
    }

    return groups;
  }

  String _getNotificationIcon(String type) {
    const icons = {
      'badge_unlocked': '🏅',
      'message': '💬',
      'alert': '⚠️',
      'reward': '🎁',
      'course': '📚',
      'achievement': '🌟',
      'reminder': '⏰',
      'info': 'ℹ️',
    };
    return icons[type] ?? '📬';
  }

  int _getUnreadCount(List<NotificationModel> notifs) {
    return notifs.where((n) => !n.isRead).length;
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        centerTitle: true,
        elevation: 0,
        actions: [
          StreamBuilder<List<NotificationModel>>(
            stream: _notificationsStream,
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();

              final unreadCount = _getUnreadCount(snapshot.data!);
              if (unreadCount == 0) return const SizedBox.shrink();

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: Stack(
                    children: [
                      const Icon(Icons.notifications, size: 24),
                      Positioned(
                        right: -8,
                        top: -8,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              unreadCount > 9 ? '9+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: StreamBuilder<List<NotificationModel>>(
        stream: _notificationsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildShimmerLoading();
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          final notifs = snapshot.data ?? [];
          if (notifs.isEmpty) {
            return _buildEmptyState();
          }

          final groupedNotifs = _groupByDate(notifs);
          final groupKeys = [
            'Today',
            'Yesterday',
            'Earlier',
          ].where((key) => groupedNotifs.containsKey(key)).toList();

          return CustomScrollView(
            slivers: [
              for (int groupIdx = 0; groupIdx < groupKeys.length; groupIdx++)
                ..._buildNotificationGroup(
                  context,
                  groupKeys[groupIdx],
                  groupedNotifs[groupKeys[groupIdx]]!,
                  isDarkMode,
                  groupKeys,
                ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildNotificationGroup(
    BuildContext context,
    String dateLabel,
    List<NotificationModel> notifs,
    bool isDarkMode,
    List<String> allGroupKeys,
  ) {
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            dateLabel,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.grey.shade300 : Colors.grey.shade600,
            ),
          ),
        ),
      ),
      SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final notif = notifs[index];
          return _NotificationCard(
            notif: notif,
            icon: _getNotificationIcon(notif.type),
            isDarkMode: isDarkMode,
            isBusy: _busyIds.contains(notif.id),
            onTap: () => _markAsRead(notif),
            onLongPress: () => _deleteNotification(notif),
          );
        }, childCount: notifs.length),
      ),
      if (dateLabel != allGroupKeys.last)
        SliverToBoxAdapter(child: const SizedBox(height: 8)),
    ];
  }

  Widget _buildShimmerLoading() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 5,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return Shimmer.fromColors(
          baseColor: Colors.grey.shade300,
          highlightColor: Colors.grey.shade100,
          child: Container(
            height: 80,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 150,
            child: Lottie.asset(
              'assets/animations/empty_notifications.json',
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Notifications Yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Stay tuned for updates and achievements!',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  final NotificationModel notif;
  final String icon;
  final bool isDarkMode;
  final bool isBusy;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _NotificationCard({
    required this.notif,
    required this.icon,
    required this.isDarkMode,
    required this.isBusy,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: GestureDetector(
        onTap: isBusy ? null : onTap,
        onLongPress: isBusy ? null : onLongPress,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: notif.isRead ? 0.6 : 1.0,
          child: Stack(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF2C2C2C) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.08),
                      blurRadius: 8,
                      spreadRadius: 0,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    if (!notif.isRead)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border(
                              left: BorderSide(
                                color: Colors.blue.shade500,
                                width: 4,
                              ),
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(
                                icon,
                                style: const TextStyle(fontSize: 24),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        notif.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: notif.isRead
                                                  ? FontWeight.w500
                                                  : FontWeight.bold,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (!notif.isRead)
                                      Container(
                                        width: 10,
                                        height: 10,
                                        margin: const EdgeInsets.only(left: 8),
                                        decoration: const BoxDecoration(
                                          color: Colors.blue,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  notif.body,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: isDarkMode
                                            ? Colors.grey.shade400
                                            : Colors.grey.shade700,
                                      ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  timeago.format(notif.createdAt.toDate()),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: isDarkMode
                                            ? Colors.grey.shade500
                                            : Colors.grey.shade500,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (isBusy)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
