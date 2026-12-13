import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/config.dart';
import 'auth_methods.dart';
import 'registration.dart';
import '../services/registration.dart';
import '../core/widgets.dart';
import '../core/icons.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 32,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Brand(size: 28),
                    ),
                    const SizedBox(height: 48),
                    Container(
                      height: 210,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(36),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            colors.primary.withValues(alpha: .16),
                            colors.tertiary.withValues(alpha: .08),
                          ],
                        ),
                      ),
                      child: const Center(
                        child: Brand(size: 96, wordmark: false),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Text(
                      'Your world.\nYour people.',
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                            letterSpacing: -1.3,
                          ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Share the moments that matter. Find your people. Stay a little closer.',
                      style: TextStyle(fontSize: 16, height: 1.55),
                    ),
                    const SizedBox(height: 32),
                    FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RegistrationWizard(),
                        ),
                      ),
                      child: const Text('Create Account'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AuthScreen(register: false),
                        ),
                      ),
                      child: const Text('Already have an account? Sign In'),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'A place to be yourself.',
                      textAlign: TextAlign.center,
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
}

Future<void> openLegal(BuildContext context, String url) async {
  if (url.isEmpty) {
    toast(context, 'This link is currently unavailable.');
    return;
  }
  await attempt(context, () async {
    if (!await launchUrl(Uri.parse(url)))
      throw Exception('Could not open link.');
  });
}

class AuthScreen extends StatefulWidget {
  final bool register;
  const AuthScreen({super.key, required this.register});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController(), password = TextEditingController();
  bool visible = false, busy = false, consent = false;
  bool get hasPolicies =>
      AppConfig.termsUrl.isNotEmpty && AppConfig.privacyUrl.isNotEmpty;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    if (widget.register && hasPolicies && !consent) {
      setState(() => error = 'Please accept the Terms and Privacy Policy.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      await auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.register
      ? const RegistrationWizard(initialMethod: 'email')
      : Scaffold(
          appBar: AppBar(title: const Brand(size: 30)),
          body: Center(
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 450),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          widget.register
                              ? 'Create your account.'
                              : 'Welcome back.',
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.register
                              ? 'Start with your email. Make it yours.'
                              : 'Your world is right where you left it.',
                        ),
                        const SizedBox(height: 28),
                        TextFormField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: const InputDecoration(labelText: 'Email'),
                          validator: (v) =>
                              RegExp(
                                r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                              ).hasMatch(v ?? '')
                              ? null
                              : 'Enter a valid email.',
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: password,
                          obscureText: !visible,
                          autofillHints: [
                            widget.register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          decoration: InputDecoration(
                            labelText: 'Password',
                            suffixIcon: IconButton(
                              tooltip: visible
                                  ? 'Hide password'
                                  : 'Show password',
                              onPressed: () =>
                                  setState(() => visible = !visible),
                              icon: const VIcon('eye'),
                            ),
                          ),
                          validator: (v) => (v?.length ?? 0) < 8
                              ? 'Use at least 8 characters.'
                              : null,
                          onFieldSubmitted: (_) => busy ? null : submit(),
                        ),
                        if (widget.register && hasPolicies)
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: consent,
                            onChanged: (v) => setState(() => consent = v!),
                            title: const Text(
                              'I accept the Terms and Privacy Policy.',
                            ),
                            subtitle: Wrap(
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      openLegal(context, AppConfig.termsUrl),
                                  child: const Text('Read Terms'),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      openLegal(context, AppConfig.privacyUrl),
                                  child: const Text('Read Privacy Policy'),
                                ),
                              ],
                            ),
                          ),
                        if (!widget.register)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ResetScreen(),
                                ),
                              ),
                              child: const Text('Forgot password?'),
                            ),
                          ),
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: busy || !AppConfig.emailEnabled
                              ? null
                              : submit,
                          child: busy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  widget.register ? 'Create account' : 'Log in',
                                ),
                        ),
                        AdditionalAuthMethods(
                          register: widget.register,
                          consent: !hasPolicies || consent,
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

class VerificationScreen extends StatelessWidget {
  const VerificationScreen({super.key});
  @override
  Widget build(BuildContext context) => PendingEmailScreen(
    email: Supabase.instance.client.auth.currentUser?.email ?? '',
    accepted: false,
  );
}

class ResetScreen extends StatefulWidget {
  const ResetScreen({super.key});
  @override
  State<ResetScreen> createState() => _ResetScreenState();
}

class _ResetScreenState extends State<ResetScreen> {
  final email = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Reset password')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 450),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (!validEmail(email.text)) {
                          toast(context, 'Enter a valid email address.');
                          return;
                        }
                        setState(() => busy = true);
                        await attempt(
                          context,
                          () => Supabase.instance.client.auth
                              .resetPasswordForEmail(
                                email.text.trim(),
                                redirectTo: AppConfig.authRedirect.isEmpty
                                    ? null
                                    : AppConfig.authRedirect,
                              ),
                          success:
                              'Reset request accepted. If this account is eligible, check your inbox and spam folder.',
                        );
                        if (mounted) setState(() => busy = false);
                      },
                child: const Text('Send reset link'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});
  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final password = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false;
  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Choose a new password')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 450),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: confirmation,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (password.text.length < 8 ||
                            password.text != confirmation.text) {
                          toast(
                            context,
                            'Use at least 8 characters and matching passwords.',
                          );
                          return;
                        }
                        setState(() => busy = true);
                        await attempt(context, () async {
                          await Supabase.instance.client.auth.updateUser(
                            UserAttributes(password: password.text),
                          );
                          await Supabase.instance.client.auth.signOut();
                        }, success: 'Password updated. Sign in again.');
                        if (mounted) setState(() => busy = false);
                      },
                child: const Text('Save password'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
