# VYBELLA 3.0.0 — upgrade and verification guide

## What this delivery is
A real universal Android APK built from the included Flutter source, not a demo or mock backend. Package: `social.vybella.vybella`; version: `3.0.0`; Android version code: `4`. It includes arm32, arm64 and x86_64 engines. The APK signature was verified and matches the delivered 2.1.0 APK, permitting an in-place update without uninstalling that version. This is development/test signing, not Play Store release signing.

The app still uses the existing Supabase project, social repository, Auth identities, RLS and founder permissions. Migration 008 is additive. No user migration, role reassignment, account recreation or destructive reset is part of this upgrade.

## Implemented changes
- Real email/password requests, confirmation callbacks, reset-password handling, and truthful pending-email feedback. API acceptance is not described as confirmed inbox delivery.
- Real Google authentication: browser OAuth when native client IDs are absent; native token authentication when appropriately configured. Cancellation and configuration failures produce user-facing feedback.
- Real phone OTP requests and verification, country selection and E.164 normalization, six-digit validation and resend cooldown. No production fake OTPs.
- Progressive registration with name, username, date of birth, method-specific credentials and verification, followed by profile setup. Back navigation preserves entered values. A short-lived secure draft excludes passwords and OTPs. Profile completion is server-validated and keeps the existing Auth UUID.
- Light default; persistent Light, Dark and System choices. Purple/pink signature colors and dark surfaces retained.
- Grouped story tray with per-story indicators: circle for one, split circle for two, triangle for three, quadrilateral for four, then corresponding polygons. Higher counts retain individual segments. Viewed/unviewed segments differ visually.
- Story viewer navigation, per-story viewed state, text/image/video presentation, and server-side visibility and expiry. Existing story creation and media authorization remain in use.

## Required deployment order
1. Take a current Supabase database backup. Record counts of profiles, stories and founder role assignments for a post-upgrade comparison. Do not reset Auth or rerun founder provisioning to perform this upgrade.
2. In the existing project's SQL Editor, apply ONLY `202612130008_registration_and_stories.sql` if migrations 001–007 are already present. It defines `username_available`, `finish_registration`, and `story_tray`, and adds private first/last-name fields to `user_settings`. If 007 has not been applied, apply it before 008. The complete ordered migration history is included for a clean deployment, not for destructive replay.
3. Confirm existing server functions remain deployed: `social-command`, `media-verify`, `push-identity`, and `platform-worker`. This upgrade does not replace their permissions. User-facing functions validate bearer tokens internally; the worker requires its server secret. Never put service-role, SMTP, SMS or worker secrets in the app.
4. Complete the Auth provider settings below and perform controlled delivery tests.
5. Install the new APK OVER 2.1.0. Do not uninstall first. Verify sign-in/session recovery, profile/chat access and both founders' dashboard access. If Android reports a signature conflict with a separately built installed app, stop instead of deleting its data.

### Email — exact external setup
In Supabase Authentication, enable email sign-in and keep email confirmation required. Add `social.vybella.vybella://auth-callback` to allowed redirect URLs. Configure a real SMTP sender under Authentication email/SMTP settings: host, port, SMTP username/password, sender name and sender address. Verify the sender domain with the SMTP provider and publish its required SPF/DKIM records; check DMARC and suppression/bounce logs. Supabase's restricted/default sender must not be assumed to deliver to arbitrary recipients.

Keep valid confirmation and password-recovery templates. Use the Supabase-generated confirmation URL rather than removing its token/callback parameters. Set appropriate Auth email rate limits and CAPTCHA/abuse controls. Test a new, controlled inbox: signup API response, Auth log, SMTP accepted/delivered event, actual inbox arrival, confirmation callback back into the app, then password login. Separately test password reset and expired links. Duplicate-account responses can intentionally conceal account existence; they are not proof of another email being sent.

### SMS — exact external setup
The public live Auth settings report phone enabled, confirmation required and MessageBird selected. In Supabase Authentication phone/SMS settings, configure valid MessageBird credentials and an authorized sender/originator. Verify provider balance, destination-country permissions, sender registration, account restrictions and provider delivery logs. Use an OTP template that retains Supabase's code variable. Configure six-digit codes for this client's validation, plus appropriate OTP expiry, request limits and CAPTCHA/abuse controls.

Use a controlled real handset and E.164 number. Verify API acceptance, MessageBird delivery status, actual SMS receipt, successful OTP exchange and a phone-confirmed Supabase user/session. Also test wrong/expired OTPs, resend cooldown, an existing number and a disabled/failed provider. Do not use a production test OTP as proof of delivery.

### Google — exact external setup
Enable Google in Supabase Authentication providers. Configure the Google OAuth web client ID and secret there. In Google Cloud, configure the consent screen and add the Supabase callback URI `https://ypmgrpendelkgeadchwp.supabase.co/auth/v1/callback` as an authorized redirect URI. If the consent screen is in Testing, add the controlled Google account as a test user. Add the app's `social.vybella.vybella://auth-callback` redirect to Supabase's allowed redirect URLs.

The delivered APK intentionally uses browser OAuth because native Google client IDs were not supplied. Do not confuse a redirect to Google's account page with completed authentication. On a real device, verify account selection, consent, callback to the app, persisted Supabase session, profile completion and later sign-in.

For native Android account selection in a future rebuild, create a Google Android OAuth client for `social.vybella.vybella` with the actual signing certificate fingerprint, and supply the web/server client ID through `GOOGLE_WEB_CLIENT_ID`. Register the production signing certificate separately before a store release. iOS requires its own client ID and native callback configuration; no IPA is included.

## Verification actually completed
- Android release build succeeded.
- APK archive integrity and cryptographic signature passed; version/package checked; all three requested ABIs present; signer matches the delivered 2.1.0 APK.
- 52 automated Flutter tests passed after the final source changes. Coverage includes theme persistence, phone validation, registration back navigation, email-pending wording, polygon counts/viewed states, story navigation, domain and administrator widgets.
- Flutter analysis: zero errors and zero warnings; 161 informational lint/deprecation findings remain. This is not a zero-lint claim.
- 27 local PostgreSQL/security checks passed, including all eight migrations, UUID preservation, registration validation, founder restrictions, RLS, private media/chat access, story visibility and expiry. The local harness uses Supabase service-schema stubs. Its migration `applied` values mean local test application only, NOT live deployment.
- Polygon light/dark widget renders were inspected for missing content, overlap and clipping. These are widget-test renders, not native device screenshots.
- Live public Auth settings were inspected: email, Google and phone enabled; confirmations required; SMS provider MessageBird. Google authorization returned HTTP 302 to `accounts.google.com`.

## Still unverified or externally blocked
Migration 008 has NOT been deployed to the live project by this delivery. No management/database deployment credentials were available. No SMTP configuration access, SMS credentials, controlled inbox or controlled handset was supplied. Therefore real email receipt, SMS receipt and completed Google device authentication are NOT claimed. No native device/emulator installation/startup test was completed for this new APK. The user's report that 2.1.0 stopped crashing is not verification of 3.0.0.

## Required real-device test matrix
| Area | Required acceptance test | Current evidence |
|---|---|---|
| Upgrade/startup | Install over 2.1.0; cold start; background/resume; preserved data | Build/package/signature verified; device pending |
| Email | Actual inbox receipt, link callback, login, reset, expired/duplicate cases | Real client paths; receipt pending |
| SMS | Real handset receipt, valid/wrong/expired code, resend/provider failures | Real client paths; receipt pending |
| Google | Consent, app callback, persisted session, later login, cancellation | Live authorization redirect only |
| Registration | Username race, underage, back navigation, verified identity, same UUID | Automated/local SQL checks; live flow pending |
| Themes | Fresh light; Dark/System survive restart; system brightness change | Automated persistence/render checks; device pending |
| Stories | 0–8+ counts, grouping, views, navigation, image/video, privacy, expiry | Geometry/widget/local SQL checks; live media pending |
| Existing app | Feed, posting, chat, notifications and both founders' permissions | Existing architecture retained; live regression pending |

## Build and rollback
The source includes locked dependencies, platform runners, assets and public client configuration for this APK. Run `flutter pub get`, `flutter test`, `flutter analyze --no-fatal-infos`, then `flutter build apk --release --target-platform android-arm,android-arm64,android-x64 --dart-define-from-file=supabase-config.android-redo.json`. Use your own configured Flutter/Android toolchain. Public client keys are not server credentials. Replace development signing with your controlled release keystore before store publication.

Keep the delivered 2.1.0 APK and the pre-upgrade backup. Android normally rejects lower version-code installs as downgrades; a rollback APK is not guaranteed to reinstall over 3.0 without special deployment handling. Avoid uninstalling to force rollback, because it removes local app/session data. Migration 008 is additive, so a prior client can keep using the existing social operations. Test rollback on a separate device/backup before relying on it.
