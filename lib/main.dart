import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/config.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'core/media.dart';
import 'services/repository.dart';
import 'services/app_state.dart';
import 'services/authentication.dart';
import 'features/auth.dart';
import 'features/onboarding.dart';
import 'features/profile_setup.dart';
import 'features/shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BootstrapApp());
}

/// Paint a first frame before plugins/storage/network initialization.
class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key});
  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  Widget? application;
  bool failed = false;
  AppState? preferences;
  @override
  void initState() {
    super.initState();
    initialize();
  }

  Future<void> initialize() async {
    if (mounted)
      setState(() {
        failed = false;
        application = null;
      });
    try {
      final state = AppState();
      try {
        await state.load().timeout(const Duration(seconds: 8));
      } catch (_) {
        /* Default light if local preferences are unavailable. */
      }
      if (mounted) setState(() => preferences = state);
      if (!AppConfig.configured) {
        if (mounted) setState(() => application = const SetupScreen());
        return;
      }
      await Supabase.initialize(
        url: AppConfig.url,
        publishableKey: AppConfig.publishableKey,
        authOptions: FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
          localStorage: SecureSessionStorage(AppConfig.url),
        ),
      );
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS) &&
          AppConfig.oneSignalAppId.isNotEmpty) {
        try {
          OneSignal.initialize(AppConfig.oneSignalAppId);
        } catch (_) {
          /* Push is optional and cannot block sign-in. */
        }
      }
      final repo = SupabaseSocialRepository(Supabase.instance.client);
      if (mounted)
        setState(() => application = VybellaApp(state: state, repo: repo));
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (application is VybellaApp) return application!;
    if (preferences == null && !failed)
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Color(0xFF21142E),
          body: Center(child: Brand(size: 64, wordmark: false)),
        ),
      );
    return MaterialApp(
      title: 'VYBELLA',
      debugShowCheckedModeBanner: false,
      themeMode: preferences?.themeMode ?? ThemeMode.light,
      theme: vybellaTheme(Brightness.light),
      darkTheme: vybellaTheme(Brightness.dark),
      home:
          application ??
          (failed
              ? Scaffold(
                  body: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Brand(size: 56),
                          const SizedBox(height: 24),
                          const Text(
                            'Let’s try that again.',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'VYBELLA could not start. Check your connection and try again.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: initialize,
                            child: const Text('Try again'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SplashScreen()),
    );
  }
}

class SetupScreen extends StatelessWidget {
  final String? error;
  const SetupScreen({super.key, this.error});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Brand(size: 64),
              const SizedBox(height: 24),
              const Text(
                'Your world. Your people.',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Text(
                'VYBELLA could not connect. Please update the app or contact support.',
                textAlign: TextAlign.center,
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                SelectableText(error!, style: const TextStyle(fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class VybellaApp extends StatelessWidget {
  final AppState state;
  final SocialRepository repo;
  const VybellaApp({super.key, required this.state, required this.repo});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (_, __) => MaterialApp(
      title: 'VYBELLA',
      debugShowCheckedModeBanner: false,
      theme: vybellaTheme(Brightness.light),
      darkTheme: vybellaTheme(Brightness.dark),
      builder: (context, child) =>
          MediaSession(repository: repo, child: child!),
      themeMode: state.themeMode,
      home: SessionGate(repo: repo, state: state),
    ),
  );
}

class SessionGate extends StatefulWidget {
  final SocialRepository repo;
  final AppState state;
  const SessionGate({super.key, required this.repo, required this.state});
  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  bool ready = false;
  Timer? timer;
  Timer? heartbeat;
  StreamSubscription<AuthState>? authSubscription;
  @override
  void initState() {
    super.initState();
    heartbeat = Timer.periodic(const Duration(minutes: 2), (_) {
      if (Supabase.instance.client.auth.currentUser != null)
        widget.repo.command('heartbeat').catchError((_) => null);
    });
    authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((
      state,
    ) {
      if (state.event == AuthChangeEvent.signedIn && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        });
      }
      if (state.session != null)
        widget.repo.command('heartbeat').catchError((_) => null);
      if (state.event == AuthChangeEvent.signedOut) {
        Supabase.instance.client.removeAllChannels();
        if (!kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.android ||
                defaultTargetPlatform == TargetPlatform.iOS) &&
            AppConfig.oneSignalAppId.isNotEmpty)
          OneSignal.logout();
      }
    });
    timer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => ready = true);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    heartbeat?.cancel();
    authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SplashScreen();
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, s) {
        if (s.hasError)
          return Scaffold(
            body: EmptyState(
              'Sign-in could not finish',
              friendlyError(s.error!),
            ),
          );
        if (s.connectionState == ConnectionState.waiting)
          return const SplashScreen();
        if (s.data?.event == AuthChangeEvent.passwordRecovery)
          return const NewPasswordScreen();
        final user = Supabase.instance.client.auth.currentUser;
        if (user == null) return const WelcomeScreen();
        if (!verifiedIdentity(user)) return const VerificationScreen();
        return StreamBuilder<Json?>(
          stream: widget.repo.user(user.id),
          builder: (context, p) {
            if (p.hasError)
              return Scaffold(
                body: EmptyState(
                  'Connection unavailable',
                  friendlyError(p.error!),
                ),
              );
            if (p.connectionState == ConnectionState.waiting)
              return const SplashScreen();
            if (p.data == null || p.data!['profileComplete'] != true)
              return ProfileSetupJourney(repo: widget.repo);
            if (p.data!['onboardingComplete'] == false)
              return FollowOnboardingScreen(repo: widget.repo, me: p.data!);
            return SocialShell(
              repo: widget.repo,
              state: widget.state,
              me: p.data!,
            );
          },
        );
      },
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 260),
        builder: (_, v, child) => Opacity(
          opacity: v,
          child: Transform.scale(scale: .9 + .1 * v, child: child),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Brand(size: 80, wordmark: false),
            const SizedBox(height: 22),
            const Text(
              'VYBELLA',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Your world. Your people.'),
            const SizedBox(height: 32),
            SizedBox(
              width: 32,
              height: 3,
              child: LinearProgressIndicator(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<String> registerPush(SocialRepository repo) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS))
    return 'This platform uses live in-app notifications. Native push is available on configured Android/iOS builds.';
  if (AppConfig.oneSignalAppId.isEmpty)
    return 'OneSignal provider configuration is not installed.';
  final allowed = await OneSignal.Notifications.requestPermission(true);
  if (!allowed) return 'Device notifications are not permitted.';
  if (defaultTargetPlatform == TargetPlatform.iOS)
    return 'Verified OneSignal identity login requires the iOS native bridge before push can be enabled.';
  final identity = await Supabase.instance.client.functions.invoke(
    'push-identity',
  );
  if (identity.status != 200)
    throw StateError(
      'Push identity verification is unavailable',
    ); // Android plugin provides the verified native login method; do not fall back to unsigned identity login.
  // ignore: deprecated_member_use
  await OneSignal.loginWithJWT(repo.uid, identity.data['token'] as String);
  final token = OneSignal.User.pushSubscription.id;
  if (token == null)
    return 'Device registration is pending. Try again shortly.';
  await repo.saveToken(token);
  return 'Device notifications enabled.';
}
