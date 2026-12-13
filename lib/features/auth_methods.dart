import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/authentication.dart';
import '../core/widgets.dart';
import 'registration.dart';
import 'country_picker.dart';

class AdditionalAuthMethods extends StatefulWidget {
  final bool register;
  final bool consent;
  const AdditionalAuthMethods({
    super.key,
    required this.register,
    required this.consent,
  });
  @override
  State<AdditionalAuthMethods> createState() => _AdditionalAuthMethodsState();
}

class _AdditionalAuthMethodsState extends State<AdditionalAuthMethods> {
  StreamSubscription<AuthState>? authSubscription;
  @override
  void initState() {
    super.initState();
    authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedIn &&
            state.session != null &&
            mounted)
          Navigator.popUntil(context, (r) => r.isFirst);
      },
      onError: (Object e) {
        if (mounted) setState(() => error = friendlyError(e));
      },
    );
  }

  @override
  void dispose() {
    authSubscription?.cancel();
    super.dispose();
  }

  bool busy = false;
  String? error;
  AuthenticationService get service =>
      AuthenticationService(Supabase.instance.client);
  bool allowed() {
    if (widget.register && !widget.consent) {
      setState(
        () => error =
            'Accept the configured Terms and Privacy Policy before registering.',
      );
      return false;
    }
    return true;
  }

  Future<void> google() async {
    if (!allowed()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.google();
      if (mounted && Supabase.instance.client.auth.currentSession == null)
        setState(
          () => error =
              'Complete Google sign-in in your browser, then return to VYBELLA.',
        );
      if (mounted && Supabase.instance.client.auth.currentSession != null)
        Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseMethod() async {
    if (!allowed()) return;
    final method = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose how to continue',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text('Use the method connected to your account.'),
              const SizedBox(height: 20),
              if (service.googleReady)
                OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, 'google'),
                  child: const Text('Continue with Google'),
                ),
              if (service.phoneReady)
                OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, 'phone'),
                  child: const Text('Continue with Phone Number'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Continue with email'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (method == 'google') await google();
    if (method == 'phone' && mounted)
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => widget.register
              ? const RegistrationWizard(initialMethod: 'phone')
              : const PhoneAuthScreen(),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      TextButton(
        onPressed: busy ? null : chooseMethod,
        child: Text(busy ? 'Opening sign-in…' : 'Use another way'),
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}

class PhoneAuthScreen extends StatefulWidget {
  final bool register, link;
  const PhoneAuthScreen({super.key, this.register = false, this.link = false});
  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final phone = TextEditingController(), code = TextEditingController();
  final form = GlobalKey<FormState>();
  Timer? countdown;
  DialCountry country = dialCountries.first;
  int seconds = 0;
  bool busy = false;
  String? normalized, error, linkingUser;
  AuthenticationService get service =>
      AuthenticationService(Supabase.instance.client);
  @override
  void initState() {
    super.initState();
    linkingUser = Supabase.instance.client.auth.currentUser?.id;
  }

  @override
  void dispose() {
    countdown?.cancel();
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  void startCountdown() {
    countdown?.cancel();
    seconds = 60;
    countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        seconds--;
        if (seconds <= 0) timer.cancel();
      });
    });
  }

  Future<void> send() async {
    if (seconds > 0 || busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final number =
          normalized ?? normalizePhone(phone.text, country: country.iso);
      await service.sendPhone(
        number,
        register: widget.register,
        link: widget.link,
      );
      if (mounted)
        setState(() {
          normalized = number;
          startCountdown();
        });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> verify() async {
    if (busy || !validPhoneOtp(code.text.trim())) {
      setState(() => error = 'Enter the six-digit SMS code.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.verifyPhone(
        normalized!,
        code.text.trim(),
        link: widget.link,
        expectedUser: linkingUser,
      );
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.link ? 'Link verified phone' : 'Continue with Phone Number',
      ),
    ),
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
                  const Center(child: Brand(size: 48)),
                  const SizedBox(height: 24),
                  Text(
                    normalized == null
                        ? 'Your number. Your people.'
                        : 'Check your messages.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    normalized == null
                        ? 'Choose your country, then enter your mobile number.'
                        : 'Your SMS request was accepted for $normalized. Enter the six-digit code if it arrives. Never share it.',
                  ),
                  const SizedBox(height: 20),
                  if (normalized == null)
                    CountryPicker(
                      value: country,
                      onChanged: (v) => setState(() => country = v),
                    ),
                  if (normalized == null)
                    TextFormField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      decoration: const InputDecoration(
                        labelText: 'Phone number',
                        hintText: '+254712345678',
                      ),
                      validator: (v) {
                        try {
                          normalizePhone(v ?? '', country: country.iso);
                          return null;
                        } catch (_) {
                          return 'Enter a valid phone number for your selected country.';
                        }
                      },
                    )
                  else
                    TextField(
                      controller: code,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      decoration: const InputDecoration(
                        labelText: 'Six-digit SMS code',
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
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : normalized == null
                        ? send
                        : verify,
                    child: busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            normalized == null
                                ? 'Send verification code'
                                : 'Verify code',
                          ),
                  ),
                  if (normalized != null) ...[
                    TextButton(
                      onPressed: busy || seconds > 0 ? null : send,
                      child: Text(
                        seconds > 0 ? 'Resend in ${seconds}s' : 'Resend code',
                      ),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              normalized = null;
                              code.clear();
                              error = null;
                            }),
                      child: const Text('Use another number'),
                    ),
                  ],
                  if (widget.link)
                    const Text(
                      'This verifies a phone for your signed-in account. An identity owned by another account will not be merged.',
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

class LinkedAccountsScreen extends StatefulWidget {
  const LinkedAccountsScreen({super.key});
  @override
  State<LinkedAccountsScreen> createState() => _LinkedAccountsScreenState();
}

class _LinkedAccountsScreenState extends State<LinkedAccountsScreen> {
  bool busy = false;
  String? error;
  AuthenticationService get service =>
      AuthenticationService(Supabase.instance.client);
  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.google(link: true);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> email() async {
    final address = TextEditingController(), password = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link email and password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: address,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            TextField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password (8+ characters)',
              ),
            ),
            const Text(
              'Confirm the email sent by Supabase. Existing-account conflicts are not merged.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send confirmation'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        if (!RegExp(
              r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
            ).hasMatch(address.text.trim()) ||
            password.text.length < 8)
          throw const FormatException(
            'Enter a valid email and a password with at least eight characters.',
          );
        await service.linkEmail(address.text, password.text);
        if (mounted)
          toast(context, 'Check your email to confirm the linked identity.');
      } catch (e) {
        if (mounted) setState(() => error = friendlyError(e));
      } finally {
        if (mounted) setState(() => busy = false);
      }
    }
    address.dispose();
    password.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: const Text('Sign-in methods')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Link methods while signed in to keep the same profile, posts, messages and permissions. Do not create a second account to link it later.',
              ),
              for (final identity in user?.identities ?? <UserIdentity>[])
                ListTile(
                  title: Text(identity.provider),
                  subtitle: const Text('Linked identity'),
                ),
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ListTile(
                title: const Text('Link Google'),
                enabled: !busy && service.googleReady,
                onTap: google,
                subtitle: Text(
                  service.googleReady
                      ? 'Verify with Google'
                      : 'Currently unavailable',
                ),
              ),
              ListTile(
                title: const Text('Link phone number'),
                enabled: !busy && service.phoneReady,
                subtitle: Text(
                  service.phoneReady
                      ? 'Verify ownership by SMS'
                      : 'Currently unavailable',
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PhoneAuthScreen(link: true),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Link email and password'),
                enabled: !busy,
                onTap: email,
              ),
              const Text(
                'Conflicting identities require account-owner support. No automatic data merge or identity unlink is offered.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
