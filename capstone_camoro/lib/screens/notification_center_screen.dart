import 'package:flutter/material.dart';

import '../data/announcement_store.dart';
import '../data/notification_preferences.dart';
import 'announcement_details_screen.dart';

class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({
    super.key,
    required this.store,
    required this.preferences,
  });

  final AnnouncementStore store;
  final NotificationPreferences preferences;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([store, preferences]),
      builder: (context, child) {
        final posts = store.publishedAnnouncements
            .where(
              (post) =>
                  preferences.receives(post.audience) &&
                  !store.isNotificationCleared(post.id),
            )
            .toList();
        final hasUnread = posts.any(
          (post) => !store.isNotificationRead(post.id),
        );
        final hasRead = posts.any(
          (post) => store.isNotificationRead(post.id),
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Notifications'),
            actions: [
              TextButton(
                onPressed: hasUnread
                    ? () => store.markAllNotificationsAsRead(
                        posts.map((post) => post.id),
                      )
                    : null,
                child: const Text('Read all'),
              ),
              TextButton(
                onPressed: hasRead
                    ? () => store.clearReadNotifications(
                        posts.map((post) => post.id),
                      )
                    : null,
                child: const Text('Clear'),
              ),
            ],
          ),
          body: posts.isEmpty
              ? const Center(
                  child: Text('No notifications for your selected departments.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: posts.length,
                  separatorBuilder: (context, index) => const Divider(),
                  itemBuilder: (context, index) {
                    final post = posts[index];
                    final isRead = store.isNotificationRead(post.id);
                    final fontWeight = isRead
                        ? FontWeight.normal
                        : FontWeight.bold;

                    return ListTile(
                      leading: Icon(
                        isRead
                            ? Icons.campaign_outlined
                            : Icons.mark_email_unread_outlined,
                        color: isRead
                            ? null
                            : Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(
                        post.title,
                        style: TextStyle(fontWeight: fontWeight),
                      ),
                      subtitle: Text(
                        post.audience.label,
                        style: TextStyle(fontWeight: fontWeight),
                      ),
                      onTap: () {
                        store.markNotificationAsRead(post.id);
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (context) => AnnouncementDetailsScreen(
                              store: store,
                              announcementId: post.id,
                              isAdmin: false,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        );
      },
    );
  }
}
