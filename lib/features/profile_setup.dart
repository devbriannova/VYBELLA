import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/repository.dart';
import '../services/registration.dart';
import '../domain/models.dart';
import '../core/widgets.dart';
import '../core/theme.dart';
import 'composer.dart';

/// Completes the existing profile RPCs; it never replaces users or grants roles.
class ProfileSetupJourney extends StatefulWidget {
  final SocialRepository repo;
  const ProfileSetupJourney({super.key, required this.repo});
  @override
  State<ProfileSetupJourney> createState() => _ProfileSetupJourneyState();
}

class _ProfileSetupJourneyState extends State<ProfileSetupJourney> {
  final name = TextEditingController(),
      username = TextEditingController(),
      bio = TextEditingController();
  final form = GlobalKey<FormState>();
  DateTime? dob;
  String? photo, error;
  int step = 0;
  Map<String, dynamic>? savedDraft;
  bool busy = false, loading = true, checking = false;
  bool? available;
  String? checkedUsername;
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    final draft = await RegistrationDraft.load();
    final user = Supabase.instance.client.auth.currentUser!;
    if (draft != null && RegistrationDraft.matches(draft, user)) {
      savedDraft = draft;
      name.text = draft['name'] ?? '';
      username.text = draft['username'] ?? '';
      dob = DateTime.tryParse(draft['dob'] ?? '');
      if (name.text.isNotEmpty &&
          ProfileValidation.username(username.text) == null &&
          dob != null)
        step = 3;
    } else {
      name.text =
          user.userMetadata?['full_name'] ?? user.userMetadata?['name'] ?? '';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    debounce?.cancel();
    name.dispose();
    username.dispose();
    bio.dispose();
    super.dispose();
  }

  void check(String value) {
    debounce?.cancel();
    setState(() {
      available = null;
      checkedUsername = null;
      checking = false;
    });
    if (ProfileValidation.username(value) != null) return;
    debounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted) return;
      setState(() => checking = true);
      try {
        final result = await RegistrationService(
          Supabase.instance.client,
        ).available(value);
        if (mounted && username.text == value)
          setState(() {
            available = result;
            checkedUsername = value;
            error = null;
          });
      } catch (e) {
        if (mounted) setState(() => error = friendlyError(e));
      } finally {
        if (mounted) setState(() => checking = false);
      }
    });
  }

  Future<void> next() async {
    if (busy || !(form.currentState?.validate() ?? true)) return;
    if (step == 1 && (available != true || checkedUsername != username.text)) {
      setState(() => error = 'Choose an available username.');
      return;
    }
    if (step == 2 &&
        (dob == null || ProfileValidation.age(dob!, DateTime.now()) < 13)) {
      setState(() => error = 'You must be at least 13 to join.');
      return;
    }
    if (step < 4) {
      setState(() {
        step++;
        error = null;
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Unique constraint arbitrates races even after a successful availability check.
      await widget.repo.command('finishRegistration', {
        'name': name.text.trim(),
        'username': username.text.trim().toLowerCase(),
        'dob': dob!.toIso8601String(),
        'bio': bio.text.trim(),
        'photoUrl': photo ?? '',
        'interests': <String>[],
        'private': false,
        'discoverable': true,
        'firstName': savedDraft?['firstName'] ?? '',
        'lastName': savedDraft?['lastName'] ?? '',
      });
      await RegistrationDraft.clear();
    } catch (e) {
      if (mounted)
        setState(() {
          error = friendlyError(e);
          if (e.toString().contains('23505')) {
            step = 1;
            available = false;
          }
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Brand(size: 28),
      leading: step > 0
          ? IconButton(
              tooltip: 'Back',
              onPressed: busy
                  ? null
                  : () => setState(() {
                      step--;
                      error = null;
                    }),
              icon: const Icon(Icons.arrow_back),
            )
          : null,
      actions: [
        TextButton(
          onPressed: busy
              ? null
              : () => Supabase.instance.client.auth.signOut(),
          child: const Text('Sign out'),
        ),
      ],
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Profile setup · ${step + 1} of 5'),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(value: (step + 1) / 5),
                        const SizedBox(height: 24),
                        Text(
                          [
                            'Your verified account.',
                            'Choose your username.',
                            'Your birthday stays private.',
                            'Make it yours.',
                            'You’re verified. Welcome!',
                          ][step],
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 24),
                        if (step == 0) ...[
                          const Text(
                            'Your email, phone or Google identity is verified. Add a name to finish your profile.',
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: name,
                            maxLength: 60,
                            decoration: const InputDecoration(
                              labelText: 'Display name',
                            ),
                            validator: (v) => (v ?? '').trim().isEmpty
                                ? 'Enter a display name.'
                                : null,
                          ),
                        ],
                        if (step == 1) ...[
                          TextFormField(
                            controller: username,
                            maxLength: 24,
                            onChanged: check,
                            decoration: const InputDecoration(
                              labelText: 'Unique username',
                              prefixText: '@',
                            ),
                            validator: ProfileValidation.username,
                          ),
                          Text(
                            checking
                                ? 'Checking…'
                                : available == true
                                ? 'Available'
                                : available == false
                                ? 'Username already taken'
                                : '3–24 lowercase letters, numbers or underscores',
                          ),
                        ],
                        if (step == 2)
                          ListTile(
                            title: const Text('Date of birth'),
                            subtitle: Text(
                              dob == null
                                  ? 'Minimum age: 13'
                                  : '${dob!.day}/${dob!.month}/${dob!.year}',
                            ),
                            trailing: const Icon(Icons.calendar_month),
                            onTap: () async {
                              final value = await showDatePicker(
                                context: context,
                                initialDate:
                                    dob ?? DateTime(DateTime.now().year - 18),
                                firstDate: DateTime(1900),
                                lastDate: DateTime.now(),
                              );
                              if (value != null && mounted)
                                setState(() => dob = value);
                            },
                          ),
                        if (step == 3) ...[
                          Center(
                            child: Avatar({
                              'name': name.text,
                              'photoUrl': photo,
                            }, radius: 44),
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    setState(() {
                                      busy = true;
                                      error = null;
                                    });
                                    try {
                                      final media = await pickMedia(
                                        widget.repo,
                                        imagesOnly: true,
                                        maxFiles: 1,
                                        bucket: 'avatars',
                                      );
                                      if (mounted && media.isNotEmpty)
                                        setState(
                                          () => photo = media.first['url'],
                                        );
                                    } catch (e) {
                                      if (mounted)
                                        setState(
                                          () => error = friendlyError(e),
                                        );
                                    } finally {
                                      if (mounted) setState(() => busy = false);
                                    }
                                  },
                            child: const Text('Upload profile picture'),
                          ),
                          TextFormField(
                            controller: bio,
                            maxLength: 240,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Short biography (optional)',
                            ),
                          ),
                          const Text(
                            'Photo and biography are optional. You can change them in your profile later.',
                          ),
                        ],
                        if (step == 4) ...[
                          Center(
                            child: Avatar({
                              'name': name.text,
                              'photoUrl': photo,
                            }, radius: 44),
                          ),
                          const SizedBox(height: 20),
                          Text(name.text, textAlign: TextAlign.center),
                          Text(
                            '@${username.text}',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
                          const Text(
                            'Your account is authenticated. Enter VYBELLA to save this profile and start connecting.',
                          ),
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        if (busy) const LinearProgressIndicator(),
                        const SizedBox(height: 24),
                        GradientButton(
                          onPressed: busy || checking ? null : next,
                          label: step == 4
                              ? 'Enter VYBELLA'
                              : step == 3
                              ? 'Continue / skip optional fields'
                              : 'Continue',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}
