import 'dart:async';
import 'package:flutter/material.dart';
import '../services/repository.dart';
import '../domain/use_cases.dart';
import '../core/widgets.dart';
import '../core/icons.dart';
import 'profile.dart';
import 'feed.dart';
import 'onboarding.dart';

class ExploreScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json me;
  const ExploreScreen({super.key, required this.repo, required this.me});
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String search = '', filter = 'People';
  Timer? debounce;
  List<Json> results = [];
  String? cursor;
  bool busy = false;
  int request = 0;
  Future<Json>? popular, trending;
  @override
  void initState() {
    super.initState();
    popular = widget.repo
        .command('popularCreators')
        .then((r) => Map<String, dynamic>.from(r));
    trending = widget.repo
        .command('trendingTopics')
        .then((r) => Map<String, dynamic>.from(r));
  }

  @override
  void dispose() {
    debounce?.cancel();
    request++;
    super.dispose();
  }

  void changed(String v) {
    debounce?.cancel();
    setState(() {
      search = v.trim().toLowerCase();
      results = [];
      cursor = null;
    });
    final token = ++request;
    debounce = Timer(const Duration(milliseconds: 300), () {
      if (filter == 'Posts') find(token);
    });
  }

  Future<void> find(int token, {bool more = false}) async {
    if (search.isEmpty) {
      if (mounted) setState(() => busy = false);
      return;
    }
    setState(() => busy = true);
    try {
      final page = await SearchPosts(widget.repo)(
        search,
        cursor: more ? cursor : null,
      );
      if (mounted && token == request) {
        for (final p in page.items) {
          p['createdAt'] = DateTime.fromMillisecondsSinceEpoch(
            p['createdAtMs'] as int,
          );
        }
        setState(() {
          if (!more) results.clear();
          results.addAll(page.items);
          cursor = page.nextCursor;
        });
      }
    } catch (e) {
      if (mounted && token == request) toast(context, friendlyError(e));
    } finally {
      if (mounted && token == request) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        'Discover your kind of world.',
        style: Theme.of(
          context,
        ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 16),
      TextField(
        onChanged: changed,
        decoration: const InputDecoration(
          hintText: 'Search usernames, words and hashtags',
          prefixIcon: Padding(
            padding: EdgeInsets.all(14),
            child: VIcon('search'),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 8,
        children: ['People', 'Posts', 'Hashtags']
            .map(
              (v) => ChoiceChip(
                label: Text(v),
                selected: filter == v,
                onSelected: (_) {
                  setState(() => filter = v);
                  if (v == 'Posts') find(++request);
                },
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 18),
      if (filter == 'People')
        StreamList(
          stream: widget.repo.users(search: search.replaceAll('@', '')),
          builder: (users) {
            final list = users
                .where((u) => u['id'] != widget.repo.uid)
                .toList();
            if (search.isEmpty)
              list.sort((a, b) => score(b).compareTo(score(a)));
            return list.isEmpty
                ? const EmptyState(
                    'No people found',
                    'Try a different username.',
                  )
                : Column(children: list.map(person).toList());
          },
        ),
      if (filter == 'Posts') ...[
        if (search.isEmpty)
          const EmptyState(
            'Start a conversation search',
            'Search words from public captions and hashtags.',
          )
        else if (results.isEmpty && !busy)
          const EmptyState(
            'No matching posts on this page',
            'Try another word or load the next results page if available.',
          ),
        ...results.map((p) => PostCard(repo: widget.repo, post: p)),
        if (busy) const Skeleton(),
        if (cursor != null)
          OutlinedButton(
            onPressed: busy ? null : () => find(request, more: true),
            child: const Text('Load more results'),
          ),
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
            'Search matches indexed caption words. It is not fuzzy or substring search.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      ],
      if (filter == 'Hashtags')
        FutureBuilder<Json>(
          future: trending,
          builder: (context, s) {
            if (s.hasError)
              return const EmptyState('Topics unavailable', 'Try again later.');
            if (!s.hasData) return const Skeleton();
            final tags = List<Json>.from(s.data!['items'] ?? [])
                .where(
                  (t) =>
                      (t['tag'] as String).contains(search.replaceAll('#', '')),
                )
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...tags.map(
                  (t) => Card(
                    child: ListTile(
                      title: Text('#${t['tag']}'),
                      subtitle: Text('${t['count']} posts in the sampled week'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              TagScreen(repo: widget.repo, tag: t['tag']),
                        ),
                      ),
                    ),
                  ),
                ),
                if (tags.isEmpty)
                  const EmptyState(
                    'New conversations start with you',
                    'Add a hashtag to your next post.',
                  ),
                Text(
                  'Refreshed hourly · last 7 days · up to ${s.data!['sampleSize'] ?? 0} sampled public posts',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
      const SizedBox(height: 24),
      Text('Popular creators', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      FutureBuilder<Json>(
        future: popular,
        builder: (context, s) {
          if (s.hasError)
            return const EmptyState(
              'Creators unavailable',
              'Check your connection.',
            );
          if (!s.hasData) return const Skeleton();
          final people = List<Json>.from(s.data!['items']);
          return people.isEmpty
              ? const EmptyState(
                  'Your community is growing',
                  'Creators will appear as members join.',
                )
              : Column(children: people.take(5).map(person).toList());
        },
      ),
      const SizedBox(height: 24),
      Text(
        'Explore an interest',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: interests
            .map(
              (i) => ActionChip(
                label: Text(i),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        TagScreen(repo: widget.repo, tag: i.toLowerCase()),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    ],
  );
  Widget person(Json u) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: Avatar(u),
      title: Text(
        u['name'],
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        '@${u['username']} · ${u['followerCount'] ?? 0} followers',
      ),
      trailing: const VIcon('explore'),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileScreen(repo: widget.repo, id: u['id']),
        ),
      ),
    ),
  );
  int score(Json u) => List<String>.from(
    u['interests'] ?? [],
  ).where((v) => (widget.me['interests'] ?? []).contains(v)).length;
}

class TagScreen extends StatelessWidget {
  final SocialRepository repo;
  final String tag;
  const TagScreen({super.key, required this.repo, required this.tag});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('#$tag')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: StreamList(
        stream: repo.posts(tag: tag),
        builder: (p) => p.isEmpty
            ? const EmptyState(
                'Be the first to share',
                'This hashtag has no public posts yet.',
              )
            : Column(
                children: p.map((p) => PostCard(repo: repo, post: p)).toList(),
              ),
      ),
    ),
  );
}
