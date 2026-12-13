class AppConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const publicUrl = String.fromEnvironment('PUBLIC_URL');
  static const termsUrl = String.fromEnvironment('TERMS_URL');
  static const privacyUrl = String.fromEnvironment('PRIVACY_URL');
  static const supportEmail = String.fromEnvironment('SUPPORT_EMAIL');
  static const authRedirect = String.fromEnvironment('AUTH_REDIRECT_URL');
  static const oneSignalAppId = String.fromEnvironment('ONESIGNAL_APP_ID');
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );
  static const googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
  );
  static const emailEnabled = bool.fromEnvironment(
    'EMAIL_AUTH_ENABLED',
    defaultValue: true,
  );
  static const googleEnabled = bool.fromEnvironment('GOOGLE_AUTH_ENABLED');
  static const phoneEnabled = bool.fromEnvironment('PHONE_AUTH_ENABLED');
  static const authQa = bool.fromEnvironment('AUTH_QA_MODE');
  static const emailVerified = bool.fromEnvironment('EMAIL_AUTH_VERIFIED');
  static const googleAndroidVerified = bool.fromEnvironment(
    'GOOGLE_ANDROID_VERIFIED',
  );
  static const googleIosVerified = bool.fromEnvironment('GOOGLE_IOS_VERIFIED');
  static const googleWebVerified = bool.fromEnvironment('GOOGLE_WEB_VERIFIED');
  static const googleDesktopVerified = bool.fromEnvironment(
    'GOOGLE_DESKTOP_VERIFIED',
  );
  static const phoneVerified = bool.fromEnvironment('PHONE_AUTH_VERIFIED');
  static bool get configured =>
      url.startsWith('https://') && publishableKey.isNotEmpty;
}
