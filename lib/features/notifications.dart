import 'package:flutter/material.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/icons.dart';
import 'profile.dart';
import 'feed.dart';
import 'chats.dart';

class NotificationsScreen extends StatelessWidget {
  final SocialRepository repo;
  const NotificationsScreen({super.key, required this.repo});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifications')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        StreamList(
          stream: repo.collection('users/${repo.uid}/followRequests'),
          builder: (requests) => Column(
            children: requests
                .map(
                  (r) => StreamBuilder<Json?>(
                    stream: repo.user(r['id']),
                    builder: (context, u) => Card(
                      child: ListTile(
                        leading: Avatar(u.data),
                        title: Text(
                          '${u.data?['name'] ?? 'Member'} wants to follow you',
                        ),
                        subtitle: Wrap(
                          spacing: 8,
                          children: [
                            TextButton(
                              onPressed: () => attempt(
                                context,
                                () => repo.command('respondFollow', {
                                  'targetId': r['id'],
                                  'accept': true,
                                }),
                              ),
                              child: const Text('Accept'),
                            ),
                            TextButton(
                              onPressed: () => attempt(
                                context,
                                () => repo.command('respondFollow', {
                                  'targetId': r['id'],
                                  'accept': false,
                                }),
                              ),
                              child: const Text('Decline'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        StreamList(
          stream: repo.notifications(),
          builder: (items) => items.isEmpty
              ? const EmptyState(
                  'You’re all caught up',
                  'Likes, comments, followers and messages will appear here.',
                  icon: 'bell',
                )
              : Column(
                  children: items
                      .map(
                        (n) => Card(
                          color: n['read'] == true
                              ? null
                              : Theme.of(context).colorScheme.primaryContainer
                                    .withValues(alpha: .35),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(16),
                            leading: VIcon(switch (n['type']) {
                              'like' => 'heart',
                              'comment' => 'chat',
                              'follow' => 'profile',
                              'message' => 'chat',
                              _ => 'bell',
                            }),
                            title: Text(
                              n['text'] ?? 'A new connection',
                              style: TextStyle(
                                fontWeight: n['read'] == true
                                    ? FontWeight.normal
                                    : FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(relativeTime(n['createdAt'])),
                            trailing: n['read'] == true
                                ? null
                                : const VIcon('check', size: 16),
                            onTap: () => open(context, n),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    ),
  );
  Future<void> open(BuildContext context, Json n) async {
    await attempt(context, () => repo.markNotification(n['id']));
    if (!context.mounted) return;
    if (n['conversationId'] != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ConversationScreen(repo: repo, id: n['conversationId']),
        ),
      );
    } else if (n['postId'] != null) {
      final p = await repo
          .command('getPost', {'postId': n['postId']})
          .catchError((_) => null);
      if (p != null && context.mounted)
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Post')),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: PostCard(repo: repo, post: Map<String, dynamic>.from(p)),
              ),
            ),
          ),
        );
    } else if (n['senderId'] != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileScreen(repo: repo, id: n['senderId']),
        ),
      );
    }
  }
}
