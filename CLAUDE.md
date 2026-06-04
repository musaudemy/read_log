# ReadLog — Project Memory

> **ReadLog** is an offline-only, Android-first Flutter app for tracking daily
> book-reading progress and statistics across multiple books. No backend, no
> auth, single user; all data lives locally in SQLite (Drift). The headline
> metric is **pages read today**, shown prominently in the home app bar.

This file is the living guide for the codebase. Deep detail lives in `docs/`
(start at [`docs/INDEX.md`](docs/INDEX.md)); the full plan + acceptance matrix is
in `plans/2026-06-01/readlog-mvp.md`.

---

## Toolchain — FVM-pinned (read this first)

This project is pinned to **Flutter 3.35.7 / Dart 3.9.2** via **FVM** (`.fvmrc`).
A different global Flutter may be installed (e.g. 3.24.2) — **do not use it**.
Always run Flutter/Dart through FVM so everyone builds on the pinned SDK:

```bash
dart pub global activate fvm     # once, if fvm isn't installed
fvm install                      # installs the SDK from .fvmrc (3.35.7)
fvm flutter --version            # should report 3.35.7 / Dart 3.9.2
```

All commands below are `fvm flutter …` / `fvm dart …`. Drop the `fvm` prefix
**only** if your global SDK already matches `.fvmrc`.

```bash
fvm flutter pub get                                          # install deps
fvm dart run build_runner build --delete-conflicting-outputs # regenerate Drift code
fvm flutter analyze                                          # lint — must be 0 issues
fvm flutter test                                             # unit + bloc + widget (+ headless e2e)
fvm flutter test integration_test                            # device-grade golden flow (needs emulator)
fvm flutter run                                              # run on a device/emulator
fvm flutter build apk --debug                                # Android debug build
```

> **`build_runner` is required after a clean clone** (and after changing any Drift
> table/DAO) — it generates `app_database.g.dart`, `book_dao.g.dart`,
> `reading_entry_dao.g.dart`. These generated files **are committed**; never
> hand-edit them — regenerate with the `build_runner` command above.

---

## Stack

| Concern | Choice |
|---------|--------|
| SDK | **Flutter 3.35.7 / Dart 3.9.2** (FVM-pinned via `.fvmrc`) |
| State | `flutter_bloc` 9.x — **one Cubit per feature** (states are `Equatable`) |
| DI | `get_it` 9.x service locator (`lib/core/di/locator.dart`) |
| Navigation | `go_router` 15.x (`lib/app/router.dart`) |
| Local DB | `drift` **2.29.0** (+ `drift_dev` 2.29.0) on SQLite, `sqlite3_flutter_libs`, `path_provider`, `path` |
| Charts | `fl_chart` **0.69.2** (isolated behind `PeriodBarChart`) |
| Value objects | `Equatable` (no codegen) |
| Dates | civil-date helpers in `core/utils/date_x.dart`; stored as ISO `yyyy-MM-dd` **TEXT** (`intl` available for display) |
| Backup | JSON export/import (`share_plus`, `file_picker`) |
| Lints | `flutter_lints` 4.x + strict rules in `analysis_options.yaml` |

### Pinned-version rationale (see `pubspec.yaml` comments — do not bump blindly)
- **`drift` / `drift_dev` 2.29.0** — newest line that still uses analyzer 7.x. On
  Dart 3.9.2 the old 2.23.0 pin no longer resolves (it pulls analyzer ^6 / the
  removed `_macros` package); analyzer 8.x (drift 2.30+) forces `test ≥ 1.31.1`
  (needs Dart 3.10) and conflicts with `bloc_test` 10 + `flutter_test`'s pinned
  `test_api`. Keep `drift == drift_dev`. Revisit at Dart 3.10.
- **`fl_chart` 0.69.2** — 0.70+ migrated to the Flutter 3.27 `Color` API
  (`Color.withValues` / `Color.a`). 0.69.2 builds and the `BarChart` API we use is
  identical across 0.69–0.71, so the pin is invisible to `period_bar_chart.dart`.

---

## Architecture — feature-first + light clean layers

Presentation = BLoC/Cubit over **reactive Drift streams**. Framework-free domain
primitives live in `core/` and are shared by both features (no cross-feature
imports). Dependency direction: `presentation → domain ← data → core`.

```
lib/
  main.dart                       # bootstrap: configureDependencies → runApp;
                                  #   guards DatabaseOpenException → recovery screen
  app/
    app.dart                      # ReadLogApp = MaterialApp.router (light/dark, system)
    router.dart                   # go_router routes (incl. /settings, 404 fallback)
    home_shell.dart               # Scaffold + NavigationBar(Books/Stats) over IndexedStack
    not_found_page.dart           # 404
    db_recovery_screen.dart       # AC-18 recovery UI ("Try again")
    widgets/                      # today_total_app_bar (headline), settings_action
  core/
    di/locator.dart               # get_it registrations (DB, DAOs, repos, cubits) + clock seam
    database/                     # Drift: AppDatabase, tables, DAOs, migration, DatabaseOpenException
    progress/                     # ProgressEngine (PURE) + ReadingEntry        ← shared, no Flutter/Drift
    utils/                        # DateRange/Period, date_x (civilDate), Result, failures  ← shared
    theme/                        # M3 tokens, light/dark ThemeData, typography, spacing
    widgets/                      # StatTile, EmptyState, AppTextField, ProgressBar, StreakChip, confirmDestructive()
    backup/backup_model.dart      # versioned JSON envelope + DTOs (pure)
  features/
    books/
      domain/                     # Book entity, BookReadingEntry, BookRepository (interface)
      data/                       # BookRepositoryImpl — transactional write path (the core algorithm)
      presentation/{cubit,pages,widgets}   # BooksCubit, BookFormCubit, ProgressUpdateCubit
    statistics/
      domain/                     # StatisticsRepository (+ DayPages/BookPages)
      data/                       # StatisticsRepositoryImpl — aggregation, zero-fill, streak
      presentation/{cubit,pages,widgets}   # TodayTotalCubit (app-wide), StatisticsCubit, charts, breakdown
    backup/
      data/backup_service.dart    # export/import (recompute on import)
      presentation/{cubit,settings_page.dart}
test/                             # mirrors lib/ (unit + bloc + widget); e2e/golden_flow_test.dart
integration_test/app_test.dart    # device-grade end-to-end golden flow (TC-INT-001)
```

---

## Conventions (follow these)

- **Cubit per feature** — feature state lives in `features/<f>/presentation/cubit`;
  every state extends `Equatable`. No business math in widgets — cubits call the
  repo/engine; widgets read `Book`'s `ProgressEngine`-backed getters.
- **Repos wrap DAOs** — `features/<f>/data` repository impls call `core/database`
  DAOs and map rows → domain models. The `domain` layer holds entities +
  repository interfaces and has **no Flutter/Drift imports**. SQL aggregation
  stays in DAOs (only `SUM`/`GROUP BY`); business rules stay out of DAOs.
- **One source of truth for math** — the `max(0, …)` day-delta clamp and
  `isValidPage` exist in **exactly one place**: `lib/core/progress/progress_engine.dart`
  (enforced by AC-NF5 / a grep test). Never duplicate the clamp anywhere.
- **Dates** — a reading entry's `date` is a **local civil date stored as ISO
  `yyyy-MM-dd` TEXT** (timezone/DST-proof). Use `civilDate(DateTime)` /
  `parseCivilDate(String)` from `core/utils/date_x.dart`. "Today" always comes from
  an **injected clock** (`DateTime Function() clock`) — never a hidden
  `DateTime.now()` in logic, so tests are deterministic.
- **Styling is tokens-only** — feature widgets pull color/spacing/typography from
  `core/theme`; no raw color or size literals. M3 (`useMaterial3`), system
  light+dark. Use M3 `FilledButton`/`Card` directly + the `confirmDestructive(...)`
  helper (there is no bespoke button/dialog wrapper).
- **Named, typed errors** — `DatabaseOpenException`, `DatabaseFailure`,
  `ValidationFailure`, `BackupFailure`, `BackupVersionException`. Write/form paths
  return a non-optional `Result<T>`; no raw Drift internals reach the UI.
- **Generated files are committed** — `*.g.dart` are checked in and excluded from
  analysis. Don't hand-edit; regenerate with `build_runner` (see Toolchain).

### The two non-obvious invariants
1. **`currentPage` invariant + atomic write** — on every page update,
   `BookRepositoryImpl.updateCurrentPage` runs *inside one `db.transaction`*:
   baseline lookup → `pagesRead = ProgressEngine.pagesReadForDay(baseline, newPage)`
   → upsert today's `(book, date)` entry → set `currentPage = max(startPage, newPage)`
   and `finishedAt = (newPage >= totalPages) ? (existing ?? now) : null`. `finishedAt`
   is **set AND cleared** (a downward correction below `totalPages` un-finishes the
   book). Any failure rolls the whole transaction back (no desync) — AC-17 / F1+F2.
2. **Midnight-timer rollover** — `TodayTotalCubit` re-derives "today" on
   `AppLifecycleState.resumed` **and** on a `Timer` armed to the **next local
   midnight** (so the headline rolls over even while the app stays foregrounded
   across midnight). It always cancels its subscription + timer before
   re-subscribing (no stacking) — AC-16 / F3.

---

## Core progress algorithm — "pages read on a day"

The heart of the app. Each book has a baseline (`startPage`, default 0) and one
**reading entry per day** recording the *end page* reached. Pages read are derived
deltas, clamped ≥ 0. The pure rule is `ProgressEngine.pagesReadForDay` (one
definition only).

```
On setting current page = P for book B on day D (today):
  baseline = endPage of B's latest reading_entry with date < D
             (or B.startPage if none)

  IN ONE DB TRANSACTION (atomic):
    upsert reading_entry(B, D):
        endPage   = P
        pagesRead = max(0, P − baseline)      // ProgressEngine.pagesReadForDay
    B.currentPage = max(B.startPage, P)
    B.finishedAt  = (P >= B.totalPages) ? (B.finishedAt ?? now) : null

Today's TOTAL (headline)  = Σ pagesRead where date = today
Pages read in [range]     = Σ pagesRead where date ∈ range
Per-day series (chart)    = SUM(pagesRead) GROUP BY date, zero-filled via daysIn()
Per-book breakdown        = SUM(pagesRead) GROUP BY bookId
Current streak            = consecutive days up to today (or yesterday if today
                            unlogged) with ≥1 entry
```

Correctness: same-day re-edits upsert by `(bookId, date)` and recompute from the
*pre-today* baseline (only net daily progress counts); a downward correction gives
`max(0, …) = 0` (never negative) and clears `finishedAt`; the start page is never
counted; today is always the max date, so no later row needs recomputation
(backdating would — see Out of Scope). Full prose + ASCII flow in
[`docs/architecture.md`](docs/architecture.md).

---

## Adding a Drift migration

The DB ships at `schemaVersion 1` with an empty `onUpgrade` skeleton
(`lib/core/database/app_database.dart`). To evolve the schema:

1. Edit `core/database/tables.dart` (add column/table/index).
2. **Bump `schemaVersion`** in `AppDatabase` (e.g. `1 → 2`).
3. Add the stepwise change in `MigrationStrategy.onUpgrade(m, from, to)` (guard by
   `from`); keep `beforeOpen`'s `PRAGMA foreign_keys = ON`.
4. Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs`.
5. Add a migration test opening a prior-version DB.

## Backup format (JSON)

Versioned envelope `{ schemaVersion, exportedAt, books[], readingEntries[] }`
(`core/backup/backup_model.dart`). Export writes all rows (including derived
`currentPage`/`finishedAt`/`pagesRead`) for a human-readable, lossless file.
**Import (`replace` only, MVP) recomputes** `pagesRead`/`currentPage`/`finishedAt`
from the raw `endPage` sequences via `ProgressEngine` — the file's derived values
are *not trusted* — inside **one transaction** (wipe + reinsert; rolls back on
failure). An unknown `schemaVersion` is rejected with `BackupVersionException`
before any mutation.

---

## Out of scope (MVP)

Backend / sync / auth · multi-device · reading goals/targets · reminders /
notifications · ebook/PDF reading · tags/genres/shelves · social · **backdated
logging UI** (schema is ready, but needs a forward cross-day `pagesRead` recompute
— TODO-1) · **"merge" import** (only "replace" ships). **Web is unsupported** —
Drift's native SQLite needs `dart:ffi`, so the target is Android (`flutter build apk`).

Filed TODOs (see plan): TODO-1 backdated logging; TODO-2 "pages left · ETA at
current pace"; TODO-3 personal-best day + long-press quick-add sheet.

---

## Status

301 tests green · `flutter analyze` 0 issues · `dart format` idempotent ·
`ProgressEngine` + `date_range` coverage 100% · **QA health score 96/100 → SHIP**
(`plans/2026-06-01/qa-report.md`). One medium DI clock-seam gap was found and fixed
in QA; one low transient dual-list UX nit is documented (no action). `flutter build
apk --debug` is the canonical device build — see the devops notes below for the
toolchain history.

---

## Build / Devops Notes (Android)

> The two original toolchain blockers (Android SDK licenses; JDK 21 vs Gradle 8.3)
> were resolved during SP-01, and the Flutter↔plugin skew that blocked the APK on
> the old global Flutter 3.24.2 (recent `file_picker`/`share_plus`/`path_provider`/
> `sqlite3_flutter_libs` write `compileSdk flutter.compileSdkVersion` inside their
> own `android {}` block, which 3.24.2 didn't expose to plugin subprojects) is
> resolved by the **FVM Flutter 3.35.7 pin** (its Gradle plugin exposes
> `flutter.*` to plugin subprojects). This is exactly option (A) from the SP-01
> devops analysis — a single SDK bump fixes the whole plugin set with no code
> change.

Android config retained from SP-01 (keep these):

| File | Setting | Why |
|------|---------|-----|
| `android/gradle/wrapper/gradle-wrapper.properties` | `gradle-8.12-all.zip` | 8.3 rejects Java 21; 8.12 supports it |
| `android/settings.gradle` | AGP `8.6.1`, Kotlin `1.8.22` | AGP 8.6.1 supports Gradle 8.12 + Java 21 |
| `android/gradle.properties` | HTTP `connectionTimeout`/`socketTimeout` = 120000 | survive slow `dl.google.com` reads |

- **SDK licenses (resolved):** accept non-interactively via
  `yes | "<SDK>\cmdline-tools\…\bin\sdkmanager.bat" --sdk_root="<SDK>" --licenses`.
- **JDKs:** `C:\Program Files\Java\jdk-21` (21.0.7) and Android Studio JBR are
  available; there is no usable Java 17 here, hence the Gradle/AGP bump path.
- First build on a fresh machine needs Google-Maven/Maven-Central access for any
  AGP plugin versions not yet cached; the 120s HTTP timeouts make slow links
  survivable. Offline-restricted networks: use the `devops` worker + offline-install
  skill (`~/.claude/skills/devops/offline-install.md`).
