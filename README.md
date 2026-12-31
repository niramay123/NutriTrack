# NutriTrack

Child Nutrition Screening & Follow-up Management Mobile Application for Anganwadi Centres (AWCs).

- **Project status:** **Phases 0–14 Complete** (ready for pre-pilot sign-off & controlled AWC pilot).
- **Visual design source:** Figma file `Nutritrack` (`ZJc3IGBo79I4TlMSBdTzor`, **22/22 screens live on Drift/SQLite**, 78 interactions).
- **Stack:** Flutter `3.50.4` (Android, offline-first with Riverpod 3, GoRouter, Drift/SQLite `v3`, `fl_chart`, `flutter_secure_storage` v11) + Java 21 / Spring Boot `3.4.5` / PostgreSQL 16 / Flyway / Apache POI.
- **Verified checks:** Mobile `flutter analyze` (`0` issues), `flutter test` (`50/50` passing), Backend `mvn -B test` (`6/6` passing), Android release APK (`66.1 MB`), Spring Boot JAR (`80.5 MB`), untouched source workbook SHA-256 verified.

## Directory Structure
- `docs/` — Full requirements, architecture, DB/API design, duplicate matching, offline sync, security, DPDP checklist, QA checklist, deployment runbook, pilot plan, progress, known issues, and decision log (`ADR-001`–`ADR-013`).
- `docs/source-data/` — Untouched source workbook `SAM_MAM 26-27.xlsx`.
- `mobile/` — Flutter Android app (release APK at `mobile/build/app/outputs/flutter-apk/app-release.apk`).
- `backend/` — Spring Boot modular monolith backend (executable JAR at `backend/target/nutritrack-backend-0.1.0-SNAPSHOT.jar`, `Dockerfile`, `docker-compose.yml`).

## Key Documents
- Progress & Roadmap: [docs/CURRENT_PROGRESS.md](docs/CURRENT_PROGRESS.md) · [docs/IMPLEMENTATION_ROADMAP.md](docs/IMPLEMENTATION_ROADMAP.md) · [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)
- Architecture & Decisions: [docs/SYSTEM_ARCHITECTURE.md](docs/SYSTEM_ARCHITECTURE.md) · [docs/DATABASE_DESIGN.md](docs/DATABASE_DESIGN.md) · [docs/API_DESIGN.md](docs/API_DESIGN.md) · [docs/DECISIONS.md](docs/DECISIONS.md)
- Security, QA, Deployment & Pilot: [docs/DPDP_COMPLIANCE_CHECKLIST.md](docs/DPDP_COMPLIANCE_CHECKLIST.md) · [docs/QA_CHECKLIST.md](docs/QA_CHECKLIST.md) · [docs/DEPLOYMENT_RUNBOOK.md](docs/DEPLOYMENT_RUNBOOK.md) · [docs/PILOT_PLAN.md](docs/PILOT_PLAN.md)
