# NutriTrack — QA & Rural Field-Condition Checklist

**Last Verified:** 2026-12-31 (Phase 12)

## 1. Automated Verification Matrix
- **Mobile Static Analysis:** `flutter analyze` → **`0` issues** (`7.8s`)
- **Mobile Automated Tests:** **`50/50` passing** across:
  - `normaliser_test.dart`, `duplicate_matcher_test.dart` (name/AWC/twin safety)
  - `database_test.dart` (`v1 → v2` migration, atomic registration, append-only screenings, search, archive/restore)
  - `phase4_import_duplicate_test.dart` (real `SAM_MAM 26-27.xlsx` independent per-sheet parse, ADR-012 Visit 1/2 month-only, SHA-256 idempotency, merge)
  - `phase5_screening_test.dart` (draft restore, duplicate-submit guard, atomic transition/treatment/referral)
  - `phase6_followup_test.dart` (prioritisation queue, 6 attendance outcomes, AWC transfer)
  - `phase7_transition_test.dart` (3×3 matrix, non-comparable isolation, audited correction recomputation)
  - `phase8_sync_test.dart` (temp-file reopen persistence, `SYNCING` recovery, idempotent push, exponential backoff, `409` conflict, `401` preservation, live KPIs)
  - `phase10_reports_test.dart` (reconciled `UNIQUE_CHILDREN` / `SCREENING_RECORDS` / `FOLLOW_UP_OUTCOMES`, non-PII CSV, Reports → Filters → Centre UI)
  - `phase11_security_test.dart` (HTTPS enforcement, Audit trail screen zero-PII check, unsynced sign-out warning)
  - `phase12_qa_test.dart` (`v2 → v3` migration on real SQLite file, 1,500-child scale benchmark, full rural migration E2E)
  - `widget_test.dart` (Splash → Login → Home → 4-tab shell, Search → Profile → Screening, Registration duplicate gate, Sync states)
- **Backend Automated Tests:** `mvn -B test` → **`6/6` passing** (Flyway `V1`+`V2`, Hibernate validate, JWT refresh rotation, RBAC + location scope, `403` audit logging, optimistic lock, correction chain, idempotent sync, real `.xlsx` sheet-shift upload, Apache POI `.xlsx` export).
- **Source Workbook Integrity:** `docs/source-data/SAM_MAM 26-27.xlsx` SHA-256 verified unchanged: `67c126115adea200ff92e49029f0f60ca85a055a07f3fa90e900edf0ebe51493`.

## 2. Measured Local Benchmarks (Phase 12)
Host Dart VM, Drift SQLite, **1,500 children + 1,500 screenings across 50 AWCs**:
| Operation | Measured Time | Target | Result |
|---|---:|---:|---|
| Offline partial-name search (`querySummaries`) | **98 ms** | < 500 ms | PASS |
| Full reconciled report snapshot (`ReportsQueryService.buildSnapshot`) | **451 ms** | < 2,000 ms | PASS |

## 3. Manual Physical-Device QA Before Pilot (Phase 13–14)
- [ ] Cold start & offline visit completion in **Airplane Mode** on target low-RAM Android device (3–4 GB RAM).
- [ ] Force-kill app mid-sync and confirm stranded `SYNCING` items recover cleanly to `PENDING` on relaunch.
- [ ] Flaky 2G/3G throttle check (`Retry sync` backoff and no duplicate server writes).
- [ ] Visual review of all 22 screens (especially `15, 16, 17, 19, 20, 21, 22` from `KI-013`) under large Android font scaling (`1.3×`) and dark/sunlight glare contrast.
- [ ] Start Docker Desktop and run live PostgreSQL 16 Flyway + API smoke test (`KI-021`).
- [ ] Confirm backup/restore drill against PostgreSQL (`RPO ≤ 24h`, `RTO ≤ 4h`).
