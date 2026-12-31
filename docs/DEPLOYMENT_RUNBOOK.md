# NutriTrack — Deployment & Android Release Runbook

## 1. Android Release Signing & Build
1. Generate an upload keystore on a secure build machine (store outside the repo):
   ```powershell
   & "C:\Program Files\Java\jdk-21.0.12.1\bin\keytool.exe" -genkey -v -keystore C:\secure-keys\nutritrack-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias nutritrack-upload
   ```
2. Copy `mobile/android/key.properties.example` to `mobile/android/key.properties` and populate credentials securely.
3. Build signed release artifacts pointing to your HTTPS backend:
   ```powershell
   Set-Location mobile
   flutter build apk --release --dart-define=NUTRITRACK_API_BASE_URL=https://api.nutritrack.example.org
   flutter build appbundle --release --dart-define=NUTRITRACK_API_BASE_URL=https://api.nutritrack.example.org
   ```
4. Note: Without `key.properties`, `build.gradle.kts` falls back to debug signing **strictly for local build verification** — never distribute a debug-signed APK to field workers.

## 2. Backend & PostgreSQL Deployment (HTTPS Only)
1. Provision managed PostgreSQL 16 (or run `docker compose up -d` in `backend/` with strong `.env` secrets).
2. Required production environment variables:
   - `NUTRITRACK_DB_URL` (`jdbc:postgresql://<host>:5432/nutritrack?sslmode=require`)
   - `NUTRITRACK_DB_USER`, `NUTRITRACK_DB_PASSWORD`
   - `NUTRITRACK_JWT_SECRET` (cryptographically random, ≥ 32 bytes)
   - `NUTRITRACK_BOOTSTRAP_ADMIN_STAFF_ID` / `NUTRITRACK_BOOTSTRAP_ADMIN_PASSWORD` (remove after first login & password change)
   - `NUTRITRACK_OPENAPI_ENABLED=false` (keep Swagger UI disabled in production)
3. Build & run the non-root container:
   ```powershell
   docker build -t nutritrack-backend:0.1.0 backend/
   docker run -d -p 8080:8080 --env-file backend/.env --name nutritrack-api nutritrack-backend:0.1.0
   ```
4. Terminate **TLS 1.2+** in front of port `8080` (Nginx / Caddy / managed load balancer). Mobile release `network_security_config.xml` strictly rejects cleartext HTTP.

## 3. Backups, Restore Drill & Monitoring
- **Daily encrypted backup (`pg_dump`):**
  ```bash
  pg_dump "$DATABASE_URL" | gzip | gpg --symmetric --cipher-algo AES256 -o nutritrack_$(date +%F).sql.gz.gpg
  ```
- **Restore drill (isolated test DB):** decrypt, restore via `psql`, verify `flyway_schema_history` (`v2`), row counts, and `audit_records`.
- **Targets:** `RPO ≤ 24h`, `RTO ≤ 4h`.
- **Healthcheck / Monitoring:** poll `GET /api/v1/health` and `GET /actuator/health`. Ship logs safely (zero child PII — correlation IDs, status codes, durations only).
