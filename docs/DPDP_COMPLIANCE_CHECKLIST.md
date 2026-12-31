# NutriTrack — DPDP Act 2023 & Child-Data Compliance Checklist

**Status:** Pre-pilot engineering baseline (formal legal/health-department sign-off REQUIRED before real-world child data collection).

## 1. Lawful Basis & Verifiable Consent
- [ ] Written legal review completed under India's **Digital Personal Data Protection Act, 2023** (DPDP Act) and state health/ICDS directives.
- [ ] Notice and verifiable parental/guardian consent workflow approved (covering screening, longitudinal follow-up, and anonymised aggregate reporting).
- [ ] Purpose limitation documented: data strictly used for child nutrition screening, referral tracking, and public-health follow-up.

## 2. Technical Security Controls (Verified in Code)
- [x] **Least-privilege RBAC + location scoping:** All backend APIs enforce role (`ADMINISTRATOR`, `SUPERVISOR`, `FIELD_WORKER`, `READ_ONLY_VIEWER`) and assigned Block/PHC/AWC hierarchy server-side.
- [x] **Credential & token safety:** `BCrypt` (cost 12) password hashing, short-lived JWT access tokens (15 min), SHA-256-hashed rotating refresh tokens, Android Keystore (`flutter_secure_storage` v11).
- [x] **Transport security:** Release `network_security_config.xml` blocks cleartext HTTP globally; `HttpSyncRemoteClient` rejects non-HTTPS remote URLs.
- [x] **Backup leakage blocked:** `android:allowBackup="false"` configured in `AndroidManifest.xml`.
- [x] **Zero child PII in logs/errors/exports:** `GlobalExceptionHandler` logs only `correlationId` & exception class; `sync_queue.last_error_summary` sanitised; mobile CSV & backend `.xlsx` exports are strictly aggregate with zero child identifiers.
- [x] **Immutable audit trail:** `audit_records` records logins, failures, child edits, transfers, archives, merges, corrections, imports, exports, and `403` access denials.
- [x] **Sign-out safety:** App warns field workers before clearing session tokens when unsynced records remain queued.
- [ ] **Optional SQLCipher DB encryption (ADR-013):** Confirm whether pilot devices are dedicated or shared; enable `sqlcipher_flutter_libs` before shared-device rollout.

## 3. Data Lifecycle, Rights & Incident Response
- [ ] Retention schedule approved (screening history retention period vs archival/anonymisation policy).
- [ ] Grievance officer / data-protection contact designated for guardian correction or erasure requests.
- [ ] Breach notification runbook documented (containment, token revocation, authority & principal notice).

## 4. Backup & Restore Drill (Target RPO / RTO)
- **Target RPO:** ≤ 24 hours (daily automated encrypted `pg_dump` or managed PostgreSQL PITR).
- **Target RTO:** ≤ 4 hours to restore backend + PostgreSQL on clean host.
- [ ] Pre-pilot restore drill completed: restore backup into isolated DB, verify Flyway version, row counts, and `audit_records` integrity.
