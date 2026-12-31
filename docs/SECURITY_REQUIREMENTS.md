# NutriTrack — Security, Privacy & Audit Requirements

## 1. Sensitivity Classification

NutriTrack processes **children's personal and health-related data** (names, dates of birth, anthropometric measurements, nutritional status, clinical codes, referrals, guardian contact details). Privacy-by-design and least-privilege access are mandatory before any real-world deployment.

Before pilot/production rollout, perform a formal legal review against applicable **Indian data-protection and child-data requirements** (including the Digital Personal Data Protection Act, 2023 and any applicable state/central health-department governance, consent, and retention directives).

## 2. Roles & Permissions (RBAC + Location Scoping)

| Capability | `ADMINISTRATOR` | `SUPERVISOR` | `FIELD_WORKER` | `READ_ONLY_VIEWER` |
|---|---|---|---|---|
| View dashboard, children, profiles, reports | All / assigned | Assigned scope | Assigned scope | Assigned scope |
| Register child & add screening | Yes | Yes | Yes | No |
| Record follow-up outcome | Yes | Yes | Yes | No |
| Edit basic child info (audited) | Yes | Yes | Yes (scoped) | No |
| Correct saved screening (supersede + reason) | Yes | Yes | No (request review) | No |
| Archive / restore child | Yes | Yes | No | No |
| Review duplicate candidates (`Same`/`Different`/`Later`) | Yes | Yes | Yes (scoped) | No |
| Execute duplicate profile merge | Yes | Yes | No | No |
| Run Excel import | Yes | Yes | No | No |
| Export Excel / PDF reports | Yes | Yes (if permitted) | Configurable (default No) | Configurable (default No) |
| Manage users, roles, location scopes | Yes | No | No | No |
| View full audit trail | Yes | Optional scoped read | No | No |

All API endpoints enforce both **role permission** and **location-scope ownership** server-side. Never trust client-supplied `awcId` or `role`.

## 3. Authentication & Session Security

- **Password hashing:** `Argon2id` or `BCrypt` (cost ≥ 12) on backend; never store plaintext passwords on client or server.
- **Tokens:** Short-lived JWT access token (e.g. 15 min) + opaque rotating refresh token (hashed in DB, revocable on logout/admin disable).
- **Transport:** HTTPS (TLS 1.2+) only; reject cleartext HTTP in Android release builds (`network_security_config.xml`).
- **Mobile secret storage:** Store JWT tokens, refresh token, and device ID in `flutter_secure_storage` (Android Keystore-backed EncryptedSharedPreferences / Keystore).
- **Offline session behaviour:** Allow offline workspace access after successful online sign-in using cached verified session envelope + optional device lock / app PIN timeout; disable offline access immediately if user explicitly logs out or admin disables account upon next sync.
- **Session expiry & logout:** Clear tokens on logout; warn if unsynced queue items exist before wiping local database on user switch (never silently discard pending screenings!).

## 4. Local Data Protection

- Consider **SQLCipher** encryption for Drift SQLite database in Phase 8/11 with encryption key stored in Android Keystore via `flutter_secure_storage`.
- Prevent accidental cloud backup leakage of unencrypted health DB (`android:allowBackup="false"` unless encrypted/controlled).
- Avoid caching exported PDF/Excel files in world-readable storage; clear temporary share files after export.
- Restrict `FLAG_SECURE` consideration if field devices are shared (document decision in `DECISIONS.md`).

## 5. Logging & Error Hygiene

- **Zero child PII in logs** (never log child names, DOBs, guardian names, phone numbers, MUAC/weight/SD scores, JWTs, or raw request/response bodies containing PII).
- Log only internal UUIDs, correlation IDs, HTTP status, durations, and safe error codes.
- Same rule applies to crash reporting and `sync_queue.last_error_summary`.

## 6. Immutable Audit Trail (`audit_records`)

Log every security-relevant or data-integrity event:
- Login success/failure (no password logged), logout, token refresh failures
- User/role/scope changes
- Child registration, basic-info correction (before/after), AWC transfer, archive/restore
- Screening creation & audited correction (with `supersedes_record_id` & reason)
- Duplicate review decisions (`SAME_CHILD`, `DIFFERENT_CHILDREN`, `REVIEW_LATER`)
- Child profile merges (moved record IDs, reason, actor)
- Excel import batch start/commit/error summary
- Report exports (filter scope, format, actor, timestamp)
- Unauthorised access attempts (`403`)

## 7. Backup & Recovery

- Automated daily encrypted PostgreSQL backups (`pg_dump` / managed PITR) with documented retention and periodic **restore drills**.
- Keep immutable `import_batches` / original workbook archive encrypted and access-restricted.
- Document recovery point objective (RPO) and recovery time objective (RTO) prior to Phase 14 pilot.

## 8. Security Test Checklist (Phase 11–12)
- Field worker cannot access AWCs outside assigned scope (`403`).
- Read-only viewer cannot mutate children, screenings, or follow-ups (`403`).
- Expired/revoked JWT rejected (`401`).
- Screening records cannot be deleted or overwritten via normal endpoints.
- Exports blocked for unauthorised roles and logged for authorised roles.
- Log inspection confirms zero child PII leakage.
