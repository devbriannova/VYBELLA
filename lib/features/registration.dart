import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config.dart';
import '../core/widgets.dart';
import '../core/theme.dart';
import '../domain/models.dart';
import '../services/registration.dart';
import '../services/authentication.dart';
import 'auth.dart';
import 'country_picker.dart';

class RegistrationWizard extends StatefulWidget {
  final String? initialMethod;
  const RegistrationWizard({super.key, this.initialMethod});
  @override
  State<RegistrationWizard> createState() => _RegistrationWizardState();
}

class _RegistrationWizardState extends State<RegistrationWizard> {
  final form = GlobalKey<FormState>();
  final first = TextEditingController(),
      last = TextEditingController(),
      name = TextEditingController(),
      username = TextEditingController(),
      contact = TextEditingController(),
      password = TextEditingController(),
      confirm = TextEditingController(),
      otp = TextEditingController();
  int step = 0, seconds = 0;
  String method = 'email';
  DateTime? dob;
  bool busy = false, checking = false, consent = false, showPassword = false;
  bool? available;
  String? error, checkedUsername, phone;
  Timer? debounce, countdown;
  StreamSubscription<AuthState>? subscription;
  DialCountry country = dialCountries.first;
  SupabaseClient get client => Supabase.instance.client;
  @override
  void initState() {
    super.initState();
    if (widget.initialMethod != null) {
      method = widget.initialMethod!;
      step = 1;
    }
    subscription = client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.signedIn &&
            state.session != null &&
            mounted) {
          Navigator.popUntil(context, (r) => r.isFirst);
        }
      },
      onError: (Object e) {
        if (mounted) setState(() => error = friendlyError(e));
      },
    );
  }

  @override
  void dispose() {
    debounce?.cancel();
    countdown?.cancel();
    subscription?.cancel();
    for (final c in [
      first,
      last,
      name,
      username,
      contact,
      password,
      confirm,
      otp,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void cooldown() {
    countdown?.cancel();
    seconds = 60;
    countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        seconds--;
        if (seconds <= 0) t.cancel();
      });
    });
  }

  Future<void> checkUsername(String value) async {
    debounce?.cancel();
    setState(() {
      available = null;
      checkedUsername = null;
      checking = false;
    });
    final candidate = value.trim().toLowerCase();
    if (ProfileValidation.username(candidate) != null) return;
    debounce = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted) return;
      setState(() => checking = true);
      try {
        final result = await RegistrationService(client).available(candidate);
        if (mounted && username.text.trim().toLowerCase() == candidate)
          setState(() {
            available = result;
            checkedUsername = candidate;
            error = null;
          });
      } catch (e) {
        if (mounted) setState(() => error = friendlyError(e));
      } finally {
        if (mounted) setState(() => checking = false);
      }
    });
  }

  Map<String, dynamic> draft(String address) => {
    'firstName': first.text.trim(),
    'lastName': last.text.trim(),
    'name': name.text.trim().isEmpty
        ? '${first.text.trim()} ${last.text.trim()}'.trim()
        : name.text.trim(),
    'username': username.text.trim().toLowerCase(),
    'dob': dob!.toIso8601String(),
    'method': method,
    'contact': address,
  };
  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AuthenticationService(client).google();
      if (mounted) {
        if (client.auth.currentSession != null) {
          Navigator.popUntil(context, (r) => r.isFirst);
        } else {
          setState(
            () => error =
                'Finish sign-in in your browser. You can return here if you cancel.',
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> next() async {
    if (busy || !(form.currentState?.validate() ?? true)) return;
    if (step == 2 &&
        (checking ||
            available != true ||
            checkedUsername != username.text.trim().toLowerCase())) {
      setState(() => error = 'Choose a username confirmed as available.');
      return;
    }
    if (step == 3 &&
        (dob == null || ProfileValidation.age(dob!, DateTime.now()) < 13)) {
      setState(() => error = 'You must be at least 13 to join VYBELLA.');
      return;
    }
    if (step < 4) {
      setState(() {
        step++;
        error = null;
      });
      return;
    }
    if (step == 4) {
      if ((AppConfig.termsUrl.isNotEmpty || AppConfig.privacyUrl.isNotEmpty) &&
          !consent) {
        setState(() => error = 'Accept the Terms and Privacy Policy.');
        return;
      }
      setState(() {
        busy = true;
        error = null;
      });
      try {
        final address = method == 'phone'
            ? normalizePhone(contact.text, country: country.iso)
            : contact.text.trim();
        await RegistrationDraft.save(draft(address));
        if (method == 'phone') {
          await AuthenticationService(
            client,
          ).sendPhone(address, register: true);
          if (mounted)
            setState(() {
              phone = address;
              step = 5;
              cooldown();
            });
        } else {
          final response = await RegistrationService(
            client,
          ).createEmail(address, password.text);
          password.clear();
          confirm.clear();
          if (response.session != null) {
            if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
          } else if (mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    PendingEmailScreen(email: address, accepted: true),
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) setState(() => error = friendlyError(e));
      } finally {
        if (mounted) setState(() => busy = false);
      }
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AuthenticationService(client).verifyPhone(phone!, otp.text.trim());
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resendPhone() async {
    if (seconds > 0 || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await AuthenticationService(client).sendPhone(phone!, register: true);
      if (mounted) setState(cooldown);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    TextEditingController c,
    String label, {
    int? max,
    String? Function(String?)? validate,
    bool secret = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: c,
      maxLength: max,
      obscureText: secret && !showPassword,
      decoration: InputDecoration(labelText: label),
      validator: validate,
      onChanged: c == username
          ? checkUsername
          : c == password
          ? (_) => setState(() {})
          : null,
    ),
  );
  @override
  Widget build(BuildContext context) {
    const titles = [
      'A place to be yourself.',
      'Let’s get to know you.',
      'Make your name unique.',
      'When were you born?',
      'Secure your account.',
      'Verify your number.',
    ];
    return PopScope(
      canPop: step == 0 || busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !busy)
          setState(() {
            step--;
            error = null;
          });
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Brand(size: 28),
          leading: step == 0
              ? null
              : IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          step--;
                          error = null;
                        }),
                ),
        ),
        body: SafeArea(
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
                      Text(
                        'Account setup · ${step + 1} of 6',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: (step + 1) / 6,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        titles[step],
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        step == 0
                            ? 'Choose how to start. Verified Google accounts skip credentials and verification.'
                            : step == 3
                            ? 'Your date of birth stays private. The current platform minimum age is 13.'
                            : step == 5
                            ? 'SMS request accepted for $phone. Enter the code if it arrives.'
                            : 'Your progress is kept when you go back.',
                      ),
                      const SizedBox(height: 24),
                      if (step == 0) ...[
                        GradientButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  method = 'email';
                                  step = 1;
                                }),
                          label: 'Continue with email',
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  method = 'phone';
                                  step = 1;
                                }),
                          child: const Text('Continue with phone'),
                        ),
                        OutlinedButton(
                          onPressed: busy ? null : google,
                          child: const Text('Continue with Google'),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => Navigator.pushReplacement(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const AuthScreen(register: false),
                                  ),
                                ),
                          child: const Text('Already have an account? Sign In'),
                        ),
                      ],
                      if (step == 1) ...[
                        field(
                          first,
                          'First name',
                          max: 30,
                          validate: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter your first name.'
                              : null,
                        ),
                        field(
                          last,
                          'Last name',
                          max: 30,
                          validate: (v) => (v ?? '').trim().isEmpty
                              ? 'Enter your last name.'
                              : null,
                        ),
                        field(name, 'Display name (optional)', max: 60),
                      ],
                      if (step == 2) ...[
                        field(
                          username,
                          'Username',
                          max: 24,
                          validate: ProfileValidation.username,
                        ),
                        Text(
                          checking
                              ? 'Checking availability…'
                              : available == true
                              ? '@${checkedUsername!} is available'
                              : available == false
                              ? 'That username is taken. Choose another.'
                              : '3–24 lowercase letters, numbers or underscores.',
                        ),
                      ],
                      if (step == 3)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Date of birth'),
                          subtitle: Text(
                            dob == null
                                ? 'Choose a date'
                                : '${dob!.day}/${dob!.month}/${dob!.year}',
                          ),
                          trailing: const Icon(Icons.calendar_month),
                          onTap: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate:
                                  dob ?? DateTime(DateTime.now().year - 18),
                              firstDate: DateTime(1900),
                              lastDate: DateTime.now(),
                            );
                            if (date != null && mounted)
                              setState(() => dob = date);
                          },
                        ),
                      if (step == 4) ...[
                        if (method == 'phone')
                          CountryPicker(
                            value: country,
                            onChanged: (v) => setState(() => country = v),
                          ),
                        TextFormField(
                          controller: contact,
                          keyboardType: method == 'phone'
                              ? TextInputType.phone
                              : TextInputType.emailAddress,
                          autofillHints: method == 'phone'
                              ? const [AutofillHints.telephoneNumber]
                              : const [AutofillHints.email],
                          decoration: InputDecoration(
                            labelText: method == 'phone'
                                ? 'Phone number'
                                : 'Email address',
                          ),
                          validator: (v) {
                            if (method == 'email')
                              return validEmail(v ?? '')
                                  ? null
                                  : 'Enter a valid email address.';
                            try {
                              normalizePhone(v ?? '', country: country.iso);
                              return null;
                            } catch (_) {
                              return 'Enter a valid phone number.';
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        if (method == 'email') ...[
                          field(
                            password,
                            'Password',
                            secret: true,
                            validate: (v) => (v ?? '').length < 8
                                ? 'Use at least 8 characters.'
                                : null,
                          ),
                          LinearProgressIndicator(
                            value: passwordScore(password.text) / 5,
                            color: passwordScore(password.text) < 3
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.primary,
                          ),
                          Text(
                            [
                              'Create a password',
                              'Weak',
                              'Fair',
                              'Good',
                              'Strong',
                              'Very strong',
                            ][passwordScore(password.text)],
                          ),
                          const SizedBox(height: 16),
                          field(
                            confirm,
                            'Confirm password',
                            secret: true,
                            validate: (v) => v != password.text
                                ? 'Passwords must match.'
                                : null,
                          ),
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: showPassword,
                            onChanged: (v) => setState(() => showPassword = v!),
                            title: const Text('Show passwords'),
                          ),
                        ] else
                          const Text(
                            'Phone registration uses SMS verification, not a password.',
                          ),
                        if (AppConfig.termsUrl.isNotEmpty ||
                            AppConfig.privacyUrl.isNotEmpty) ...[
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: consent,
                            onChanged: (v) => setState(() => consent = v!),
                            title: const Text(
                              'I accept the Terms and Privacy Policy.',
                            ),
                          ),
                          Wrap(
                            children: [
                              if (AppConfig.termsUrl.isNotEmpty)
                                TextButton(
                                  onPressed: () =>
                                      openLegal(context, AppConfig.termsUrl),
                                  child: const Text('Terms'),
                                ),
                              if (AppConfig.privacyUrl.isNotEmpty)
                                TextButton(
                                  onPressed: () =>
                                      openLegal(context, AppConfig.privacyUrl),
                                  child: const Text('Privacy'),
                                ),
                            ],
                          ),
                        ],
                      ],
                      if (step == 5) ...[
                        TextFormField(
                          controller: otp,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          decoration: const InputDecoration(
                            labelText: 'Six-digit SMS code',
                          ),
                          validator: (v) => validPhoneOtp(v ?? '')
                              ? null
                              : 'Enter the six-digit SMS code.',
                        ),
                        TextButton(
                          onPressed: busy || seconds > 0 ? null : resendPhone,
                          child: Text(
                            seconds > 0
                                ? 'Resend in ${seconds}s'
                                : 'Resend code',
                          ),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  step = 4;
                                  phone = null;
                                  otp.clear();
                                  error = null;
                                }),
                          child: const Text('Correct phone number'),
                        ),
                        const Text(
                          'Codes expire according to the authentication provider. An expired or used code cannot verify an account.',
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
                      if (step > 0) ...[
                        const SizedBox(height: 24),
                        GradientButton(
                          onPressed: busy || checking ? null : next,
                          label: step == 4
                              ? 'Send verification'
                              : step == 5
                              ? 'Verify code'
                              : 'Continue',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PendingEmailScreen extends StatefulWidget {
  final String email;
  final bool accepted;
  const PendingEmailScreen({
    super.key,
    required this.email,
    required this.accepted,
  });
  @override
  State<PendingEmailScreen> createState() => _PendingEmailScreenState();
}

class _PendingEmailScreenState extends State<PendingEmailScreen>
    with WidgetsBindingObserver {
  Timer? timer;
  StreamSubscription<AuthState>? subscription;
  int seconds = 0;
  bool busy = false;
  String? message, error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.accepted) {
      message =
          'Signup request accepted. If this address is eligible, check your inbox and spam folder for the verification link.';
      cooldown();
    }
    subscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (state.session?.user.emailConfirmedAt != null && mounted)
          Navigator.popUntil(context, (r) => r.isFirst);
      },
      onError: (Object e) {
        if (mounted) setState(() => error = friendlyError(e));
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    subscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  void cooldown() {
    timer?.cancel();
    seconds = 60;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        seconds--;
        if (seconds <= 0) t.cancel();
      });
    });
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession != null) {
        await auth.refreshSession();
      }
      if (auth.currentUser?.emailConfirmedAt != null) {
        if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
      } else if (mounted) {
        setState(
          () => message =
              'No verified session yet. Open the link on this device, or sign in after verifying in another browser.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resend() async {
    if (busy || seconds > 0 || !validEmail(widget.email)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await RegistrationService(
        Supabase.instance.client,
      ).resendEmail(widget.email);
      if (mounted)
        setState(() {
          message =
              'Resend request accepted by the authentication service. Inbox delivery is not yet confirmed.';
          cooldown();
        });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verify your email')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: Brand(size: 60)),
                const SizedBox(height: 28),
                Text(
                  'One more step.',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  'Verify ${widget.email} using the secure link from VYBELLA. Verification links expire and can only be used according to the authentication service’s rules.',
                ),
                const SizedBox(height: 16),
                if (message != null) Text(message!),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 24),
                GradientButton(
                  onPressed: busy ? null : refresh,
                  label: 'I have verified my email',
                ),
                TextButton(
                  onPressed: busy || seconds > 0 ? null : resend,
                  child: Text(
                    seconds > 0
                        ? 'Resend in ${seconds}s'
                        : 'Resend verification email',
                  ),
                ),
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AuthScreen(register: false),
                          ),
                        ),
                  child: const Text('Sign in after verification'),
                ),
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          await Supabase.instance.client.auth.signOut();
                          if (context.mounted) Navigator.pop(context);
                        },
                  child: const Text('Correct email / go back'),
                ),
                const Text(
                  'No message? Check spam and the address above. A provider delivery failure cannot be fixed by repeatedly requesting links.',
                ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
