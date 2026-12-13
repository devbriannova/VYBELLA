import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vybella/services/authentication.dart';

User identity({String? emailVerified, String? phoneVerified}) => User.fromJson({
  'id': 'test-user-id',
  'app_metadata': <String, dynamic>{},
  'user_metadata': <String, dynamic>{},
  'aud': 'authenticated',
  'created_at': '2026-12-11T00:00:00Z',
  'email_confirmed_at': emailVerified,
  'phone_confirmed_at': phoneVerified,
})!;
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'session adapter persists and removes only its project session',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = SecureSessionStorage('https://project.supabase.co');
      await storage.initialize();
      expect(await storage.hasAccessToken(), isFalse);
      await storage.persistSession('unit-test-session-not-a-real-token');
      expect(await storage.accessToken(), 'unit-test-session-not-a-real-token');
      await storage.removePersistedSession();
      expect(await storage.hasAccessToken(), isFalse);
    },
  );
  test('different projects use isolated session keys', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final first = SecureSessionStorage('https://first.supabase.co');
    final second = SecureSessionStorage('https://second.supabase.co');
    await first.persistSession('unit-test-session');
    expect(await second.accessToken(), isNull);
  });
  test('Kenyan local number is normalized to E.164', () {
    expect(normalizePhone('0712345678'), '+254712345678');
  });
  test('Kenyan international number remains E.164', () {
    expect(normalizePhone('+254 712 345 678'), '+254712345678');
  });
  test('international country code is preserved', () {
    expect(normalizePhone('+1 202 555 0123'), '+12025550123');
  });
  test('invalid numbers are rejected, not guessed', () {
    expect(() => normalizePhone('123'), throwsA(isA<FormatException>()));
  });
  test('OTP must contain exactly six ASCII digits', () {
    expect(validPhoneOtp('123456'), isTrue);
    for (final input in ['12345', '1234567', '123a56', '１２３４５６', ' 123456']) {
      expect(validPhoneOtp(input), isFalse);
    }
  });
  test('phone-only verified users pass the shared identity gate', () {
    expect(
      verifiedIdentity(identity(phoneVerified: '2026-12-11T00:00:00Z')),
      isTrue,
    );
  });
  test('email-verified users pass the shared identity gate', () {
    expect(
      verifiedIdentity(identity(emailVerified: '2026-12-11T00:00:00Z')),
      isTrue,
    );
  });
  test('unverified identities never pass the identity gate', () {
    expect(verifiedIdentity(identity()), isFalse);
  });
  test('provider flows are disabled without acceptance flags', () {
    final client = SupabaseClient(
      'https://example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final service = AuthenticationService(client);
    expect(service.googleReady, isFalse);
    expect(service.phoneReady, isFalse);
  });
}
