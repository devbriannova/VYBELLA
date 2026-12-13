import 'package:flutter/material.dart';
import 'dart:async';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:share_plus/share_plus.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/media.dart';
import '../core/icons.dart';
import '../core/config.dart';
import '../domain/use_cases.dart';
import 'composer.dart';
import 'stories.dart';
export 'stories.dart' show Stories, StoryScreen;
import 'profile.dart';

class FeedScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json me;
  const FeedScreen({super.key, required this.repo, required this.me});
  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  bool following = false;
  int refresh = 0;
  List<Json> older = [];
  String? cursor;
  bool exhausted = false, paging = false;
  Future<void> more() async {
    if (paging || exhausted) return;
    setState(() => paging = true);
    try {
      final page = await LoadFeedPage(widget.repo)(
        following: following,
        cursor: cursor,
      );
      final rows = page.items;
      for (final p in rows) {
        p['createdAt'] = DateTime.fromMillisecondsSinceEpoch(
          p['createdAtMs'] as int,
        );
      }
      if (mounted)
        setState(() {
          older.addAll(rows);
          cursor = page.nextCursor;
          exhausted = cursor == null;
        });
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    if (mounted) setState(() => paging = false);
  }

  void filter(bool value) => setState(() {
    following = value;
    older.clear();
    cursor = null;
    exhausted = false;
  });
  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () async {
      setState(() {
        refresh++;
        older.clear();
        cursor = null;
        exhausted = false;
      });
      await Future<void>.delayed(const Duration(milliseconds: 220));
    },
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Stories(repo: widget.repo, me: widget.me),
        const SizedBox(height: 18),
        Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ComposerScreen(repo: widget.repo, me: widget.me),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Avatar(widget.me),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Share a little of your world…',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const VIcon('image'),
                ],
              ),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Your daily connections',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('For you'),
              selected: !following,
              onSelected: (_) => filter(false),
            ),
            ChoiceChip(
              label: const Text('Following'),
              selected: following,
              onSelected: (_) => filter(true),
            ),
          ],
        ),
        const SizedBox(height: 16),
        StreamList(
          key: ValueKey(refresh),
          stream: widget.repo.collection('users/${widget.repo.uid}/following'),
          builder: (follows) => StreamList(
            stream: widget.repo.collection('users/${widget.repo.uid}/blocked'),
            builder: (blocked) => StreamList(
              stream: widget.repo.collection('users/${widget.repo.uid}/muted'),
              builder: (muted) => StreamList(
                stream: widget.repo.timeline(following: following),
                builder: (posts) {
                  final hidden = {
                    ...blocked.map((v) => v['id']),
                    ...muted.map((v) => v['id']),
                  };
                  final ids = follows.map((v) => v['id']).toSet();
                  final merged = <String, Json>{
                    for (final p in [...older, ...posts]) p['id']: p,
                  };
                  final items = merged.values
                      .where(
                        (p) =>
                            !hidden.contains(p['authorId']) &&
                            (!following ||
                                p['authorId'] == widget.repo.uid ||
                                ids.contains(p['authorId'])),
                      )
                      .toList();
                  items.sort((a, b) {
                    final ranked = following ? 0 : score(b).compareTo(score(a));
                    return ranked != 0
                        ? ranked
                        : ((b['createdAt'] as DateTime?)
                                      ?.millisecondsSinceEpoch ??
                                  0)
                              .compareTo(
                                (a['createdAt'] as DateTime?)
                                        ?.millisecondsSinceEpoch ??
                                    0,
                              );
                  });
                  if (items.isEmpty)
                    return EmptyState(
                      following
                          ? 'Your people, your feed'
                          : 'Make the first connection',
                      following
                          ? 'Follow creators in Explore to fill this space.'
                          : 'Share a post or invite a friend. Real posts will appear here.',
                    );
                  return Column(
                    children: [
                      ...items.map((p) => PostCard(repo: widget.repo, post: p)),
                      if (!exhausted)
                        OutlinedButton(
                          onPressed: paging ? null : more,
                          child: Text(paging ? 'Loading…' : 'Load more posts'),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
  int score(Json p) => List<String>.from(p['tags'] ?? [])
      .where(
        (t) => List<String>.from(
          widget.me['interests'] ?? [],
        ).map((v) => v.toLowerCase()).contains(t),
      )
      .length;
}

class PostCard extends StatefulWidget {
  final SocialRepository repo;
  final Json post;
  const PostCard({super.key, required this.repo, required this.post});
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool busy = false;
  Future<void> action(String name, [Json? data]) async {
    if (busy) return;
    setState(() => busy = true);
    await attempt(
      context,
      () => widget.repo.command(name, data ?? {'postId': widget.post['id']}),
    );
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    final repo = widget.repo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StreamBuilder<Json?>(
              stream: repo.user(p['authorId']),
              builder: (context, u) => Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ProfileScreen(repo: repo, id: p['authorId']),
                      ),
                    ),
                    child: Avatar(u.data),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.data?['name'] ?? 'Member',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '@${u.data?['username'] ?? 'member'} · ${relativeTime(p['createdAt'])}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Post options',
                    icon: const VIcon('more'),
                    onSelected: (v) {
                      if (v == 'delete') {
                        confirmDelete(context, () => action('deletePost'));
                      } else if (v == 'report') {
                        reportContent(context, repo, postId: p['id']);
                      } else {
                        action(v, {'targetId': p['authorId']});
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Report post'),
                      ),
                      if (p['authorId'] == repo.uid)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete post'),
                        )
                      else ...[
                        const PopupMenuItem(
                          value: 'toggleMute',
                          child: Text('Mute / unmute account'),
                        ),
                        const PopupMenuItem(
                          value: 'toggleBlock',
                          child: Text('Block / unblock account'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if ((p['text'] ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: SelectableText(
                  p['text'],
                  style: const TextStyle(fontSize: 15, height: 1.6),
                ),
              ),
            if (p['repostOf'] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Reposted from @${p['originalUsername'] ?? 'member'}',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            if ((p['media'] ?? []).isNotEmpty)
              MediaGallery(media: List<Json>.from(p['media'])),
            const SizedBox(height: 12),
            StreamList(
              compact: true,
              stream: repo.collection('posts/${p['id']}/likes'),
              builder: (likes) => Wrap(
                spacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: busy ? null : () => action('toggleLike'),
                    icon: VIcon(
                      'heart',
                      color: likes.any((v) => v['id'] == repo.uid)
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    label: Text('${p['likeCount'] ?? 0}'),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommentsScreen(repo: repo, post: p),
                      ),
                    ),
                    icon: const VIcon('chat'),
                    label: Text('${p['commentCount'] ?? 0}'),
                  ),
                  IconButton(
                    tooltip: 'Repost',
                    onPressed: busy ? null : () => action('repost'),
                    icon: const VIcon('repost'),
                  ),
                  IconButton(
                    tooltip: 'Share post',
                    onPressed: () => sharePost(context, p),
                    icon: const VIcon('share'),
                  ),
                  StreamList(
                    compact: true,
                    stream: repo.collection('users/${repo.uid}/bookmarks'),
                    builder: (saved) => IconButton(
                      tooltip: 'Bookmark',
                      onPressed: busy ? null : () => action('toggleBookmark'),
                      icon: VIcon(
                        'bookmark',
                        color: saved.any((v) => v['id'] == p['id'])
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> sharePost(BuildContext context, Json post) async {
  final url = AppConfig.publicUrl;
  if (url.isEmpty) {
    toast(context, 'The operator has not configured a public app URL.');
    return;
  }
  final text =
      '${post['text'] ?? 'A connection on VYBELLA'}\n${Uri.parse(url).replace(fragment: 'post/${post['id']}')}';
  final box = context.findRenderObject() as RenderBox?;
  await attempt(
    context,
    () => Share.share(
      text,
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

Future<void> confirmDelete(
  BuildContext context,
  Future<void> Function() action,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete this post?'),
      content: const Text('This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok == true) await action();
}

Future<void> reportContent(
  BuildContext context,
  SocialRepository repo, {
  String? postId,
  String? targetId,
}) async {
  String reason = 'Harassment';
  final note = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Report content'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButton<String>(
              isExpanded: true,
              value: reason,
              items: [
                'Harassment',
                'Hate or violence',
                'Spam',
                'Sexual content',
                'Privacy violation',
                'Other',
              ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => set(() => reason = v!),
            ),
            TextField(
              controller: note,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Additional context (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Send report'),
          ),
        ],
      ),
    ),
  );
  if (ok == true && context.mounted)
    await attempt(
      context,
      () => repo.command('report', {
        'postId': postId,
        'targetId': targetId,
        'reason': reason,
        'note': note.text,
      }),
      success: 'Report received. Our moderation queue will review it.',
    );
  note.dispose();
}

class MediaGallery extends StatelessWidget {
  final List<Json> media;
  const MediaGallery({super.key, required this.media});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 330,
    child: PageView(
      children: media
          .map(
            (m) => ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: m['type'] == 'video'
                  ? VideoTile(media: m)
                  : RemoteImage(
                      m['url'],
                      scope: m,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const EmptyState(
                        'Media unavailable',
                        'The file could not be loaded.',
                        icon: 'image',
                      ),
                      loadingBuilder: (_, child, p) => p == null
                          ? child
                          : const Center(child: CircularProgressIndicator()),
                    ),
            ),
          )
          .toList(),
    ),
  );
}

class VideoTile extends StatefulWidget {
  final Json media;
  const VideoTile({super.key, required this.media});
  @override
  State<VideoTile> createState() => _VideoTileState();
}

class _VideoTileState extends State<VideoTile> {
  Player? player;
  VideoController? controller;
  StreamSubscription<String>? subscription;
  String? error;
  @override
  void initState() {
    super.initState();
    try {
      MediaKit.ensureInitialized();
      player = Player();
      controller = VideoController(player!);
      subscription = player!.stream.error.listen((e) {
        if (mounted) setState(() => error = 'This video could not be played.');
      });
    } catch (_) {
      error = 'Video playback is unavailable on this device.';
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!opening) {
      opening = true;
      open();
    }
  }

  bool opening = false;
  Future<void> open() async {
    try {
      final url = await MediaSession.of(
        context,
      ).resolveMedia(widget.media['url'], scope: widget.media);
      await player?.open(Media(url), play: false);
    } catch (e) {
      if (mounted)
        setState(() => error = 'This video could not be authorized or loaded.');
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => error != null
      ? EmptyState('Playback unavailable', error!, icon: 'play')
      : controller == null
      ? const SizedBox.shrink()
      : Video(controller: controller!, controls: AdaptiveVideoControls);
}

class CommentsScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json post;
  const CommentsScreen({super.key, required this.repo, required this.post});
  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  final text = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Conversation')),
    body: Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: StreamList(
              stream: widget.repo.collection(
                'posts/${widget.post['id']}/comments',
                order: 'createdAt',
                descending: false,
              ),
              builder: (comments) => comments.isEmpty
                  ? const EmptyState(
                      'Start a thoughtful conversation',
                      'Leave the first comment.',
                      icon: 'chat',
                    )
                  : Column(
                      children: comments
                          .map(
                            (c) => StreamBuilder<Json?>(
                              stream: widget.repo.user(c['authorId']),
                              builder: (context, u) => ListTile(
                                leading: Avatar(u.data, radius: 18),
                                title: Text(c['text']),
                                subtitle: Text(
                                  '${u.data?['name'] ?? 'Member'} · ${relativeTime(c['createdAt'])}',
                                ),
                                trailing: c['authorId'] == widget.repo.uid
                                    ? IconButton(
                                        tooltip: 'Delete comment',
                                        onPressed: () => attempt(
                                          context,
                                          () => widget.repo
                                              .command('deleteComment', {
                                                'postId': widget.post['id'],
                                                'commentId': c['id'],
                                              }),
                                        ),
                                        icon: const VIcon('close'),
                                      )
                                    : null,
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      hintText: 'Add a kind thought…',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send comment',
                  onPressed: busy
                      ? null
                      : () async {
                          if (text.text.trim().isEmpty) return;
                          setState(() => busy = true);
                          try {
                            await widget.repo.command('comment', {
                              'postId': widget.post['id'],
                              'text': text.text.trim(),
                            });
                            text.clear();
                          } catch (e) {
                            if (mounted) toast(context, friendlyError(e));
                          }
                          if (mounted) setState(() => busy = false);
                        },
                  icon: VIcon(
                    'send',
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
