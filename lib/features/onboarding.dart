import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/repository.dart';
import '../core/widgets.dart';
import '../domain/models.dart';
import 'composer.dart';

const interests = [
  'Design',
  'Photography',
  'Music',
  'Travel',
  'Technology',
  'Art',
  'Food',
  'Wellbeing',
  'Books',
  'Film',
  'Nature',
  'Gaming',
];

class OnboardingScreen extends StatefulWidget {
  final SocialRepository repo;
  const OnboardingScreen({super.key, required this.repo});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      username = TextEditingController(),
      bio = TextEditingController();
  DateTime? dob;
  String? photo, gender;
  Set<String> selected = {};
  bool busy = false;
  int step = 0;
  @override
  void dispose() {
    name.dispose();
    username.dispose();
    bio.dispose();
    super.dispose();
  }

  Future<void> next() async {
    if (step == 0) {
      if (!form.currentState!.validate()) return;
      if (dob == null) {
        toast(context, 'Choose your date of birth.');
        return;
      }
      if (ProfileValidation.age(dob!, DateTime.now()) < 13) {
        toast(context, 'You must be at least 13 to join VYBELLA.');
        return;
      }
      setState(() => step = 1);
      return;
    }
    if (selected.isEmpty) {
      toast(context, 'Choose at least one interest to personalize your world.');
      return;
    }
    setState(() => busy = true);
    await attempt(
      context,
      () => widget.repo.command('completeOnboarding', {
        'name': name.text.trim(),
        'username': username.text.trim().toLowerCase(),
        'bio': bio.text.trim(),
        'dob': dob!.toIso8601String(),
        'photoUrl': photo ?? '',
        'gender': gender ?? '',
        'interests': selected.toList(),
        'discoverable': true,
        'private': false,
      }),
    );
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Brand(size: 32),
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => attempt(
                  context,
                  () => Supabase.instance.client.auth.signOut(),
                ),
          child: const Text('Log out'),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Form(
          key: form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Step ${step + 1} of 4',
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (step + 1) / 4,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 24),
              Text(
                step == 0 ? 'Make yourself at home.' : 'What moves you?',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                step == 0
                    ? 'A few details, a whole new world.'
                    : 'Choose the things you love. We’ll help you find your people.',
              ),
              const SizedBox(height: 24),
              if (step == 0) ...[
                Center(
                  child: Column(
                    children: [
                      Avatar({
                        'name': name.text,
                        'photoUrl': photo,
                      }, radius: 44),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                await attempt(context, () async {
                                  final media = await pickMedia(
                                    widget.repo,
                                    imagesOnly: true,
                                    maxFiles: 1,
                                    bucket: 'avatars',
                                  );
                                  if (media.isNotEmpty && mounted)
                                    setState(() => photo = media.first['url']);
                                });
                              },
                        child: const Text('Add profile photo'),
                      ),
                    ],
                  ),
                ),
                TextFormField(
                  controller: name,
                  maxLength: 60,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Add your name.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: username,
                  maxLength: 24,
                  decoration: const InputDecoration(
                    labelText: 'Unique username',
                    prefixText: '@',
                  ),
                  validator: ProfileValidation.username,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Date of birth (private)'),
                  subtitle: Text(
                    dob == null
                        ? 'You must be at least 13 to join.'
                        : '${dob!.day}/${dob!.month}/${dob!.year}',
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: DateTime(DateTime.now().year - 18),
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                      );
                      if (d != null && mounted) setState(() => dob = d);
                    },
                    child: const Text('Choose'),
                  ),
                ),
                TextFormField(
                  controller: bio,
                  maxLength: 240,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Biography'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: gender,
                  decoration: const InputDecoration(
                    labelText: 'Gender (optional, private)',
                  ),
                  items:
                      [
                            'Woman',
                            'Man',
                            'Non-binary',
                            'Self-described',
                            'Prefer not to say',
                          ]
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                  onChanged: (v) => setState(() => gender = v),
                ),
              ] else ...[
                Wrap(
                  spacing: 10,
                  runSpacing: 12,
                  children: interests
                      .map(
                        (i) => FilterChip(
                          label: Text(i),
                          selected: selected.contains(i),
                          onSelected: (v) => setState(
                            () => v ? selected.add(i) : selected.remove(i),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 24),
                const EmptyState(
                  'There’s room for all of you',
                  'Your interests help us suggest connections. You can change them later.',
                ),
              ],
              const SizedBox(height: 26),
              FilledButton(
                onPressed: busy ? null : next,
                child: Text(
                  busy
                      ? 'Saving…'
                      : step == 0
                      ? 'Continue'
                      : 'Find my people',
                ),
              ),
              if (step > 0)
                TextButton(
                  onPressed: busy ? null : () => setState(() => step--),
                  child: const Text('Back'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class FollowOnboardingScreen extends StatefulWidget {
  final SocialRepository repo;
  final Json me;
  const FollowOnboardingScreen({
    super.key,
    required this.repo,
    required this.me,
  });
  @override
  State<FollowOnboardingScreen> createState() => _FollowOnboardingScreenState();
}

class _FollowOnboardingScreenState extends State<FollowOnboardingScreen> {
  final Set<String> following = {};
  bool privacyStep = false,
      busy = false,
      private = false,
      discoverable = true,
      confirmed = false;
  Future<void> finish() async {
    if (!confirmed) {
      toast(context, 'Please confirm your privacy choices.');
      return;
    }
    setState(() => busy = true);
    await attempt(
      context,
      () => widget.repo.command('finishOnboarding', {
        'followIds': following.toList(),
        'private': private,
        'discoverable': discoverable,
      }),
      success: 'Welcome to your world.',
    );
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Brand(size: 32),
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => attempt(
                  context,
                  () => Supabase.instance.client.auth.signOut(),
                ),
          child: const Text('Log out'),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 660),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              privacyStep ? 'Step 4 of 4' : 'Step 3 of 4',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: privacyStep ? 1 : .75,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 24),
            Text(
              privacyStep ? 'Your world. Your rules.' : 'A few people to know.',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              privacyStep
                  ? 'Choose how you connect. You can change these settings anytime.'
                  : 'Real members with shared interests. Follow a few, or skip this step.',
            ),
            const SizedBox(height: 20),
            if (!privacyStep)
              StreamList(
                stream: widget.repo.users(),
                builder: (users) {
                  final list = users
                      .where((u) => u['id'] != widget.repo.uid)
                      .toList();
                  int score(Json u) => List<String>.from(u['interests'] ?? [])
                      .where((i) => (widget.me['interests'] ?? []).contains(i))
                      .length;
                  list.sort((a, b) => score(b).compareTo(score(a)));
                  return list.isEmpty
                      ? const EmptyState(
                          'Your community is just beginning',
                          'You can invite friends once you’re inside.',
                        )
                      : Column(
                          children: list
                              .take(15)
                              .map(
                                (u) => Card(
                                  child: CheckboxListTile(
                                    value: following.contains(u['id']),
                                    onChanged: (v) => setState(
                                      () => v!
                                          ? following.add(u['id'])
                                          : following.remove(u['id']),
                                    ),
                                    secondary: Avatar(u),
                                    title: Text(u['name']),
                                    subtitle: Text(
                                      '@${u['username']}${u['private'] == true ? ' · Approval required' : ''}',
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        );
                },
              )
            else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Private profile'),
                subtitle: const Text(
                  'Approve new followers. New posts default to followers only.',
                ),
                value: private,
                onChanged: (v) => setState(() => private = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Appear in discovery'),
                subtitle: const Text(
                  'Let people with shared interests find your profile.',
                ),
                value: discoverable,
                onChanged: (v) => setState(() => discoverable = v),
              ),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Your date of birth and gender are private. Profile names and biographies remain visible to signed-in members. Only-me and followers-only content have restricted access.',
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: confirmed,
                onChanged: (v) => setState(() => confirmed = v!),
                title: const Text('These are my chosen privacy preferences.'),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy
                  ? null
                  : privacyStep
                  ? finish
                  : () => setState(() => privacyStep = true),
              child: Text(
                busy
                    ? 'Finishing…'
                    : privacyStep
                    ? 'Enter my world'
                    : 'Continue',
              ),
            ),
            if (privacyStep)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() => privacyStep = false),
                child: const Text('Back'),
              ),
          ],
        ),
      ),
    ),
  );
}
