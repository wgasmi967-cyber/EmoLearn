import 'package:flutter/material.dart';

// --- Model ---
class NotifModel {
  final String id;
  final String title;
  final String img;
  final String description;
  bool isRead;

  NotifModel({
    required this.id,
    required this.title,
    required this.img,
    required this.description,
    this.isRead = false,
  });
}

// --- Mock Data ---
final List<NotifModel> mockNotifications = [
  NotifModel(
    id: '1',
    title: 'New Course',
    img: 'language',
    description: 'You unlocked a new course!',
  ),
  NotifModel(
    id: '2',
    title: 'Achievement',
    img: 'language',
    description: 'You earned a new badge!',
  ),
  NotifModel(
    id: '3',
    title: 'Reminder',
    img: 'language',
    description: 'Continue your lesson today.',
  ),
];

// --- Screen ---
class Notifications extends StatefulWidget {
  const Notifications({super.key});

  @override
  State<Notifications> createState() => _NotificationsState();
}

class _NotificationsState extends State<Notifications> {
  // ✅ Pure local list — zero Firebase, zero network calls
  final List<NotifModel> _notifications = List.from(mockNotifications);

  void _markAsRead(NotifModel notif) {
    setState(() => notif.isRead = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: _notifications.isEmpty
          ? const Center(child: Text('No notifications'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _notifications.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final notif = _notifications[index];
                return NotifCard(notif: notif, onTap: () => _markAsRead(notif));
              },
            ),
    );
  }
}

// --- Card ---
class NotifCard extends StatelessWidget {
  final NotifModel notif;
  final VoidCallback onTap;

  const NotifCard({super.key, required this.notif, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: notif.isRead ? 0.4 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.25),
                blurRadius: 6,
                spreadRadius: 2,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              // swap with your actual asset later
              Image.asset(
                'assets/images/${notif.img}.png',
                width: 48,
                height: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notif.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notif.description,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  ],
                ),
              ),
              // blue dot = unread indicator
              if (!notif.isRead)
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
