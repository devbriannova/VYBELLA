# Security model and boundaries

- Public client configuration is not a privileged credential. RLS and server validation enforce access independently of the UI.
- Founder provisioning is database-owner-only, requires confirmed allowlisted email accounts and binds Auth UUIDs. Clients cannot choose roles or promote themselves. Both founders receive equal administrator access.
- Administrator RPCs check authorization; dashboard visibility alone is not the permission boundary. Moderation/audit functions do not grant universal private chat access. Audit deletion by administrator clients is denied.
- Social mutations require an eligible confirmed active account. Private posts/follows, blocks, conversations and media apply ownership/membership controls.
- Media remains in private buckets. Owned pending uploads are registered and verified before attachment; authorized reads use short-lived signed access, not permanently public media URLs. Validate actual cloud MIME/size and access behavior before launch.
- User Edge functions authenticate bearer tokens rather than trusting request user IDs. platform-worker accepts only secret-authenticated POST requests. Service credentials and signing secrets stay server-side.
- Push payloads avoid including private message bodies. Push identity JWTs are signed server-side and expire. iOS push is blocked instead of falling back to unverified identity.
- Local PostgreSQL security tests use minimal Supabase service-schema stubs: they are useful regression checks, not cloud penetration testing or certification.

Required operational work: rotate secrets, configure email/provider identity, enforce abuse controls, test account lifecycle and JWT revocation implications, monitor worker failures, validate concurrent jobs and establish backups. Do not ship a populated server secrets file, native signing material, SDK caches or local tool paths.
