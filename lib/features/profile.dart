import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../core/media.dart';
import '../core/icons.dart';
import '../core/config.dart';
import 'composer.dart';
import 'feed.dart';
import 'stories.dart';
import 'chats.dart';

class ProfileScreen extends StatelessWidget {
  final SocialRepository repo;
  final String id;
  final bool embedded;
  const ProfileScreen({
    super.key,
    required this.repo,
    required this.id,
    this.embedded = false,
  });
  @override
  Widget build(BuildContext context) {
    final body = StreamBuilder<Json?>(
      stream: repo.user(id),
      builder: (context, s) {
        if (s.hasError)
          return const EmptyState(
            'Profile unavailable',
            'You may not have access to this profile.',
          );
        if (s.connectionState == ConnectionState.waiting)
          return const Skeleton();
        if (s.data == null)
          return const EmptyState(
            'Profile not found',
            'This account is no longer available.',
          );
        final u = s.data!;
        final own = id == repo.uid;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    child: SizedBox(
                      height: 170,
                      width: double.infinity,
                      child: (u['coverUrl'] ?? '').isEmpty
                          ? const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF7543DC),
                                    Color(0xFFE34C99),
                                  ],
                                ),
                              ),
                              child: Center(
                                child: Brand(size: 64, wordmark: false),
                              ),
                            )
                          : RemoteImage(
                              u['coverUrl'],
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox(),
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ProfileStoryAvatar(repo: repo, user: u, size: 106),
                            const Spacer(),
                            if (own)
                              OutlinedButton(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        EditProfileScreen(repo: repo, user: u),
                                  ),
                                ),
                                child: const Text('Edit profile'),
                              )
                            else
                              FollowButton(repo: repo, target: u),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Share profile',
                              onPressed: () => shareProfile(context, u),
                              icon: const VIcon('share'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          u['name'],
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text('@${u['username']}'),
                        if (u['administratorTitle'] != null)
                          AdministratorBadge(
                            title: u['administratorTitle'] as String,
                          ),
                        const SizedBox(height: 12),
                        Text(
                          u['bio'] ?? '',
                          style: const TextStyle(height: 1.5),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 24,
                          children: [
                            Text('${u['postCount'] ?? 0} posts'),
                            TextButton(
                              onPressed: () =>
                                  showConnections(context, 'followers'),
                              child: Text(
                                '${u['followerCount'] ?? 0} followers',
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  showConnections(context, 'following'),
                              child: Text(
                                '${u['followingCount'] ?? 0} following',
                              ),
                            ),
                          ],
                        ),
                        if (!own)
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => attempt(context, () async {
                                  final result = await repo.command(
                                    'createConversation',
                                    {
                                      'members': [id],
                                    },
                                  );
                                  if (context.mounted)
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ConversationScreen(
                                          repo: repo,
                                          id: result['id'],
                                        ),
                                      ),
                                    );
                                }),
                                icon: const VIcon('chat'),
                                label: const Text('Message'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    reportContent(context, repo, targetId: id),
                                child: const Text('Report account'),
                              ),
                              TextButton(
                                onPressed: () => attempt(
                                  context,
                                  () => repo.command('toggleBlock', {
                                    'targetId': id,
                                  }),
                                  success: 'Block preference updated.',
                                ),
                                child: const Text('Block / unblock'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Their world, in moments',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            StreamList(
              stream: repo.posts(author: id),
              builder: (posts) {
                if (posts.isEmpty)
                  return EmptyState(
                    own ? 'Your story starts here' : 'No public posts yet',
                    own
                        ? 'Share your first moment with your people.'
                        : 'Follow this creator to see followers-only moments.',
                  );
                final media = posts
                    .where((p) => (p['media'] ?? []).isNotEmpty)
                    .toList();
                return Column(
                  children: [
                    if (media.isNotEmpty)
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                            ),
                        itemCount: media.length,
                        itemBuilder: (context, i) {
                          final m = media[i]['media'][0];
                          return InkWell(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Scaffold(
                                  appBar: AppBar(title: const Text('Post')),
                                  body: SingleChildScrollView(
                                    padding: const EdgeInsets.all(20),
                                    child: PostCard(repo: repo, post: media[i]),
                                  ),
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: m['type'] == 'video'
                                  ? const Center(child: VIcon('play'))
                                  : RemoteImage(
                                      m['url'],
                                      scope: {
                                        ...Map<String, dynamic>.from(m),
                                        'postId': media[i]['id'],
                                      },
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) =>
                                          const Center(child: VIcon('image')),
                                    ),
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 16),
                    ...posts.map((p) => PostCard(repo: repo, post: p)),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
    return embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Profile')),
            body: body,
          );
  }

  Future<void> shareProfile(BuildContext context, Json u) async {
    if (AppConfig.publicUrl.isEmpty) {
      toast(context, 'A public app URL has not been configured.');
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    await attempt(
      context,
      () => Share.share(
        'Meet @${u['username']} on VYBELLA. ${Uri.parse(AppConfig.publicUrl).replace(fragment: 'profile/$id')}',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  void showConnections(BuildContext context, String kind) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(kind)),
          body: SingleChildScrollView(
            child: StreamList(
              stream: repo.collection('users/$id/$kind'),
              builder: (list) => Column(
                children: list
                    .map(
                      (v) => StreamBuilder<Json?>(
                        stream: repo.user(v['id']),
                        builder: (context, u) => ListTile(
                          leading: Avatar(u.data),
                          title: Text(u.data?['name'] ?? 'Member'),
                          subtitle: Text('@${u.data?['username'] ?? 'member'}'),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  ProfileScreen(repo: repo, id: v['id']),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class FollowButton extends StatelessWidget {
  final SocialRepository repo;
  final Json target;
  const FollowButton({super.key, required this.repo, required this.target});
  @override
  Widget build(BuildContext context) => StreamList(
    compact: true,
    stream: repo.collection('users/${repo.uid}/following'),
    builder: (f) => StreamList(
      compact: true,
      stream: repo.collection('users/${target['id']}/followRequests'),
      builder: (requests) {
        final followed = f.any((v) => v['id'] == target['id']);
        final requested = requests.any((v) => v['id'] == repo.uid);
        return FilledButton(
          onPressed: () => attempt(
            context,
            () => repo.command('toggleFollow', {'targetId': target['id']}),
          ),
          child: Text(
            followed
                ? 'Following'
                : requested
                ? 'Requested'
                : 'Follow',
          ),
        );
      },
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json user;
  const EditProfileScreen({super.key, required this.repo, required this.user});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController name, bio;
  late String photo, cover;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.user['name']);
    bio = TextEditingController(text: widget.user['bio']);
    photo = widget.user['photoUrl'] ?? '';
    cover = widget.user['coverUrl'] ?? '';
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> image(bool isCover) async {
    setState(() => busy = true);
    await attempt(context, () async {
      final media = await pickMedia(
        widget.repo,
        imagesOnly: true,
        maxFiles: 1,
        bucket: isCover ? 'covers' : 'avatars',
      );
      if (media.isNotEmpty && mounted)
        setState(
          () =>
              isCover ? cover = media.first['url'] : photo = media.first['url'],
        );
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit profile')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: Avatar({'name': name.text, 'photoUrl': photo}, radius: 48),
            ),
            TextButton(
              onPressed: busy ? null : () => image(false),
              child: const Text('Change profile photo'),
            ),
            TextButton(
              onPressed: busy ? null : () => image(true),
              child: const Text('Change cover image'),
            ),
            TextField(
              controller: name,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: bio,
              maxLines: 4,
              maxLength: 240,
              decoration: const InputDecoration(labelText: 'Biography'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      try {
                        await widget.repo.updateProfile({
                          'name': name.text.trim(),
                          'bio': bio.text.trim(),
                          'photoUrl': photo,
                          'coverUrl': cover,
                        });
                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        if (mounted) toast(context, friendlyError(e));
                      }
                      if (mounted) setState(() => busy = false);
                    },
              child: Text(busy ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
      ),
    ),
  );
}
