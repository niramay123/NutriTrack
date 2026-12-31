# NutriTrack — Screening & Follow-up Workflow

## 1. Core Field Screening Loop (Minimising Effort)

Mapped directly to Figma frames `03 · Home` → `11 · Follow-up list` / `05 · Child registry` → `07 · Child profile` → `08 · Quick screening` → `16 · More details state` → `09 · Comparison` → `10 · Successful save` → `17 · Next child state`.

```mermaid
flowchart LR
    A["03 Home\nStart Follow-up"] --> B["11 Follow-up List\nPrioritised SAM/MAM First"]
    B --> C["07 Child Profile\nor Direct Quick Screening"]
    C --> D["08 Quick Screening\nPrev Values Shown Inline"]
    D -. "Optional Expand" .-> E["16 More Details\nOedema, HC, RBSK Codes,\nTreatment, Referral"]
    E --> D
    D --> F["09 Comparison\nPrev vs Current +\nTransition Badge"]
    F -- "Edit" --> D
    F -- "Confirm & Save" --> G["10 Successful Save\nAppend-Only Record"]
    G --> H["17 Next Child State\nNext Pending in AWC"]
    H --> D
```

## 2. Screening Cycle Definitions

| Cycle | Window | Label Example | Notes |
|---|---|---|---|
| `VISIT_1` | 1 April – 30 September | `2026–27 · Visit 1` | First annual screening round |
| `VISIT_2` | 1 October – 31 March | `2026–27 · Visit 2` | Second annual screening round |
| `ADDITIONAL` | Any date | `2026–27 · Additional` | Extra follow-ups between/outside main rounds |

The screening year rolls from `1 April` to `31 March` (Indian financial/academic year, matching `SAM_MAM 26-27.xlsx` `April 2026 to March 2027`). Default date is today; authorised correction allowed.

### Excel Visit 1 / Visit 2 Repeat Rule (User Mandate, ADR-012)
- In `SAM_MAM 26-27.xlsx` (covering `April 2026` through `December 2026` in both `SAM` and `MAM` sheets):
  - **`April 2026` – `September 2026`** → **`VISIT_1`**
  - **`October 2026` – `March 2027`** → **`VISIT_2`**
- If a child already recorded in `VISIT_1` appears again in `VISIT_2` (exact match or reviewer-confirmed fuzzy match — **never auto-merged**), record the `VISIT_2` entry as a **follow-up `screening_records` row under the same permanent `child_id`**, preserving the `VISIT_1` record unchanged.
- If a follow-up row has no explicit day-level date (only the month section banner, e.g. `Oct.2026`, `Nov.2026`, `Dec.2026`), record `screening_date_precision = 'MONTH'` and `screening_month_label` (e.g. `Oct 2026`). Display **only the month and year** in UI and reports — never fabricate a day.

## 3. Child Prioritisation Order in Follow-up List

When an AWC is selected for a cycle, children are ordered to speed up high-priority visits while keeping **all** children accessible:
1. `Pending` children whose previous confirmed classification was `SAM`
2. `Pending` children whose previous confirmed classification was `MAM`
3. `Pending` children with no prior screening or `Not Assessed`
4. `Pending` children whose previous confirmed classification was `Normal`
5. Non-pending outcomes (`Not Available`, `Not Found`, `Follow-up Not Conducted`, `Transferred`)
6. `Completed` children (still tappable for viewing or recording an `ADDITIONAL` follow-up)

Tie-breaker within tier: display name ascending (or longest gap since last screening).

## 4. Follow-up Attendance Outcomes vs Nutritional Classification

These are **two strictly separate axes**:

| Axis | Allowed Values | Rule |
|---|---|---|
| **Follow-up Outcome** (workflow/attendance) | `PENDING`, `COMPLETED`, `NOT_AVAILABLE`, `NOT_FOUND`, `TRANSFERRED`, `NOT_CONDUCTED` | Tracks whether screening occurred for a cycle. `COMPLETED` is set automatically when a screening record is saved. |
| **Nutritional Classification** (clinical) | `SAM`, `MAM`, `NORMAL`, `NOT_ASSESSED` | Entered/confirmed by an authorised human user under the approved protocol. **Never** inferred from attendance outcomes or workbook absence. |

## 5. Screening Entry Form Rules (`08 · Quick screening` + `16 · More details state`)

- **Auto-loaded read-only banner:** Child name, permanent Child ID, gender, DOB & calculated age on screening date, guardian (if available), AWC, previous screening date & cycle.
- **Core inputs (always visible above fold):**
  - Weight (`kg`, decimal numeric keyboard, shows `Previous X.X kg`)
  - Height (`cm`, decimal numeric keyboard, shows `Previous XX.X cm`)
  - MUAC (`cm`, decimal numeric keyboard, shows `Previous XX.X cm`)
  - SD score (text/numeric input supporting values like `<-3`, `-4`, `-2.5`, shows `Previous ...`)
  - Nutritional classification segmented buttons: `SAM`, `MAM`, `Normal`, `Not assessed` — helper text matching Figma: *"Enter or confirm the classification as an authorised user."*
- **Collapsible `More Details` section:**
  - Head circumference (`cm`)
  - Bilateral pitting oedema (`Yes` / `No` / `Unknown`)
  - Immunization as per age (`Yes` / `No` / `Unknown`)
  - RBSK codes: Defects at birth, Deficiencies, Diseases, Developmental delays/disabilities
  - Other observations
  - Treatment given (`Yes` / `No` / `Unknown`) + details
  - Referred to higher centre (`Yes` / `No` / `Unknown`) + Referred location (suggest previously seen canonical names like `NRC Taloda`, `SDH Taloda`, `VCDC` while preserving custom text) + Feedback status
  - Remarks
- **Draft support:** In-progress form state auto-saves locally as a draft (keyed by `childId + cycleId`) so interrupted visits don't lose input; drafts never affect reports or counts.
- **Validation:** Soft warnings for implausible jumps/ranges (never hard-block valid extreme clinical values without reason). Classification is required to confirm save (`NOT_ASSESSED` is allowed when measurement/assessment could not be completed).
- **Double-submit prevention:** Unique `client_mutation_id` per form submission + button disabled while transaction commits.

## 6. Status Transition Engine (Pure Domain Service)

Compares the **most recent prior non-superseded screening** (prior to the new screening's date/order) with the **new confirmed screening**.

### Complete 3×3 Comparable Matrix

| Previous ↓ \ Current → | `SAM` | `MAM` | `NORMAL` |
|---|---|---|---|
| **`SAM`** | `SAM_TO_SAM` (**Unchanged**) | `SAM_TO_MAM` (**Improved**) | `SAM_TO_NORMAL` (**Improved**) |
| **`MAM`** | `MAM_TO_SAM` (**Deteriorated**) | `MAM_TO_MAM` (**Unchanged**) | `MAM_TO_NORMAL` (**Improved**) |
| **`NORMAL`** | `NORMAL_TO_SAM` (**Deteriorated**) | `NORMAL_TO_MAM` (**Deteriorated**) | `NORMAL_TO_NORMAL` (**Unchanged**) |

### Non-Comparable / Incomplete Cases
Any pair where **either** side is `NULL` (first screening), `NOT_ASSESSED`, or where follow-up outcome is `NOT_AVAILABLE` / `NOT_FOUND` / `TRANSFERRED` / `NOT_CONDUCTED`:
- `transition_code` = `NON_COMPARABLE`
- `transition_category` = `NON_COMPARABLE`
- Never coerced to `Normal` or counted inside the Improved/Deteriorated/Unchanged denominator (mirrors Figma `12 · Reports`: *"86 children with classifications in both visits"*).

### Comparison Screen Disclaimer (`09 · Comparison`)
Display verbatim Figma framing: *"Based on the classification you entered, not an automated diagnosis."*

## 7. AWC Transfer Workflow
1. User selects **Transfer AWC** from Child profile (or Transfer outcome from Follow-up list).
2. Chooses destination AWC and effective date + optional reason.
3. App appends a `child_location_history` record and updates `children.current_awc_id`.
4. All prior `screening_records` retain their original `awc_id` snapshot — historical AWC reports remain accurate!
5. Permanent Child ID remains unchanged.

## 8. Controlled Corrections (Append-Only Auditability)
Normal users cannot edit or delete saved screenings. Authorised `SUPERVISOR` / `ADMINISTRATOR` users may submit a **Correction** with a required reason: creates a new `screening_records` row pointing to `supersedes_record_id`, flags the old row `is_superseded = true`, recomputes the affected `status_transitions` row(s), and writes an `audit_records` entry preserving before/after snapshots.
