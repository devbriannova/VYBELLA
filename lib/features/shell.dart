import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../services/repository.dart';
import '../services/app_state.dart';
import '../core/widgets.dart';
import '../core/icons.dart';
import 'feed.dart';
import 'explore.dart';
import 'composer.dart';
import 'chats.dart';
import 'profile.dart';
import 'settings.dart';
import 'notifications.dart';

class SocialShell extends StatefulWidget {
  final SocialRepository repo;
  final AppState state;
  final Json me;
  const SocialShell({
    super.key,
    required this.repo,
    required this.state,
    required this.me,
  });
  @override
  State<SocialShell> createState() => _SocialShellState();
}

class _SocialShellState extends State<SocialShell> {
  int tab = 0;
  static const labels = ['Home', 'Explore', 'Create', 'Chats', 'Profile'];
  static const icons = ['home', 'explore', 'create', 'chat', 'profile'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!kIsWeb) return;
      final parts = Uri.base.fragment.split('/');
      if (parts.length != 2) return;
      if (parts[0] == 'profile')
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileScreen(repo: widget.repo, id: parts[1]),
          ),
        );
      if (parts[0] == 'post')
        attempt(context, () async {
          final post = await widget.repo.command('getPost', {
            'postId': parts[1],
          });
          if (mounted)
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Post')),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: PostCard(
                      repo: widget.repo,
                      post: Map<String, dynamic>.from(post),
                    ),
                  ),
                ),
              ),
            );
        });
    });
  }

  void select(int i) {
    if (i == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ComposerScreen(repo: widget.repo, me: widget.me),
        ),
      );
    } else {
      setState(() => tab = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final rail = MediaQuery.sizeOf(context).width >= 760;
    final page = switch (tab) {
      0 => FeedScreen(repo: widget.repo, me: widget.me),
      1 => ExploreScreen(repo: widget.repo, me: widget.me),
      3 => ChatsScreen(repo: widget.repo),
      _ => ProfileScreen(
        repo: widget.repo,
        id: widget.repo.uid,
        embedded: true,
      ),
    };
    final center = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
          child: Row(
            children: [
              if (!rail)
                const Brand(size: 32)
              else
                Text(
                  labels[tab],
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              const Spacer(),
              StreamList(
                compact: true,
                stream: widget.repo.notifications(),
                builder: (items) => Badge(
                  isLabelVisible: items.any((n) => n['read'] != true),
                  child: IconButton(
                    tooltip: 'Notifications',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => NotificationsScreen(repo: widget.repo),
                      ),
                    ),
                    icon: const VIcon('bell'),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                      repo: widget.repo,
                      state: widget.state,
                      me: widget.me,
                    ),
                  ),
                ),
                icon: const VIcon('settings'),
              ),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 220),
            child: KeyedSubtree(key: ValueKey(tab), child: page),
          ),
        ),
      ],
    );
    return Scaffold(
      body: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (rail)
              Container(
                width: 230,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: Theme.of(
                        context,
                      ).colorScheme.outlineVariant.withValues(alpha: .4),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Brand(size: 34),
                    ),
                    const SizedBox(height: 24),
                    ...List.generate(
                      5,
                      (i) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: tab == i
                              ? Theme.of(context).colorScheme.primaryContainer
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            leading: VIcon(icons[i]),
                            title: Text(
                              labels[i],
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onTap: () => select(i),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Avatar(widget.me),
                      title: Text(widget.me['name']),
                      subtitle: Text('@${widget.me['username']}'),
                      onTap: () => select(4),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your world. Your people.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            Expanded(child: center),
            if (wide)
              SizedBox(
                width: 300,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: DiscoveryAside(repo: widget.repo, me: widget.me),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: rail
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: select,
              destinations: List.generate(
                5,
                (i) => NavigationDestination(
                  icon: VIcon(icons[i]),
                  label: labels[i],
                ),
              ),
            ),
    );
  }
}

class DiscoveryAside extends StatelessWidget {
  final SocialRepository repo;
  final Json me;
  const DiscoveryAside({super.key, required this.repo, required this.me});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 16),
      Text(
        'Find your next connection',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      const Text('A world of shared interests starts here.'),
      const SizedBox(height: 24),
      Text('People to know', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 14),
      StreamList(
        stream: repo.users(),
        builder: (people) {
          final p = people.where((u) => u['id'] != repo.uid).toList();
          p.sort((a, b) => score(b).compareTo(score(a)));
          if (p.isEmpty)
            return const EmptyState(
              'Your community is growing',
              'Invite someone to join VYBELLA.',
            );
          return Column(
            children: p
                .take(5)
                .map(
                  (u) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Avatar(u, radius: 20),
                    title: Text(
                      u['name'],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('@${u['username']}'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(repo: repo, id: u['id']),
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      ),
      const SizedBox(height: 28),
      Text(
        'Today’s conversations',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 12),
      StreamList(
        stream: repo.posts(),
        builder: (posts) {
          final counts = <String, int>{};
          for (final p in posts) {
            for (final t in List<String>.from(p['tags'] ?? [])) {
              counts[t] = (counts[t] ?? 0) + 1;
            }
          }
          final tags = counts.keys.toList()
            ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
          return Column(
            children: tags
                .take(5)
                .map(
                  (t) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('#$t'),
                    subtitle: Text('${counts[t]} recent posts'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TagScreen(repo: repo, tag: t),
                      ),
                    ),
                  ),
                )
                .toList(),
          );
        },
      ),
      const SizedBox(height: 28),
      Text(
        'VYBELLA · Made for connection',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
  int score(Json u) => List<String>.from(
    u['interests'] ?? [],
  ).where((v) => (me['interests'] ?? []).contains(v)).length;
}
