import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/repository.dart';
import '../services/app_state.dart';
import '../core/widgets.dart';
import '../core/icons.dart';
import '../core/config.dart';
import '../main.dart' show registerPush;
import 'auth.dart';
import 'auth_methods.dart';
import 'profile.dart';
import 'feed.dart';
import 'onboarding.dart';
import 'admin.dart';

class SettingsScreen extends StatefulWidget {
  final SocialRepository repo;
  final AppState state;
  final Json me;
  const SettingsScreen({
    super.key,
    required this.repo,
    required this.state,
    required this.me,
  });
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool private, discoverable;
  late Map<String, dynamic> prefs;
  @override
  void initState() {
    super.initState();
    private = widget.me['private'] == true;
    discoverable = widget.me['discoverable'] != false;
    prefs = Map<String, dynamic>.from(widget.me['notificationPrefs'] ?? {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            section('Your account'),
            ListTile(
              leading: const VIcon('profile'),
              title: Text(
                Supabase.instance.client.auth.currentUser?.email ??
                    Supabase.instance.client.auth.currentUser?.phone ??
                    'Your account',
              ),
              subtitle: const Text('Verified account'),
            ),
            ListTile(
              title: const Text('Edit profile'),
              trailing: const VIcon('profile'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      EditProfileScreen(repo: widget.repo, user: widget.me),
                ),
              ),
            ),
            ListTile(
              title: const Text('Change password'),
              enabled:
                  Supabase
                      .instance
                      .client
                      .auth
                      .currentUser
                      ?.email
                      ?.isNotEmpty ==
                  true,
              subtitle: const Text('Send a secure reset link to your email.'),
              onTap: () => attempt(
                context,
                () => Supabase.instance.client.auth.resetPasswordForEmail(
                  Supabase.instance.client.auth.currentUser!.email!,
                ),
                success: 'Reset link sent.',
              ),
            ),
            ListTile(
              title: const Text('Change username'),
              onTap: changeUsername,
            ),
            ListTile(
              title: const Text('Edit interests'),
              onTap: changeInterests,
            ),
            ListTile(
              title: const Text('Sign-in methods'),
              subtitle: const Text(
                'Link verified Google, phone or email identities',
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LinkedAccountsScreen()),
              ),
            ),
            section('Privacy & security'),
            SwitchListTile(
              title: const Text('Private profile'),
              subtitle: const Text(
                'Approve new followers. Existing posts retain their audience.',
              ),
              value: private,
              onChanged: (v) => attempt(context, () async {
                await widget.repo.updateProfile({'private': v});
                if (mounted) setState(() => private = v);
              }),
            ),
            SwitchListTile(
              title: const Text('Appear in discovery'),
              value: discoverable,
              onChanged: (v) => attempt(context, () async {
                await widget.repo.updateProfile({'discoverable': v});
                if (mounted) setState(() => discoverable = v);
              }),
            ),
            ListTile(
              title: const Text('Blocked accounts'),
              onTap: () => accounts('blocked'),
            ),
            ListTile(
              title: const Text('Muted accounts'),
              onTap: () => accounts('muted'),
            ),
            section('Notifications'),
            ...[
              'like',
              'comment',
              'follow',
              'mention',
              'message',
              'system',
            ].map(
              (type) => SwitchListTile(
                title: Text(
                  '${type[0].toUpperCase()}${type.substring(1)} notifications',
                ),
                value: prefs[type] != false,
                onChanged: (v) => attempt(context, () async {
                  final next = {...prefs, type: v};
                  await widget.repo.updateProfile({'notificationPrefs': next});
                  if (mounted) setState(() => prefs = next);
                }),
              ),
            ),
            ListTile(
              title: const Text('Enable device notifications'),
              subtitle: const Text(
                'Requires OS permission and push configuration. Windows uses in-app notifications.',
              ),
              onTap: () => attempt(context, () async {
                final result = await registerPush(widget.repo);
                if (context.mounted) toast(context, result);
              }),
            ),
            section('Appearance'),
            ListenableBuilder(
              listenable: widget.state,
              builder: (_, __) => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                ],
                selected: {widget.state.themeMode},
                onSelectionChanged: (v) => widget.state.setTheme(v.first),
              ),
            ),
            const SizedBox(height: 18),
            ListTile(
              title: const Text('Saved posts'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SavedPostsScreen(repo: widget.repo),
                ),
              ),
            ),
            section('Support'),
            FutureBuilder<bool>(
              future: (widget.repo as SupabaseSocialRepository)
                  .isAdministrator(),
              builder: (context, s) => s.data == true
                  ? ListTile(
                      title: const Text('Administrator dashboard'),
                      subtitle: const Text(
                        'Platform management · your social account stays active',
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AdministratorScreen(
                            repo: widget.repo as SupabaseSocialRepository,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox(),
            ),
            ListTile(
              title: const Text('Help & support'),
              onTap: () => attempt(context, () async {
                if (AppConfig.supportEmail.isEmpty)
                  throw Exception(
                    'The operator has not configured a support email.',
                  );
                if (!await launchUrl(
                  Uri(scheme: 'mailto', path: AppConfig.supportEmail),
                ))
                  throw Exception('No email app available.');
              }),
            ),
            ListTile(
              title: const Text('Terms of service'),
              onTap: () => openLegal(context, AppConfig.termsUrl),
            ),
            ListTile(
              title: const Text('Privacy policy'),
              onTap: () => openLegal(context, AppConfig.privacyUrl),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => attempt(context, () async {
                final p = await SharedPreferences.getInstance();
                for (final key in p.getKeys().where(
                  (k) => k.startsWith('draft:${widget.repo.uid}:'),
                )) {
                  await p.remove(key);
                }
                await widget.repo.command('clearTokens');
                await Supabase.instance.client.auth.signOut();
                if (context.mounted)
                  Navigator.popUntil(context, (r) => r.isFirst);
              }),
              icon: const VIcon('logout'),
              label: const Text('Log out'),
            ),
            TextButton(
              onPressed: () => deleteAccount(context),
              child: Text(
                'Delete account',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: 30),
            const Center(child: Brand(size: 30)),
          ],
        ),
      ),
    ),
  );

  Future<void> changeUsername() async {
    final controller = TextEditingController(text: widget.me['username']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Change username'),
        content: TextField(
          controller: controller,
          maxLength: 24,
          decoration: const InputDecoration(
            prefixText: '@',
            hintText: 'lowercase_username',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true && mounted)
      await attempt(
        context,
        () => widget.repo.command('changeUsername', {
          'username': controller.text.trim().toLowerCase(),
        }),
        success: 'Username updated.',
      );
    controller.dispose();
  }

  Future<void> changeInterests() async {
    final selected = Set<String>.from(widget.me['interests'] ?? []);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('What moves you?'),
          content: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: interests
                  .map(
                    (i) => FilterChip(
                      label: Text(i),
                      selected: selected.contains(i),
                      onSelected: (v) =>
                          set(() => v ? selected.add(i) : selected.remove(i)),
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted)
      await attempt(
        context,
        () => widget.repo.updateProfile({'interests': selected.toList()}),
        success: 'Interests updated.',
      );
  }

  Widget section(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
  void accounts(String kind) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('$kind accounts')),
          body: StreamList(
            stream: widget.repo.collection('users/${widget.repo.uid}/$kind'),
            builder: (list) => list.isEmpty
                ? const EmptyState('Nothing here', 'Your list is empty.')
                : ListView(
                    children: list
                        .map(
                          (u) => ListTile(
                            title: Text(u['name'] ?? u['id']),
                            trailing: TextButton(
                              onPressed: () => attempt(
                                context,
                                () => widget.repo.command(
                                  kind == 'blocked'
                                      ? 'toggleBlock'
                                      : 'toggleMute',
                                  {'targetId': u['id']},
                                ),
                              ),
                              child: Text(
                                kind == 'blocked' ? 'Unblock' : 'Unmute',
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> deleteAccount(BuildContext context) async {
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your VYBELLA account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Your profile, posts, media and authored messages will be queued for permanent erasure. Group conversations may remain for other members. This cannot be undone. Enter your password to confirm.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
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
            child: const Text('Delete permanently'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted)
      await attempt(context, () async {
        final user = Supabase.instance.client.auth.currentUser!;
        await Supabase.instance.client.auth.signInWithPassword(
          email: user.email!,
          password: password.text,
        );
        await widget.repo.command('deleteAccount');
        final p = await SharedPreferences.getInstance();
        for (final key in p.getKeys().where(
          (k) => k.startsWith('draft:${user.id}:'),
        )) {
          await p.remove(key);
        }
        await Supabase.instance.client.auth.signOut();
        if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
      });
    password.dispose();
  }
}

class SavedPostsScreen extends StatelessWidget {
  final SocialRepository repo;
  const SavedPostsScreen({super.key, required this.repo});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved posts')),
    body: StreamList(
      stream: repo.collection('users/${repo.uid}/bookmarks'),
      builder: (list) => list.isEmpty
          ? const EmptyState(
              'Keep a little inspiration',
              'Bookmark a post to find it here.',
              icon: 'bookmark',
            )
          : ListView(
              children: list
                  .map(
                    (b) => ListTile(
                      title: const Text('Saved post'),
                      subtitle: Text(b['text'] ?? ''),
                      onTap: () => attempt(context, () async {
                        final p = await repo.command('getPost', {
                          'postId': b['id'],
                        });
                        if (context.mounted)
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SavedDetail(
                                repo: repo,
                                post: Map<String, dynamic>.from(p),
                              ),
                            ),
                          );
                      }),
                    ),
                  )
                  .toList(),
            ),
    ),
  );
}

class SavedDetail extends StatelessWidget {
  final SocialRepository repo;
  final Json post;
  const SavedDetail({super.key, required this.repo, required this.post});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Saved post')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: PostCard(repo: repo, post: post),
    ),
  );
}
