import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/config.dart';

bool validEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
int passwordScore(String value) => [
  value.length >= 8,
  value.length >= 12,
  RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[a-z]').hasMatch(value),
  RegExp(r'[0-9]').hasMatch(value),
  RegExp(r'[^A-Za-z0-9]').hasMatch(value),
].where((v) => v).length;

class RegistrationDraft {
  static const _storage = FlutterSecureStorage();
  static String get _key =>
      'vybella:${Uri.tryParse(AppConfig.url)?.host ?? 'local'}:registration';
  static Map<String, dynamic>? memory;
  static Future<void> save(Map<String, dynamic> values) async {
    final allowed = <String, dynamic>{
      for (final key in [
        'firstName',
        'lastName',
        'name',
        'username',
        'dob',
        'method',
        'contact',
      ])
        if (values.containsKey(key)) key: values[key],
      'savedAt': DateTime.now().toUtc().toIso8601String(),
    };
    memory = allowed;
    await _storage.write(key: _key, value: jsonEncode(allowed));
  }

  static Future<Map<String, dynamic>?> load() async {
    if (memory != null) return memory;
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final draft = Map<String, dynamic>.from(jsonDecode(raw));
      final saved = DateTime.tryParse(draft['savedAt'] ?? '');
      if (saved == null ||
          DateTime.now().difference(saved) > const Duration(days: 7)) {
        await clear();
        return null;
      }
      return memory = draft;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    memory = null;
    await _storage.delete(key: _key);
  }

  static bool matches(Map<String, dynamic> draft, User user) {
    final contact = (draft['contact'] ?? '').toString().toLowerCase();
    return contact.isNotEmpty &&
        (contact == user.email?.toLowerCase() || contact == user.phone);
  }
}

class RegistrationService {
  final SupabaseClient client;
  RegistrationService(this.client);
  Future<bool> available(String username) async =>
      await client.rpc(
        'username_available',
        params: {'candidate': username.trim().toLowerCase()},
      ) ==
      true;
  Future<AuthResponse> createEmail(String email, String password) =>
      client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: AppConfig.authRedirect.isEmpty
            ? null
            : AppConfig.authRedirect,
      );
  Future<void> resendEmail(String email) => client.auth.resend(
    type: OtpType.signup,
    email: email.trim(),
    emailRedirectTo: AppConfig.authRedirect.isEmpty
        ? null
        : AppConfig.authRedirect,
  );
}
