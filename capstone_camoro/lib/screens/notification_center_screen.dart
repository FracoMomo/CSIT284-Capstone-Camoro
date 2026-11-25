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
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListenableBuilder(
        listenable: Listenable.merge([store, preferences]),
        builder: (context, child) {
          final posts = store.publishedAnnouncements
              .where((post) => preferences.receives(post.audience))
              .toList();
          if (posts.isEmpty) {
            return const Center(
              child: Text('No notifications for your selected departments.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: posts.length,
            separatorBuilder: (context, index) => const Divider(),
            itemBuilder: (context, index) {
              final post = posts[index];
              return ListTile(
                leading: const Icon(Icons.campaign_outlined),
                title: Text(post.title),
                subtitle: Text(post.audience.label),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => AnnouncementDetailsScreen(
                      store: store,
                      announcementId: post.id,
                      isAdmin: false,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
