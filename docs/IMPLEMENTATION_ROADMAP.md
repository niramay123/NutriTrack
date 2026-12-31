# NutriTrack — Implementation Roadmap

Phases execute **strictly sequentially**. No phase begins until the previous phase passes its tests, updates documentation, and receives approval.

| Phase | Title | Key Scope & Acceptance Gate | Status |
|---|---|---|---|
| **Phase 0** | Workspace Inspection, Architecture & Foundation | Toolchain & full workbook profiling, Figma design-system capture, 12 specification docs, repo folder baseline | **Complete** |
| **Phase 1** | Flutter UI Foundation (Figma-Exact) | Init `mobile/`, Riverpod 3, GoRouter, bundled `Inter` font & 24 Figma SVGs, exact Figma tokens, all 22 screens + 4-tab shell + loading/empty/error/offline states, preview-only mock data | **Complete** |
| **Phase 2** | Local Database & Models | Drift + SQLite schema (`v2`), 4 DAOs, `v1→v2` migration, atomic repositories, search indexes, permanent Child ID generator (`NT-<DEV4>-<SEQ4>`), append-only screening records, aliases, `location_aliases`, provenance, audit, sync queue | **Complete** |
| **Phase 3** | Child Registry & Profile | Real SQLite child registration, permanent ID, fast offline/partial/alias search, combinable filters, profile + screening timeline + `fl_chart` trends, audited edits, soft archive/restore, live duplicate-candidate check | **Complete** |
| **Phase 4** | Excel Import & Duplicate Review | Independent per-sheet import of `docs/source-data/SAM_MAM 26-27.xlsx` (`SAM` + `MAM`), **ADR-012 Visit 1/2 repeat-followup & month-only date precision (`v2→v3`)**, validation, date/unit/outlier warnings, provenance, Duplicate Review UI, merge service, idempotent re-import, automated tests | **Complete** |
| **Phase 5** | Screening Module | Real SQLite screening entry (`08`/`16`/`09`/`10`), auto-loaded prior data, cycle/month-only toggle, treatment/referral, persistent drafts, duplicate-submit guard, atomic `status_transitions` & append-only save | **Complete** |
| **Phase 6** | Follow-up Workflow | Live SQLite `04`/`11`/`17`, prior SAM/MAM prioritisation, all children accessible, all 6 attendance outcomes, cycle switcher (`Visit 1`/`Visit 2`/`Additional`), `transferChildAwc` preserving `awc_id` snapshots | **Complete** |
| **Phase 7** | Status Transition Engine | Full 3×3 matrix + `NON_COMPARABLE` handling, correction recomputation, `queryTransitionMatrix`, transition pills on Profile, transition filter in Registry | **Complete** |
| **Phase 8** | Offline-First & Synchronisation | Local-first repositories, persistent sync queue, connectivity monitor, idempotent push/pull, conflict resolution, retries/recovery, local DB protection (SQLCipher evaluated) | **Complete** |
| **Phase 9** | Spring Boot Backend | Init `backend/` (Java 21, Spring Boot, Maven, PostgreSQL Compose, Flyway), JWT auth, RBAC, core REST APIs (`/api/v1`), OpenAPI, Apache POI, integration tests | **Complete** |
| **Phase 10** | Reports & Analytics | Reconciled KPIs, status distribution, 3×3 transition matrix, AWC/PHC/Block/Year/Visit/Pending reports, monthly trends, CSV & Apache POI `.xlsx` export, explicit metric units | **Complete** |
| **Phase 11** | Security, Permissions & Audit | Full RBAC + location scoping, token & TLS hardening, `403` audit logging, Audit Trail UI, sign-out safety, SQLCipher decision (`ADR-013`), DPDP checklist, unauthorised-access tests | **Complete** |
| **Phase 12** | QA & Optimisation | `v2→v3` migration regression test, 1,500-child scale benchmark, E2E rural transfer workflow, source workbook SHA-256 verification, QA checklist | **Complete** |
| **Phase 13** | Deployment & Android Build | Release `key.properties` signing template, `minSdk >= 23`, backend multi-stage `Dockerfile`, deployment/backup runbook, executable JAR & release APK builds | **Complete** |
| **Phase 14** | Pilot & Field Improvements | Controlled 3–5 AWC pilot plan, go/no-go gates, workbook onboarding runbook, KPI framework, rollback procedure & final handoff docs | **Complete** |

## Phase 1 Coding Standards (Adopted Early)
- **Visual fidelity:** Every screen uses `AppColors`, `AppTextStyles`, `AppRadii`, and shared Figma-derived widgets (`NtCard`, `NtStatusBadge`, `NtPrimaryButton`, `NtBottomNav`, etc.). No hardcoded ad-hoc colors or fonts.
- **No fake system chrome:** Use Flutter `SafeArea` and `SystemUiOverlayStyle`, never Figma's mockup `9:41` / `5G` / gesture bar.
- **Offline assets:** Bundle `Inter` font and exported SVGs locally — zero runtime CDN or temporary Figma asset URLs.
- **Honest states:** In Phase 1, mock data is strictly labelled as preview data in code and never disguised as persisted storage.
- **Static analysis:** Zero `flutter analyze` errors/warnings; widget and unit tests required at every phase gate.
- **Version control:** No git repository per user instruction (manual backups recommended before major migrations).
