# NutriTrack — Product Requirements Document

**Project:** NutriTrack — Child Nutrition Screening & Follow-up Management Mobile Application  
**Primary platform:** Android (field-friendly mobile app)  
**Design source of truth:** Figma file `Nutritrack` (`ZJc3IGBo79I4TlMSBdTzor`, Page 1 — 22 frames, 78 prototype interactions)  
**Status:** Phase 0 baseline (awaiting review before Phase 1)

## 1. Product Purpose & Real-World Workflow

NutriTrack tracks children's nutritional screening and follow-up across multiple Anganwadi Centres (AWCs). It replaces repetitive manual line-list management with a fast, offline-first field workflow while preserving every child's complete multi-year screening history.

- **Visit 1:** April – September (e.g. `2026–27 Visit 1`)
- **Visit 2:** October – March (e.g. `2026–27 Visit 2`)
- **Additional follow-ups:** Allowed at any date outside the two scheduled cycles.
- **Multi-year support:** `2026–27`, `2027–28`, `2028–29`, and future screening years. Children keep the same permanent Child ID across years and AWC transfers.

### Core User Journey

1. Open the app (Splash → Login on first use; offline sign-in support after initial auth).
2. Select or open an AWC.
3. View registered children for that AWC with prior SAM/MAM cases prioritised (healthy/Normal children remain visible and eligible).
4. Select a child and review the previous screening summary (date, measurements, classification, treatment/referral).
5. Enter only new measurements and changed clinical details (never re-entering name, DOB, guardian, or location).
6. Enter/confirm nutritional classification (`SAM`, `MAM`, `Normal`, `Not Assessed`) as an authorised human user.
7. Compare previous vs current measurements and confirm save (append-only new record).
8. Offer the next pending child immediately.

## 2. Product Principles

1. Minimise field-worker effort and repeated data entry.
2. Keep the common follow-up flow short and thumb-friendly on ordinary Android phones.
3. Show previous measurements alongside new measurement inputs.
4. Preserve every historical screening record (append-only workflow).
5. Support offline field work from day one.
6. Include all screened children, not only SAM and MAM cases.
7. Keep follow-up attendance outcomes strictly separate from nutritional classifications (never infer `Normal` from absence or missed visits).
8. Keep nutritional classification under authorised human confirmation using the applicable approved protocol — **no automated diagnostic cut-offs**.
9. Keep primary navigation lean (exactly four bottom tabs).
10. Require human review for potential duplicate identities — **never auto-merge**.

## 3. Navigation & Screen Scope (Figma-Aligned)

### Primary Bottom Navigation (4 tabs only)
1. **Home** (`03 · Home`)
2. **Children** (`05 · Child registry`)
3. **Follow-ups** (`11 · Follow-up list`)
4. **Reports** (`12 · Reports`)

Secondary navigation (via Profile & settings icon on Home or contextual routes): AWC selection, Profile & settings, Offline & sync, Excel import wizard, Duplicate review queue, User/role management, Audit logs.

### Mapping of All 22 Figma Frames (`ZJc3IGBo79I4TlMSBdTzor`)

| # | Figma Frame | Node ID | Feature Module | Primary Role |
|---|---|---|---|---|
| 01 | `01 · Splash` | `2:2` | `app` / `authentication` | Brand launch screen; auto-advances to Login |
| 02 | `02 · Login` | `2:14` | `authentication` | Staff ID + password sign-in, offline notice |
| 03 | `03 · Home` | `2:26` | `dashboard` | Active AWC card, offline sync banner, cycle hero card, quick actions, follow-up progress, recently screened |
| 04 | `04 · AWC selection` | `2:67` | `locations` | Switch active AWC (location hierarchy) |
| 05 | `05 · Child registry` | `2:84` | `children` | Search bar, quick chips (`All`, `SAM`, `MAM`, `Normal`, `Pending`), sort, child cards, Register New Child CTA |
| 06 | `06 · Child search` | `2:122` | `children` | Dedicated offline search state (name, ID, alias, guardian, AWC) |
| 07 | `07 · Child profile` | `2:139` | `children` | Permanent ID card, previous screening summary, treatment/referral, chronological history, Add Follow-up CTA |
| 08 | `08 · Quick screening` | `2:156` | `screening` | Child summary banner, date & cycle badge, Weight/Height/MUAC/SD score with previous hints, classification selector, collapsible `More Details` |
| 09 | `09 · Comparison` | `2:173` | `screening` / `transitions` | Previous vs current comparison table, transition badge (`Improved`/`Deteriorated`/`Unchanged`), explicit non-diagnosis disclaimer, Confirm and save / Edit |
| 10 | `10 · Successful save` | `2:190` | `screening` | Save confirmation; auto-advances or navigates to Next child / Follow-up list |
| 11 | `11 · Follow-up list` | `2:204` | `followups` | AWC switcher, Visit 2 counts (`Pending`, `Completed`, `Not available`), filter chips, prioritised child cards, `Start next pending child` |
| 12 | `12 · Reports` | `2:242` | `reports` | Year/Visit/Centre filter chips, Visit 1 vs Visit 2 distribution bar & table, transition summary tiles, AWC-wise summary |
| 13 | `13 · Profile and settings` | `2:277` | `settings` | Staff role card, Assigned centres, Offline & synchronisation, Role & access, Sign out |
| 14 | `14 · Offline and sync` | `2:294` | `sync` | Offline banner, pending synchronisation queue, last successful sync, link to online/synced state |
| 15 | `15 · Register child` | `2:311` | `children` | New child registration form (with optional fields per source workbook reality) |
| 16 | `16 · More details state` | `2:328` | `screening` | Expanded `More Details` section (head circumference, oedema, immunization, RBSK codes, treatment, referral, feedback, remarks) |
| 17 | `17 · Next child state` | `2:345` | `followups` / `screening` | Next pending child prompt immediately after saving a screening |
| 18 | `18 · Report filters` | `2:1194` | `reports` | Screening year, Visit, and AWC/scope filter selection, Apply / Reset |
| 19 | `19 · Centre report` | `2:1249` | `reports` | Filtered centre-specific breakdown |
| 20 | `20 · Registration review` | `2:1358` | `children` | Review before committing new child registration (also triggers duplicate check) |
| 21 | `21 · Registration saved` | `2:1413` | `children` | Confirmation with assigned permanent Child ID |
| 22 | `22 · Online and synced` | `2:1468` | `sync` | Online / synced confirmation state |

### Required Screens Not Yet in Figma (To Design Using Exact Figma Tokens)
The following master-spec screens must be added in their respective phases while strictly reusing the Figma visual tokens in `docs/SYSTEM_ARCHITECTURE.md`:
- Duplicate candidate review (`Same Child`, `Different Children`, `Review Later`, confidence tier, matching reasons, provenance) — Phase 3/4.
- Controlled duplicate child merge preview & alias management — Phase 3/4.
- Excel import wizard (file pick → sheet list → preview → column map → validate → duplicate review → summary/error report) — Phase 4.
- Extended follow-up outcomes picker (`Not Found`, `Transferred`, `Follow-up Not Conducted`) & AWC transfer flow — Phase 6.
- Sync conflict resolution & failed-item retry UI — Phase 8.
- Measurement trend charts (`fl_chart`) inside Child profile and Reports — Phase 3/10.
- Full 3×3 transition matrix, PHC/Block/Year-wise reports, Excel/PDF export controls — Phase 10.
- Role-gated User management & Audit log viewer — Phase 11.

## 4. Functional Requirements Summary

### 4.1 Home Dashboard (E1)
- Active screening year, active visit, selected AWC, sync status + pending count.
- Live DB-derived counts: total registered children, SAM, MAM, Normal, Not Assessed, pending & completed follow-ups.
- Recent screenings list.
- Primary actions: **Start Follow-up**, **Register New Child**.

### 4.2 Child Registry & Profile (E2–E3)
- Registration with permanent Child ID generation; optional fields remain nullable (guardian name/contact, DOB, head circumference, etc.).
- Fast offline search: partial name, Child ID, alias, guardian, AWC, location hierarchy.
- Combinable filters: classification, follow-up outcome, previous/current status, transition category, screening year & visit, location hierarchy (Block/Beet/PHC/Subcenter/AWC), gender/age range (when available), treatment/referral status, date range.
- Controlled basic-info correction (audited) and soft archive/restore (permission-gated).
- Profile shows permanent ID, DOB & age at selected screening date, gender, guardian, AWC, latest classification, previous screening summary, chronological history, measurement charts, treatment/referral history, aliases & import provenance (permission-gated).

### 4.3 Screening Form (E4)
- Auto-populates child identity, previous screening date/visit, previous measurements, previous classification, previous treatment/referral.
- Default screening date = today (editable with authorised correction).
- Core visible inputs matching Figma: Weight (kg), Height (cm), MUAC (cm), SD score, Nutritional classification (`SAM`, `MAM`, `Normal`, `Not Assessed`).
- Collapsible `More Details`: Head circumference (cm), Bilateral pitting oedema, Immunization, Birth defects code, Deficiencies code, Diseases code, Developmental delays/disabilities code, Other observations, Treatment given, Referred flag, Referred location, Feedback status, Remarks.
- Numeric keyboards, gentle sanity validation (non-blocking warnings where appropriate), draft support, duplicate-submit protection.

### 4.4 Follow-ups & Transfers (E5)
- Visit 1 (Apr–Sep), Visit 2 (Oct–Mar), Additional follow-ups.
- Attendance/workflow outcomes (distinct from nutritional status): `Pending`, `Completed`, `Not Available`, `Not Found`, `Transferred`, `Follow-up Not Conducted`.
- Prioritise previous SAM/MAM cases within AWC while keeping all children visible.
- AWC transfers preserve permanent Child ID and all historical records.

### 4.5 Status Transition Engine (E6)
- All 9 comparable transitions across `SAM`, `MAM`, `Normal`:
  - **Improved:** `SAM → MAM`, `SAM → Normal`, `MAM → Normal`
  - **Deteriorated:** `MAM → SAM`, `Normal → SAM`, `Normal → MAM`
  - **Unchanged:** `SAM → SAM`, `MAM → MAM`, `Normal → Normal`
- `Not Assessed`, missing, unavailable, or not-found records produce **incomplete / non-comparable** transitions (never coerced into a nutritional category).

### 4.6 Reports & Exports (E7)
- SAM, MAM, Normal, Not Assessed lists; 3×3 transition matrix; Improved/Deteriorated/Unchanged; Pending follow-ups; AWC-, PHC-, Block-, and Year-wise summaries; measurement trends.
- Every metric explicitly labels its unit: **unique children**, **screening records**, or **follow-up outcomes**.
- Filtered Excel/PDF export gated by permissions.

### 4.7 Duplicate Detection, Aliases & Excel Import (Parts F–G)
- Comparison-only name normalisation (original spellings preserved immutably).
- Multi-signal matching (exact/normalised, Levenshtein, Jaro-Winkler, token-based, configurable phonetic, DOB, gender, guardian, AWC, contact).
- Explainable confidence tiers (`High`, `Medium`, `Low`) — review priority only, **never auto-merge**.
- Explicit resolutions: `Same Child`, `Different Children`, `Review Later`; controlled transactional profile merge; alias search.
- Independent per-worksheet column mapping and idempotent re-import using file SHA-256 fingerprint, batch, worksheet, and row provenance.

### 4.8 Offline-First & Security (Parts H–I)
- Local SQLite (Drift) operational database with persistent idempotent sync queue.
- Roles: `ADMINISTRATOR`, `FIELD_WORKER`, `SUPERVISOR`, `READ_ONLY_VIEWER` with location scoping.
- JWT access/refresh, password hashing, HTTPS, secure token storage, audit logging, privacy-by-design (zero child PII in logs).

## 5. Non-Negotiable Historical Rules

1. Every new screening creates a new record (append-only workflow).
2. Never overwrite a prior screening with a later visit.
3. Never infer `Normal` because a child is absent from the SAM/MAM workbook.
4. Preserve original imported cell values and source row references.
5. Make all corrections auditable with reason, actor, and timestamp.
6. Keep permanent Child ID stable across years and AWC transfers.
7. Soft archive instead of destructive deletion.
8. Audit any controlled correction or merge.
9. Clearly separate unique child counts from screening-record counts and follow-up outcomes.
10. Record timestamps and user/device provenance on every mutation.

## 6. MVP Priority (Part N)

1. Import existing SAM/MAM records.
2. Detect spelling variations and possible duplicate children.
3. Review and confirm child identity.
4. Assign permanent Child IDs.
5. Search children quickly offline.
6. Open child profile and historical records.
7. Add a new screening.
8. Manage Visit 1 and Visit 2.
9. Calculate status transitions.
10. Preserve all old records.
11. Work offline.
12. Synchronise safely.

## 7. Real-World Source Data Note (`SAM_MAM 26-27.xlsx`)

Full read-only profiling of `docs/source-data/SAM_MAM 26-27.xlsx` (`272,692` bytes, SHA-256 `67c12611...`) confirmed **1,125** named screening rows (`117 SAM` across 30 cols + `1,008 MAM` across 29 cols — `Head Circumference` absent in `MAM`, shifting cols `R–AC`), no guardian/permanent-ID columns, `Weight (in gms)` containing kg values, numeric outliers (`Height 13–1012 cm`, `Weight 1–705`, `MUAC 0–15.5`), malformed dates (`06-0602026`), heavy AWC naming drift, `46` exact normalised duplicate groups, and `43` near-duplicate pairs (including a confirmed twin pair). See `docs/DATABASE_DESIGN.md`, `docs/DUPLICATE_MATCHING_DESIGN.md`, and `docs/KNOWN_ISSUES.md`.
