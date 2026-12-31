# NutriTrack — System Architecture

## 1. Architectural Style

- **Mobile:** Offline-first **Flutter** (Dart) Android application using **feature-first** structure, **Riverpod** state management, **GoRouter** navigation, **Drift (SQLite)** local database, **`fl_chart`** for charts, **`flutter_secure_storage`** for secrets/tokens, and connectivity monitoring.
- **Backend (Phase 9):** **Modular monolith** using **Java 21 + Spring Boot**, Spring Security (JWT), Spring Data JPA, **PostgreSQL**, **Flyway** migrations, OpenAPI/Swagger, Apache POI (Excel import/export), and PDF report generation.
- **Pattern:** Clean separation of `presentation` → `domain` → `data` layers via repositories. No microservices.

```mermaid
flowchart TB
    subgraph Mobile["Android Mobile App (Flutter + Riverpod + GoRouter)"]
        UI["Presentation Layer\n(Figma Design System + 4-Tab Shell)"]
        DOM["Domain Layer\n(Use Cases, Transition Engine,\nDuplicate Matcher, Rules)"]
        DATA["Data Layer\n(Repositories + DAOs)"]
        DB[("Drift / SQLite\n(Local Source of Truth)")]
        QUEUE[("Persistent Sync Queue\n(Idempotency Keys)")]
        SEC[("Secure Storage\n(JWT + Device ID)")]
        UI --> DOM --> DATA
        DATA --> DB
        DATA --> QUEUE
        DATA --> SEC
    end

    subgraph Backend["Modular Monolith Backend (Spring Boot + Java 21)"]
        API["REST API Layer (/api/v1)\nSpring Security + JWT"]
        SVC["Domain Modules\nauth, users, locations, children,\nscreening, followups, transitions,\nsync, imports, reports, audit"]
        PG[("PostgreSQL + Flyway")]
        API --> SVC --> PG
    end

    QUEUE -- "HTTPS JSON\nIdempotent Sync" --> API
    SEC -. "Bearer Token" .-> API
```

## 2. Verified Development Environment (Phase 0 Inspection)

| Component | Detected Version / Path | Notes |
|---|---|---|
| OS | Windows 11 (26H2, 10.0.26300.10251) | Host dev environment |
| Flutter | `3.50.4` (channel `stable`, `C:\src\flutter`) | Ready |
| Dart | `3.14.4` (`windows_x64`) | Ready |
| Android SDK | Platform `android-36`, Build-Tools `36.0.0` (`C:\Users\Niramay\AppData\Local\Android\Sdk`) | All licenses accepted; `ANDROID_HOME` & `adb` not on shell PATH |
| Java / javac | Oracle JDK `21.0.12.1 LTS` | Ready (`JAVA_HOME` env var unset) |
| Maven | Bundled in IntelliJ IDEA CE `2025.2.6.3` (`mvn.cmd`) | Recommend generating Maven Wrapper (`mvnw`) in Phase 9 |
| Gradle | Not installed globally | Flutter projects include local `gradlew` |
| Docker | Docker Desktop installed | Recommended for local PostgreSQL in Phase 9 (`psql` not installed) |
| Git | `C:\Program Files\Git\cmd\git.exe` | Repository not yet initialized in workspace |
| Python | `3.14.7` | Available for offline read-only data verification scripts |
| Node / npm | Installed | Not required for Flutter/Spring stack |
| Visual Studio C++ | Missing MSVC/CMake workload | Only affects Windows desktop target; Android target unaffected |

## 3. Repository Structure

```text
NutriTrack/
  docs/
    source-data/            # Place untouched SAM_MAM 26-27.xlsx here
    PRODUCT_REQUIREMENTS.md
    SYSTEM_ARCHITECTURE.md
    DATABASE_DESIGN.md
    API_DESIGN.md
    SCREENING_WORKFLOW.md
    DUPLICATE_MATCHING_DESIGN.md
    OFFLINE_SYNC_DESIGN.md
    SECURITY_REQUIREMENTS.md
    IMPLEMENTATION_ROADMAP.md
    CURRENT_PROGRESS.md
    KNOWN_ISSUES.md
    DECISIONS.md
  mobile/                   # Initialized in Phase 1 (Flutter project)
  backend/                  # Initialized in Phase 9 (Spring Boot project)
```

Empty feature folders are intentionally **not** created during Phase 0. Target Flutter structure starting Phase 1:
- `lib/app/` — bootstrap, router (`GoRouter`), app shell, theme
- `lib/core/` — `config/`, `database/`, `errors/`, `network/`, `security/`, `sync/`, `utils/`, `widgets/`
- `lib/features/` — `authentication/`, `dashboard/`, `children/`, `locations/`, `screening/`, `followups/`, `transitions/`, `imports/`, `reports/`, `settings/`
- `lib/shared/` — domain enums, formatters, value objects

Target Spring Boot modules starting Phase 9:
- `auth`, `users`, `locations`, `children`, `screening`, `followups`, `transitions`, `sync`, `imports`, `reports`, `audit`

## 4. Figma Design System Contract (Authoritative Visual Specification)

**Source:** `https://www.figma.com/design/ZJc3IGBo79I4TlMSBdTzor/Nutritrack` (Page 1, 22 frames, base viewport `390 × 844`).  
**Important implementation rule:** The Figma design is mandatory for all visual styling in Phase 1 onward. Treat Figma's `Android status bar` (`9:41`, `5G`) and `Android gesture area` bar as **design-frame chrome only** — render native system bars via `SafeArea` / `SystemUiOverlayStyle` in Flutter rather than hardcoding fake status bars.

### 4.1 Color Tokens (Extracted from Figma Screens)

| Token Name | Hex | Usage in Figma |
|---|---|---|
| `primary` | `#104D3A` | Deep forest green: Splash bg, hero cycle card, primary CTAs, active chips, active nav label/icon, brand mark bg, Normal badge text |
| `primaryContainer` | `#DDF2E7` | Mint tint: icon tiles, sync banner bg, secondary CTA (`Register New Child`), Normal badge bg, active bottom-nav pill (`54×28`) |
| `primaryAccent` | `#16665D` | Teal: eyebrow labels (`NUTRITRACK`, `CHILD REGISTRY`), links (`See all`, `Sort by name`), progress fill, sync banner text |
| `heroBadgeBg` | `#BFE8D8` | `VISIT 2` badge bg on dark green hero card |
| `heroMutedText` | `#CCE5DC` | Subtitle / eyebrow text on dark green hero card & Splash |
| `heroSamText` | `#FFD5D5` | SAM metric number on dark green hero card |
| `heroMamText` | `#FFE0A5` | MAM metric number on dark green hero card |
| `heroNormalText` | `#BDEDD1` | Normal metric number on dark green hero card |
| `surface` | `#FFFFFF` | Screen background, cards, bottom bar, input fields |
| `surfaceMuted` | `#F3F7F5` | Progress card, search input bg, filter chips (unselected), notice cards, summary panel, `More Details` toggle |
| `surfaceIconTile` | `#F5F8F6` | Top bar circular/squircle icon buttons (profile, search, back) |
| `border` | `#DEE8E2` | Card borders, input borders, row dividers |
| `navBorder` | `#E0E8E3` | Bottom navigation top hairline divider |
| `progressTrack` | `#D8E6DE` | Unfilled portion of follow-up progress bar |
| `textPrimary` | `#142D25` | Headings, child names, input values, primary ink |
| `textSecondary` | `#50645B` | Metadata, helper text, previous hints, inactive nav icons/labels |
| `samBg` / `samText` | `#FDE8E8` / `#A72E35` | SAM status badge & deteriorated tile |
| `mamBg` / `mamText` | `#FFF0D6` / `#815106` | MAM & Pending status badge, Offline warning card |
| `chartSam` | `#C54C52` | Distribution stacked bar — SAM segment |
| `chartMam` | `#D09239` | Distribution stacked bar — MAM segment |
| `chartNormal` | `#34856B` | Distribution stacked bar — Normal segment |
| `chartNotAssessed` | `#82968B` | Distribution stacked bar — Not assessed segment |

### 4.2 Typography (`Inter`)
Bundle `Inter` font weights (Regular 400, Medium 500, SemiBold 600, Bold 700) locally in Flutter assets so offline Android rendering matches Figma without network font fetches.
- Splash title: `44px` Bold (lh 56)
- Screen titles (`Welcome back`, `Registered children`, `Nutrition summary`, `Work offline`): `29px` Bold (lh 37)
- Hero year (`2026–27`): `27px` Bold (lh 35)
- Top app bar title (`NutriTrack`, `Children`, `Follow-ups`, `Reports`, `Child profile`, `Quick screening`): `22px`–`24px` Bold
- Section headings (`Recently screened`, `New measurements`): `17px` Bold (lh 22)
- Card primary titles / child names: `15px` Bold (lh 19)
- Body / buttons / inputs: `14px` Regular/Medium/Bold (lh 18)
- Form labels / helper text: `13px` SemiBold/Regular (lh 17)
- Metadata / captions / links: `12px` Regular/Medium/Bold (lh 15)
- Eyebrow labels (`NUTRITRACK`, `SCREENING YEAR`, uppercase): `11px` Bold, tracking `+9%` (`letterSpacing: 1.0`)
- Badges & bottom nav labels: `11px` Bold/Medium (lh 14)

### 4.3 Shape, Spacing & Layout Metrics
- Horizontal screen padding: `20px`
- Card/section vertical gap: `12px` (`22px` on auth/form screens)
- Corner radii: Cards `18px`, Icon tiles `12px`–`16px`, Primary/secondary buttons `14px` (min height `48px`), Inputs `12px`, Badges/chips `8px`–`10px`, Active nav pill `14px` (`54×28`), Progress bar `3px` (height `6px`)
- Bottom navigation height: `62px` + native gesture inset; top bar height: `60px`
- Touch targets: minimum `44–48px` height on all interactive buttons, rows, and filter banners
- Prototype assets: Export clean SVG brand/nav/action icons from Figma (or match with crisp vector icons matching Figma stroke weight) during Phase 1 — never reference temporary Figma MCP URLs at runtime.

### 4.4 Prototype Navigation Map (78 Figma Interactions → GoRouter)
- `01 · Splash` → (`AFTER_DELAY`) → `/login` (`02 · Login`)
- `/login` → `/home` (`03 · Home`)
- Shell routes (4 tabs, `StatefulShellRoute`): `/home`, `/children`, `/follow-ups`, `/reports`
- Secondary pushed routes: `/awc-selection`, `/children/search`, `/children/register`, `/children/register/review`, `/children/register/saved`, `/children/:childId`, `/screening/:childId`, `/screening/:childId/comparison`, `/screening/:childId/saved`, `/follow-ups/next-child`, `/reports/filters`, `/reports/centre`, `/settings`, `/sync`, `/sync/online`
- Planned non-Figma extension routes: `/imports`, `/duplicates`, `/children/:childId/aliases`, `/children/:childId/merge`, `/follow-ups/:childId/outcome`, `/admin/users`, `/admin/audit`

## 5. Offline-First Data Flow & Module Boundaries

1. **Reads** always hit the local Drift SQLite database via repositories. UI streams reactively via Riverpod providers watching Drift queries.
2. **Writes** execute in a single SQLite transaction: mutate domain row(s) + append `audit_records` entry + enqueue `sync_queue` item with client-generated UUID and idempotency key.
3. **Sync engine** runs opportunistically on connectivity restore, app resume, and manual retry, strictly separated from feature UI.
4. **Pure domain logic** (name normalisation, similarity scoring, transition calculation, age calculation, validation) lives in pure Dart (and mirrors cleanly in Java on backend) with deterministic unit tests and zero Flutter/UI dependencies.
5. **No clinical thresholds** are embedded anywhere in domain or UI code; classification is an explicit human-entered/confirmed enum.
