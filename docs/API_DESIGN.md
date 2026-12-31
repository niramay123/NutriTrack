# NutriTrack — API Design (Spring Boot Backend, Phase 9)

**Base Path:** `/api/v1`  
**Protocol:** HTTPS only (TLS 1.2+), JSON UTF-8 (`application/json`).  
**Specification:** OpenAPI 3.1 generated via `springdoc-openapi` at `/v3/api-docs` and Swagger UI (disabled or authenticated in production).  
**Auth Header:** `Authorization: Bearer <access_token>` (except `/auth/login`, `/auth/refresh`, `/health`).

## 1. Standard Conventions

### Error Envelope (`RFC 7807`-style)
```json
{
  "timestamp": "2026-12-30T18:30:00Z",
  "status": 409,
  "code": "DUPLICATE_REVIEW_REQUIRED",
  "message": "Potential duplicate children found; review candidates before proceeding.",
  "correlationId": "req-7c2f...",
  "fieldErrors": []
}
```
Never include child names, DOBs, contacts, or stack traces in error messages or logs.

### Pagination & Sorting
Query parameters: `page` (0-indexed), `size` (default 25, max 100), `sort` (e.g. `displayName,asc`).
Response wrapper: `{ "items": [...], "page": 0, "size": 25, "totalElements": 128, "totalPages": 6 }`.

### Idempotency
All state-creating/sync endpoints accept `Idempotency-Key: <uuid>`. Replays return the original persisted outcome without duplicating records.

## 2. Endpoint Catalogue

### 2.1 Authentication & Users (`/auth`, `/users`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `POST` | `/auth/login` | Public | Exchange `staffId` + `password` for JWT access/refresh tokens + assigned location scopes |
| `POST` | `/auth/refresh` | Authenticated (refresh token) | Rotate refresh token & issue new access token |
| `POST` | `/auth/logout` | Authenticated | Revoke current refresh token session |
| `GET` | `/auth/me` | Authenticated | Profile, role, permissions, assigned AWCs |
| `GET` / `POST` | `/users` | `ADMINISTRATOR` | List/create staff users |
| `PATCH` | `/users/{id}` | `ADMINISTRATOR` | Update role, active flag, assigned location scopes |

### 2.2 Locations & Cycles (`/locations`, `/cycles`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/locations` | All (scoped) | List hierarchy (`type`, `parentId`, `q`) |
| `POST` | `/locations` | `ADMINISTRATOR` | Create location node |
| `GET` | `/cycles` | All | List screening years & Visit 1 / Visit 2 cycles |
| `POST` | `/cycles` | `ADMINISTRATOR` | Create upcoming screening year cycles |

### 2.3 Children & Aliases (`/children`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/children` | All (scoped) | Filterable/searchable registry (`q`, `awcId`, `phcId`, `blockId`, `classification`, `previousStatus`, `outcome`, `transition`, `screeningYear`, `visitType`, `gender`, `minAgeMonths`, `maxAgeMonths`, `hasTreatment`, `isReferred`, `fromDate`, `toDate`, `includeArchived`) |
| `POST` | `/children` | Admin, Field, Supervisor | Register child (returns `201` with permanent Child ID, or `409 DUPLICATE_REVIEW_REQUIRED` with candidate list unless explicit `acknowledgeDifferentCandidateIds` supplied) |
| `GET` | `/children/{childId}` | All (scoped) | Full profile, latest screening, aliases (permitted), provenance (permitted) |
| `PATCH` | `/children/{childId}` | Admin, Field, Supervisor | Controlled basic-info edit (`If-Match` / `version` optimistic lock + `reason`) |
| `POST` | `/children/{childId}/transfer` | Admin, Supervisor, Field | AWC transfer (writes `child_location_history`, keeps permanent ID & past screenings) |
| `POST` | `/children/{childId}/archive` | Admin, Supervisor | Soft archive with required `reason` |
| `POST` | `/children/{childId}/restore` | Admin, Supervisor | Restore archived child |
| `GET` / `POST` | `/children/{childId}/aliases` | All read / Admin, Supervisor, Field write | View/add search aliases |
| `POST` | `/children/merge/preview` | Admin, Supervisor | Preview affected screening/follow-up/alias counts before merge |
| `POST` | `/children/merge` | Admin, Supervisor | Transactional merge with explicit confirmation + `reason` |

### 2.4 Screenings & Transitions (`/screenings`, `/transitions`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/children/{childId}/screenings` | All (scoped) | Chronological screening history (default excludes superseded unless `includeSuperseded=true` for Admin/Supervisor) |
| `POST` | `/children/{childId}/screenings` | Admin, Field, Supervisor | Create append-only screening record + auto-compute transition + mark Visit outcome `COMPLETED` |
| `POST` | `/screenings/{screeningId}/correct` | Admin, Supervisor | Audited correction: inserts new record referencing `supersedesRecordId`, marks old `is_superseded=true`, requires `reason` |
| `GET` | `/transitions` | All (scoped) | Filter transitions by `transitionCode`, `category`, `cycleId`, `awcId`, `phcId`, `blockId` |
| `GET` | `/transitions/matrix` | All (scoped) | 3×3 matrix counts + non-comparable counts (always distinct children vs screening records) |

### 2.5 Follow-ups (`/follow-ups`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/follow-ups` | All (scoped) | AWC queue for `cycleId` + `awcId`, prioritising prior SAM/MAM, filterable by `outcome` |
| `PUT` | `/follow-ups/{childId}/cycles/{cycleId}/outcome` | Admin, Field, Supervisor | Record `NOT_AVAILABLE`, `NOT_FOUND`, `TRANSFERRED`, `NOT_CONDUCTED` (never touches classification) |

### 2.6 Duplicate Review (`/duplicates`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/duplicates/candidates` | Admin, Supervisor, Field (scoped) | List pending / review-later candidates ordered by tier (`HIGH`, `MEDIUM`, `LOW`) |
| `GET` | `/duplicates/candidates/{id}` | Admin, Supervisor, Field (scoped) | Full side-by-side comparison, signal breakdown, provenance |
| `POST` | `/duplicates/candidates/{id}/decision` | Admin, Supervisor, Field (scoped) | Submit `SAME_CHILD`, `DIFFERENT_CHILDREN`, or `REVIEW_LATER` with optional alias/merge confirmation |

### 2.7 Excel Import (`/imports`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `POST` | `/imports/upload` | Admin, Supervisor | Upload `.xlsx` (multipart); computes SHA-256 fingerprint, detects prior identical batch, returns worksheet list & detected headers |
| `POST` | `/imports/{batchId}/preview` | Admin, Supervisor | Submit per-worksheet column mappings; returns row validation preview, date-format warnings, unit warnings (e.g. `Weight (in gms)`!) |
| `POST` | `/imports/{batchId}/run-matching` | Admin, Supervisor | Execute duplicate matcher & populate review queue |
| `POST` | `/imports/{batchId}/commit` | Admin, Supervisor | Commit non-conflicting rows + confirmed matches transactionally; return full summary & downloadable error report |
| `GET` | `/imports/{batchId}/report` | Admin, Supervisor | Batch summary counts (`new`, `existing`, `potentialDuplicates`, `confirmedMatches`, `invalid`, `unresolved`) |

### 2.8 Sync (`/sync`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `POST` | `/sync/push` | Authenticated (scoped) | Batch upload queued client mutations with per-item `idempotencyKey`; returns per-item `SYNCED | DUPLICATE_IGNORED | CONFLICT | REJECTED` |
| `GET` | `/sync/pull` | Authenticated (scoped) | Delta pull using `sinceCursor` (opaque monotonic server token) scoped to user's assigned locations |

### 2.9 Reports & Exports (`/reports`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/reports/dashboard` | All (scoped) | Home KPI summary for `awcId` + `cycleId` |
| `GET` | `/reports/summary` | All (scoped) | Distribution, Visit 1 vs Visit 2 comparison, group-by (`AWC | PHC | BLOCK | YEAR`) |
| `GET` | `/reports/children-list` | All (scoped) | SAM / MAM / Normal / Not Assessed / Pending filtered lists |
| `GET` | `/reports/trends` | All (scoped) | Aggregated measurement trend series |
| `POST` | `/reports/export` | Admin, Supervisor (configurable) | Generate filtered `.xlsx` or `.pdf` export (logged in `audit_records`) |

### 2.10 Audit (`/audit`)
| Method | Path | Roles | Purpose |
|---|---|---|---|
| `GET` | `/audit` | `ADMINISTRATOR` (and scoped `SUPERVISOR` read if approved) | Search immutable audit trail by `entityType`, `entityId`, `actorId`, `action`, `from`, `to` |

## 3. Response Metric Discipline
Every reporting endpoint returns explicit `metricUnit` fields (`"UNIQUE_CHILDREN"`, `"SCREENING_RECORDS"`, or `"FOLLOW_UP_OUTCOMES"`) alongside counts so the UI can never conflate child totals with screening totals.
