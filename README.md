# VYBELLA 3.0.0

Real Flutter/Supabase application source corresponding to the delivered universal Android APK (version code 4).

Read **docs/MAJOR_UPGRADE.md first** for upgrade order, exact email/SMS/Google setup, test results and unverified external work. This guide supersedes older delivery notes.

Implemented: progressive verified registration, real provider request paths, persistent Light/Dark/System themes, grouped per-story polygon indicators and story viewer improvements. Existing social functions and UUID-bound founder administration are retained.

Migration 008 is additive and **not yet deployed live**. Provider inbox/handset delivery, completed Google device login and native installation/startup of this new APK remain unverified. No mock production backend is included.

The source contains application/platform code, locked dependencies, branding assets, eight ordered SQL migrations, Edge functions and tests. Public client configuration is included; no privileged secrets, SDKs or private signing keys are included.

The APK uses development signing. The source archive does not include that private key; reproducing the same upgrade signature requires the original controlled signing material. Configure your own release keystore for production.
