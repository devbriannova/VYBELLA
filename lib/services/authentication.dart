import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config.dart';

/// OS-protected native storage; browser storage is origin-bound, not an OS vault.
class SecureSessionStorage extends LocalStorage {
  final FlutterSecureStorage storage;
  final String key;
  SecureSessionStorage(String projectUrl)
    : storage = const FlutterSecureStorage(),
      key = 'vybella:${Uri.parse(projectUrl).host}:auth';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;
  @override
  Future<String?> accessToken() async {
    try {
      return await storage.read(key: key);
    } on PlatformException {
      // An invalidated device keystore must never stop the welcome screen.
      // Discard unreadable credentials; do not use an insecure persistence fallback.
      try {
        await storage.delete(key: key);
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() => storage.delete(key: key);
  @override
  Future<void> persistSession(String persistSessionString) =>
      storage.write(key: key, value: persistSessionString);
}

String normalizePhone(String input, {IsoCode country = IsoCode.KE}) {
  final number = PhoneNumber.parse(input.trim(), callerCountry: country);
  if (!number.isValid() ||
      !RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(number.international)) {
    throw const FormatException(
      'Enter a valid phone number, including its country code.',
    );
  }
  return number.international;
}

bool validPhoneOtp(String code) => RegExp(r'^\d{6}$').hasMatch(code);
bool verifiedIdentity(User user) =>
    user.emailConfirmedAt != null || user.phoneConfirmedAt != null;

class AuthenticationService {
  final SupabaseClient client;
  AuthenticationService(this.client);
  static Future<void>? _googleInitialization;
  bool get nativeGoogle =>
      !kIsWeb &&
      AppConfig.googleWebClientId.isNotEmpty &&
      (defaultTargetPlatform == TargetPlatform.android ||
          (defaultTargetPlatform == TargetPlatform.iOS &&
              AppConfig.googleIosClientId.isNotEmpty));
  bool get googleReady =>
      AppConfig.googleEnabled &&
      (nativeGoogle || AppConfig.authRedirect.isNotEmpty);
  bool get phoneReady => AppConfig.phoneEnabled;
  void requireSession() {
    if (client.auth.currentUser == null)
      throw const AuthException('Sign in before linking an identity.');
  }

  Future<void> google({bool link = false}) async {
    if (!googleReady)
      throw const AuthException(
        'Google sign-in needs an authorized callback. Please contact support.',
      );
    final original = client.auth.currentUser?.id;
    if (link) requireSession();
    if (nativeGoogle) {
      _googleInitialization ??= GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? AppConfig.googleIosClientId
            : null,
        serverClientId: AppConfig.googleWebClientId,
      );
      try {
        await _googleInitialization;
      } catch (_) {
        _googleInitialization = null;
        rethrow;
      }
      final account = await GoogleSignIn.instance.authenticate();
      const scopes = ['email', 'profile'];
      final grant =
          await account.authorizationClient.authorizationForScopes(scopes) ??
          await account.authorizationClient.authorizeScopes(scopes);
      final token = account.authentication.idToken;
      if (token == null)
        throw const AuthException(
          'Google did not return an ID token. Check OAuth credentials.',
        );
      if (link) {
        await client.auth.linkIdentityWithIdToken(
          provider: OAuthProvider.google,
          idToken: token,
          accessToken: grant.accessToken,
        );
      } else {
        await client.auth.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: token,
          accessToken: grant.accessToken,
        );
      }
      if (link && client.auth.currentUser?.id != original) {
        await client.auth.signOut();
        throw const AuthException(
          'Account identity changed unexpectedly. Sign in to your original account.',
        );
      }
    } else {
      final launched = link
          ? await client.auth.linkIdentity(
              OAuthProvider.google,
              redirectTo: AppConfig.authRedirect,
              authScreenLaunchMode: LaunchMode.externalApplication,
            )
          : await client.auth.signInWithOAuth(
              OAuthProvider.google,
              redirectTo: AppConfig.authRedirect,
              authScreenLaunchMode: LaunchMode.externalApplication,
            );
      if (!launched)
        throw const AuthException(
          'Unable to open the secure Google sign-in page.',
        );
    }
  }

  Future<void> sendPhone(
    String phone, {
    required bool register,
    bool link = false,
  }) async {
    if (!phoneReady)
      throw const AuthException(
        'Phone sign-in is unavailable. Please use email instead.',
      );
    if (link) {
      requireSession();
      final current = client.auth.currentUser!;
      if (current.phoneConfirmedAt != null &&
          current.phone?.isNotEmpty == true &&
          current.phone != phone) {
        throw const AuthException(
          'A verified phone is already linked. Use an operator-reviewed phone change process.',
        );
      }
      await client.auth.updateUser(UserAttributes(phone: phone));
    } else {
      await client.auth.signInWithOtp(phone: phone, shouldCreateUser: register);
    }
  }

  Future<void> verifyPhone(
    String phone,
    String code, {
    bool link = false,
    String? expectedUser,
  }) async {
    if (!validPhoneOtp(code))
      throw const FormatException('Enter the six-digit code from your SMS.');
    if (link) requireSession();
    final response = await client.auth.verifyOTP(
      phone: phone,
      token: code,
      type: link ? OtpType.phoneChange : OtpType.sms,
    );
    if (response.user == null || response.user!.phoneConfirmedAt == null) {
      throw const AuthException('Phone verification did not complete.');
    }
    if (link && response.user!.id != expectedUser) {
      await client.auth.signOut();
      throw const AuthException(
        'Identity conflict. Your existing profile has not been merged.',
      );
    }
  }

  Future<void> linkEmail(String email, String password) async {
    requireSession();
    final current = client.auth.currentUser!;
    if (current.emailConfirmedAt != null &&
        current.email?.isNotEmpty == true &&
        current.email!.toLowerCase() != email.trim().toLowerCase()) {
      throw const AuthException(
        'A verified email is already linked. This screen does not replace existing identities.',
      );
    }
    // Auth's secure email-change confirmation owns the identity binding.
    await client.auth.updateUser(
      UserAttributes(email: email.trim(), password: password),
      emailRedirectTo: AppConfig.authRedirect.isEmpty
          ? null
          : AppConfig.authRedirect,
    );
  }
}
