# NutriTrack Backend (Java 21 / Spring Boot 3.4.5)

Modular monolith backend mirroring the mobile Drift `v3` schema via Flyway (`V1__init_schema.sql`, `V2__seed_reference_data.sql`).

## Local Setup (PostgreSQL via Docker Desktop)
1. Copy `.env.example` to `.env` and fill in strong local values for `NUTRITRACK_DB_PASSWORD` and `NUTRITRACK_JWT_SECRET` (≥ 32 UTF-8 bytes).
2. Start Docker Desktop, then run:
   ```powershell
   docker compose up -d
   ```
3. Run tests (uses H2 `MODE=PostgreSQL` with Flyway enabled; no Docker required):
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Java\jdk-21.0.12.1"
   $mvn = "C:\Program Files\JetBrains\IntelliJ IDEA Community Edition 2025.2.6.3\plugins\maven\lib\maven3\bin\mvn.cmd"
   & $mvn -B test
   ```
4. Start locally with Swagger UI (`/swagger-ui.html`) using `-Dspring-boot.run.profiles=local` once PostgreSQL is running and environment variables from `.env` are set.

## Key API Surfaces (`/api/v1`)
- `/health`, `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/me`
- `/users` (admin only), `/locations`, `/cycles`, `/audit`
- `/children`, `/children/{id}/transfer`, `/archive`, `/restore`, `/aliases`, `/merge/preview`, `/merge`
- `/children/{id}/screenings`, `/screenings/{id}/correct`, `/transitions/matrix`, `/follow-ups`
- `/sync/push` (idempotent), `/sync/pull` (cursor delta)
- `/imports/upload` (Apache POI per-sheet detection), `/imports/{batchId}/report`
- `/reports/dashboard`, `/reports/summary` (explicit `metricUnit` fields)

See [../docs/API_DESIGN.md](../docs/API_DESIGN.md) and [../docs/DATABASE_DESIGN.md](../docs/DATABASE_DESIGN.md).
