# NutriTrack — Offline-First & Synchronisation Design

## 1. Local-First Principle

SQLite (via **Drift**) is the mobile application's operational source of truth. The field worker must be able to complete an entire AWC visit with zero internet connectivity and survive app restarts or device reboots without losing data.

### Fully Functional Offline Operations
- Launch & resume authenticated session (after initial online sign-in)
- Switch AWC & browse location hierarchy
- Search children (name, partial name, permanent ID, aliases, guardian, AWC)
- Filter child registry & follow-up list
- View child profiles, screening history, and transitions
- Register new children (using offline-safe permanent ID format, see `DECISIONS.md`)
- Record new screenings & drafts (append-only)
- Record follow-up attendance outcomes
- View locally computed dashboard metrics & reports

## 2. Persistent Sync Queue (`sync_queue`)

Every local mutating operation runs inside **one SQLite transaction**:
1. Persist domain entity change(s) (`children`, `screening_records`, `follow_up_outcomes`, etc.)
2. Append `audit_records` entry
3. Insert `sync_queue` row

| Field | Type | Description |
|---|---|---|
| `id` | UUID PK | Queue row identifier |
| `client_mutation_id` | UUID (unique) | Identifies the logical mutation |
| `device_id` | UUID | Stable installation ID stored in secure storage |
| `user_id` | UUID | Actor creating the mutation |
| `entity_type` | Enum/Text | `CHILD`, `SCREENING`, `FOLLOW_UP_OUTCOME`, `ALIAS`, `DUPLICATE_DECISION`, `TRANSFER` |
| `entity_id` | UUID | Target domain record ID |
| `operation_type` | Enum | `CREATE`, `UPDATE`, `ARCHIVE`, `TRANSFER`, `RESOLVE_DUPLICATE`, `MERGE` |
| `payload_json` | Text | Serialised DTO payload |
| `idempotency_key` | UUID (unique) | Sent as `Idempotency-Key` header / per-item key |
| `sync_state` | Enum | `PENDING`, `SYNCING`, `SYNCED`, `FAILED`, `CONFLICT` |
| `retry_count` | Int | Incremented on recoverable failure |
| `next_retry_at` | Timestamp | Exponential backoff target |
| `last_error_code` | Text (nullable) | Safe machine error code (e.g. `NETWORK_TIMEOUT`, `HTTP_503`, `VERSION_CONFLICT`) |
| `last_error_summary` | Text (nullable) | User-safe message (**zero child PII**) |
| `created_at` / `updated_at` | Timestamp (UTC) | Ordering and diagnostics |

## 3. Sync State Machine

```mermaid
stateDiagram-v2
    [*] --> PENDING : Local transaction commits
    PENDING --> SYNCING : Connectivity detected / Manual retry
    SYNCING --> SYNCED : Server returns SYNCED or DUPLICATE_IGNORED
    SYNCING --> FAILED : Timeout / 5xx / Recoverable error
    SYNCING --> CONFLICT : 409 Version / Business conflict
    FAILED --> SYNCING : Backoff elapsed / Manual retry
    CONFLICT --> PENDING : Authorised resolution chosen
    CONFLICT --> SYNCED : Server state accepted
    SYNCED --> [*]
```

## 4. Synchronisation Protocol

1. **Connectivity trigger:** Listen to connectivity changes + periodic background trigger when online + manual **Sync now** button. Never spam requests on flaky captive portals — ping lightweight `/health` before flushing.
2. **Stuck-item recovery:** On app startup, reset any items stranded in `SYNCING` (from app kill mid-request) back to `PENDING` (safe because writes are idempotent!).
3. **Ordered Push (`POST /api/v1/sync/push`):**
   - Upload in FIFO dependency order (e.g. `CHILD` before its `SCREENING_RECORD`, `ALIAS`, or `FOLLOW_UP_OUTCOME`).
   - Send small batches (e.g. 20 mutations/batch) to tolerate slow rural connections.
   - Server checks `sync_idempotency_keys` inside the DB transaction — if already processed, returns `DUPLICATE_IGNORED` (mobile marks `SYNCED`).
4. **Delta Pull (`GET /api/v1/sync/pull?sinceCursor=...`):**
   - Pull only records scoped to the user's assigned locations changed after `sinceCursor`.
   - Upsert inside a local SQLite transaction without overwriting unsynced local `PENDING`/`CONFLICT` edits.
   - Advance `sinceCursor` only after the transaction commits.
5. **Retry Backoff:** Exponential backoff (`5s`, `15s`, `60s`, `5m`, `15m`, capped at `60m`) for network/5xx errors. Do not auto-retry `4xx` validation/auth errors (`401` triggers token refresh or prompts re-login while preserving queue!).

## 5. Conflict Handling Policy

| Entity | Policy |
|---|---|
| `screening_records` | **Append-only** — two different screenings for the same child are BOTH preserved (never overwrite!). Duplicate replay caught by `client_mutation_id` / `idempotency_key`. |
| `children` profile edits | Optimistic concurrency via `version`. If server `version` > base version sent by device, mark `CONFLICT` and present a controlled side-by-side resolution screen to authorised user (never silently overwrite). |
| `follow_up_outcomes` | Latest timestamp wins only if neither is `COMPLETED`; a `COMPLETED` outcome linked to a screening record always takes precedence over `PENDING`/`NOT_AVAILABLE`. |
| `duplicate_review_decisions` / `merges` | Server validates state; if already merged/resolved differently, return `CONFLICT` for Supervisor/Admin review. |

## 6. UI Surface (Matches Figma `03 · Home`, `14 · Offline and sync`, `22 · Online and synced`)

- Home banner (`03 · Home`): shows `Offline · N records waiting to sync` (or `Online · All synced` / `N failed — tap to retry` / `N conflicts need review`).
- Dedicated Sync screen (`14 · Offline and sync` / `22 · Online and synced`): displays connection badge, pending count, failed count, conflict count, last successful sync timestamp, per-item queue summary, manual **Retry sync** button, and safe conflict resolution entry point.

## 7. Required Test Scenarios (Phase 8 & Phase 12)
1. Save new child + screening offline → kill app → reopen → verify data intact and queue `PENDING`.
2. Restore connectivity → push succeeds → verify `SYNCED`.
3. Replay identical `POST /sync/push` payload → verify 0 duplicate rows on server.
4. Simulate app termination mid-`SYNCING` → reopen → item resets to `PENDING` and syncs safely.
5. Partial batch failure (item 3 of 5 fails with `503`) → items 1, 2, 4, 5 succeed or retry cleanly without losing item 3.
6. Two devices edit same child profile offline → second push triggers `CONFLICT`, neither silently overwrites.
7. Two devices add different screenings for same child offline → both persist on server, transitions recompute cleanly.
8. Token expiry (`401`) during sync → queue preserved until re-auth.
