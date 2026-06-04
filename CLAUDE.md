# ReadLog — Project Memory

> **ReadLog** is an offline-only, Android-first Flutter app for tracking daily
> book-reading progress and statistics across multiple books. No backend, no
> auth, single user; all data lives locally in SQLite (Drift). The headline
> metric is **pages read today**, shown prominently in the home app bar. It also
> has **auto-derived reading habits** (uHabits-style ✓/✗ grid + streaks) and
> optional **per-book daily reminders** (local notifications).

This file is the living guide for the codebase. Deep detail lives in `docs/`
(start at [`docs/INDEX.md`](docs/INDEX.md)). The MVP plan + acceptance matrix is
in `plans/2026-06-01/readlog-mvp.md`; the **Habits + Reminders** feature is in
`plans/2026-06-04/habits-feature.md`. Open/deferred work is in
[`TODOS.md`](TODOS.md).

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
> `reading_entry_dao.g.dart`, `habit_dao.g.dart`. These generated files **are
> committed**; never hand-edit them — regenerate with the `build_runner` command
> above.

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
| Notifications | `flutter_local_notifications` **20.1.0** + `timezone` **0.10.1** + `flutter_timezone` **5.1.0** — per-book reminders, all behind `ReminderScheduler` (`core/notifications/`) |
| Value objects | `Equatable` (no codegen) |
| Dates | civil-date helpers in `core/utils/date_x.dart`; stored as ISO `yyyy-MM-dd` **TEXT** (`intl` available for display) |
| Backup | JSON export/import (`share_plus`, `file_picker`) — **envelope v2** (reads v1) |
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
                                  #   guards DatabaseOpenException → recovery screen.
                                  #   Cold-start notification deep-link (resolveInitialLocation)
                                  #   + armReminders post-runApp in its OWN try/catch (init isolation)
  app/
    app.dart                      # ReadLogApp = MaterialApp.router (light/dark, system)
    router.dart                   # go_router routes (+ /habit/*, /settings, /not-found, 404 fallback)
    home_shell.dart               # Scaffold + NavigationBar(Books | Habits | Stats) over IndexedStack
    not_found_page.dart           # 404
    db_recovery_screen.dart       # AC-18 recovery UI ("Try again")
    widgets/                      # today_total_app_bar (headline), settings_action
  core/
    di/locator.dart               # get_it registrations (DB, DAOs, repos, cubits) + clock + scheduler seams
    database/                     # Drift: AppDatabase (schemaVersion 2), tables, DAOs (+ habit_dao),
                                  #   migration (v1→v2), DatabaseOpenException
    notifications/                # ReminderScheduler seam (NEW shared infra)
      reminder_scheduler.dart     #   interface + LocalNotificationsReminderScheduler + NoopReminderScheduler;
                                  #   wraps flutter_local_notifications + timezone (init, perm, schedule,
                                  #   cancel, rescheduleAll, dispose). idForBook = stable id; payload /book/:id
      reminder_book.dart          #   minimal ReminderBook value type (keeps core/notifications book-agnostic)
    progress/                     # ProgressEngine (PURE) + ReadingEntry        ← shared, no Flutter/Drift
    utils/                        # DateRange/Period, date_x (civilDate), Result, failures,
                                  #   zero_fill (shared sparse-rows→grid), hhmm (shared HH:mm validator)  ← shared
    theme/                        # M3 tokens, light/dark ThemeData, typography, spacing
    widgets/                      # StatTile, EmptyState, AppTextField, ProgressBar, StreakChip, confirmDestructive()
    backup/backup_model.dart      # versioned JSON envelope v2 (reads v1) + DTOs incl. BackupHabit (pure)
  features/
    books/
      domain/                     # Book entity (+ reminderEnabled/reminderTime), BookRepository (interface)
      data/                       # BookRepositoryImpl — transactional write path + setReminder + cancel-on-delete
      presentation/{cubit,pages,widgets}   # BooksCubit, BookFormCubit, ProgressUpdateCubit, BookReminderCubit,
                                  #   reminder_field (Daily-reminder switch + time picker, "around HH:mm")
    habits/                       # NEW feature — auto-derived reading goals + uHabits-style grid
      domain/                     # Habit entity, HabitType {yesno,count} (single fromStorage/toStorage),
                                  #   HabitEngine (PURE: isMet, bestStreak), HabitDay, HabitRepository (iface)
      data/habit_repository_impl  #   CRUD + derived grid/streak (reuses ReadingEntryDao + ProgressEngine + HabitEngine)
      presentation/{cubit,pages,widgets}   # HabitsCubit, HabitFormCubit, HabitDetailCubit;
                                  #   HabitsPage/HabitDetailPage/HabitFormPage; HabitTile, HabitHistoryGrid, HabitDayCell
    statistics/
      domain/                     # StatisticsRepository (+ DayPages/BookPages)
      data/                       # StatisticsRepositoryImpl — aggregation, zero-fill (shared helper), streak
      presentation/{cubit,pages,widgets}   # TodayTotalCubit (app-wide), StatisticsCubit, charts, breakdown
    backup/
      data/backup_service.dart    # export/import (recompute on import); habits inserted raw; reschedule post-commit
      presentation/{cubit,settings_page.dart}
test/                             # mirrors lib/ (unit + bloc + widget); e2e/{golden_flow,habits_flow}_test.dart
integration_test/app_test.dart    # device-grade end-to-end golden flow (TC-INT-001)
```

### Drift tables (schema v2)

| Table | Purpose | v2 additions |
|-------|---------|--------------|
| `Books` → `BookRow` | one row per tracked book | `+ reminderEnabled` (bool, default false), `+ reminderTime` (`HH:mm` TEXT, null), `+ categoryId` (INT null — inert hook) |
| `ReadingEntries` → `ReadingEntryRow` | one row per `(book, civil day)` — drives every stat **and** habit grid | unchanged |
| `Habits` → `HabitRow` *(NEW)* | one row per reading **goal** definition. **No per-day check-in** — the ✓/✗ grid is derived from `ReadingEntries` | id, name, `type` TEXT (`'yesno'｜'count'`), `targetPages` INT null, createdAt, `archivedAt` null (soft-archive), `sortOrder`, `categoryId` INT null (inert hook) |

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

## How a reading habit is evaluated

Habits are **reading-only and auto-derived** — there is *no* per-day check-in to
store or tap. A habit is just a goal definition (`Habit`: name, type, target). Its
daily ✓/✗ comes from the **global per-day total pages** (Σ across *all* books — two
books both count) the rest of the app already computes.

```
For habit H and civil day D:
  dayTotal(D) = Σ pagesRead where date = D            (ReadingEntryDao.watchSumByDateInRange)
  met(H, D)   = H.type == yesno ? dayTotal(D) > 0
                                : dayTotal(D) >= H.targetPages   ← HabitEngine.isMet (THE one rule)

  grid          = [ HabitDay(D, met, isToday) for D in daysIn(range) ]   (zero-filled, DST-safe)
  currentStreak = ProgressEngine.currentStreak(metDates, today)          ← REUSE (over MET-days)
  bestStreak    = HabitEngine.bestStreak(metDates)                       (longest consecutive run)
```

Four non-obvious rules a future maintainer must **not** "fix":

1. **"Met" is defined exactly once** — `HabitEngine.isMet` (`features/habits/domain/`).
   It is pure (no Flutter/Drift, no `DateTime.now()`). A `count` habit with a null
   target throws rather than counting as met. Enforced by a grep test (one `isMet`).
2. **The streak is fed MET-days, not entry-days** — `currentStreak`/`bestStreak`
   take `grid.where((d) => d.met)`, never `distinctEntryDates`. Feeding raw entry
   dates would over-count a `count` habit (reading 10/day under a 50/day target is a
   ✗, streak 0). `HabitEngine` deliberately does **not** redefine `currentStreak` —
   it reuses `ProgressEngine.currentStreak` (the single streak definition).
3. **Today is tri-state — never ✗** (`HabitDay.isToday`): met → ✓; today-not-yet-met
   → **neutral** (the day hasn't passed); past-miss → ✗. The today cell and the
   streak read the *same* `met(today)` boolean (the repo builds the grid once), so
   they can never disagree.
4. **Habit grids reuse the midnight-rollover seam** — `HabitsCubit`/`HabitDetailCubit`
   re-anchor "today" on `AppLifecycleState.resumed` **and** the shared
   `MidnightScheduler` timer that `TodayTotalCubit` uses (no duplicated `Timer`), so
   an open app rolls the grid/streak over at midnight.

A newly-created habit shows **retroactive** history immediately (its grid is derived
from past reading — no backfill). Editing a `count` target **re-evaluates the whole
history** by design (a `confirmDestructive(...)` warns; versioning is a TODO).
Discoverability: an "Auto-tracked from your reading" subtitle + an "X pages to go
today" nudge that routes to the **Books** tab. Full ASCII derivation in
[`docs/architecture.md`](docs/architecture.md).

---

## Reminders (per-book local notifications)

Optional **one daily reminder per book** (`Books.reminderEnabled` / `reminderTime`
as `HH:mm` local). Every plugin call lives behind **`ReminderScheduler`**
(`core/notifications/reminder_scheduler.dart`) — the single seam (real
`LocalNotificationsReminderScheduler` + `NoopReminderScheduler` for tests/degrade),
mirroring the `MidnightScheduler` pattern.

- **Inexact by design** — `AndroidScheduleMode.inexactAllowWhileIdle`, so it needs
  **no** `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM` permission. The UI copy says
  **"around HH:mm"** — inexact timing is *intended*, do not "fix" it to exact.
- **Tap → `/book/:id`** — payload routing works **warm** (tap handler wired in
  `init`) and **cold** (`main.dart` reads `getNotificationAppLaunchDetails()` →
  `resolveInitialLocation`; a since-deleted book resolves to `/not-found`, no crash).
- **Reschedule** — app-start `rescheduleAll` (enabled-only, from the DB) is the
  source of truth; a `BOOT_COMPLETED` receiver is best-effort. Stable id from
  `bookId`, so reschedules overwrite (no duplicates); deleting a book cancels it.
- **Init isolation** — scheduler init runs **post-`runApp`, fire-and-forget, in its
  OWN try/catch** (`armReminders`), *never* inside the `DatabaseOpenException` path:
  a timezone/plugin hiccup must NOT route the user to the DB-recovery screen.
- **Permission** — Android 13+ `POST_NOTIFICATIONS` requested on first enable;
  denial degrades (toggle stays off + "open settings" hint), never crashes.

---

## Adding a Drift migration

The DB is at **`schemaVersion 2`** (`lib/core/database/app_database.dart`). The
**v1→v2** migration is already done (additive: it `createTable(habits)` and
`addColumn`s `Books.categoryId` / `reminderEnabled` / `reminderTime`, guarded by
`if (from < 2)`; `reminderEnabled` carries a column default so the `ALTER TABLE ADD
COLUMN` backfills existing rows). It is proved non-destructive by a hand-rolled v1
fixture test (`test/helpers/v1_schema.dart` + `app_database_migration_test.dart`,
TC-HMIG-001). To evolve the schema **further** (the next step is `2 → 3`):

1. Edit `core/database/tables.dart` (add column/table/index).
2. **Bump `schemaVersion`** in `AppDatabase` (`2 → 3`).
3. Add a new `if (from < 3) { … }` step in `MigrationStrategy.onUpgrade(m, from,
   to)` (leave the `from < 2` step intact); keep `beforeOpen`'s
   `PRAGMA foreign_keys = ON`. A NOT NULL column added to a non-empty table needs a
   `withDefault(...)` (see `reminderEnabled`).
4. Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs`.
5. Add a migration test opening a prior-version DB (follow the v1-fixture pattern in
   `test/helpers/v1_schema.dart` — Drift's `SchemaVerifier` infra is deferred).

## Backup format (JSON) — envelope v2 (reads v1)

Versioned envelope `{ schemaVersion: 2, exportedAt, books[], readingEntries[],
habits[] }` (`core/backup/backup_model.dart`). `books[]` carry the reminder fields
(`reminderEnabled`/`reminderTime`, normalized to off/null when disabled) +
`categoryId`; `habits[]` carry the full goal definition + `categoryId`. Export
writes all rows (including derived `currentPage`/`finishedAt`/`pagesRead`) for a
human-readable, lossless file.

**Import (`replace` only) recomputes** `pagesRead`/`currentPage`/`finishedAt` from
the raw `endPage` sequences via `ProgressEngine` — the file's derived values are
*not trusted* — inside **one transaction** (wipe + reinsert; rolls back on failure).
**Habits are inserted raw** (they have no derived fields — a habit's visible ✓/✗
state re-derives from the recomputed `ReadingEntries`). After the transaction
commits, `ReminderScheduler.rescheduleAll` re-arms the restored reminders (a
scheduler failure is swallowed so the committed restore still stands).

- **Backward read:** the reader accepts versions **1 and 2** and rejects only `> 2`
  with `BackupVersionException` (before any mutation). A **v1 file** imports cleanly
  → `habits: []`, reminders off, `categoryId` null.
- Parsing stays **strict** — a missing/mistyped required field, a bad habit `type`,
  a malformed `HH:mm`, or `count` target < 1 throws `FormatException` (surfaced as a
  typed `BackupFailure`) rather than silently corrupting history.
- `HabitType.fromStorage`/`toStorage` (one mapping) and the single `isValidHhmm`
  validator are reused by the DTOs — no second parser.

---

## Out of scope

Backend / sync / auth · multi-device · ebook/PDF reading · tags/genres/shelves ·
social · **backdated logging UI** (schema is ready, but needs a forward cross-day
`pagesRead` recompute) · **"merge" import** (only "replace" ships). **Web is
unsupported** — Drift's native SQLite needs `dart:ffi`, so the target is Android
(`flutter build apk`).

> **No longer out of scope** (shipped 2026-06-04): reading **habits**/goals and
> per-book **reminders/notifications**.

**Category hook (deferred feature):** nullable `Books.categoryId` /
`Habits.categoryId` columns + backup fields already landed (always `null`), and the
habit read-path takes an inert `categoryId` param. The category *feature* (a
`Categories` table + category-scoped habits) is **deferred** — it is now a pure
**additive** change with no schema/backup bump. Do not remove the unused columns.

All open/deferred work — including the migrated MVP items (backdated logging; "pages
left · ETA"; personal-best day) — is tracked in [`TODOS.md`](TODOS.md).

---

## Status

**Habits + Reminders shipped (2026-06-04).** **522 tests green** · `flutter analyze`
0 issues · `dart format` idempotent · `ProgressEngine` + `date_range` + `HabitEngine`
coverage 100% · **QA health score 97/100 → SHIP** (`plans/2026-06-04/qa-report.md`).
0 defects found this pass; the only open items are the **device-only reminder
checklist** (fire / warm+cold tap / reboot / permission-denial / init-isolation) and
a **visual light/dark eyeball** of the Habits tab — both inherent CI limitations, not
bugs. Schema is at **v2** (migration v1→v2 fixture-verified); backup envelope **v2**
(reads v1). MVP baseline was 301 green / QA 96 (`plans/2026-06-01/qa-report.md`).
`flutter build apk --debug` is the canonical device build — see the devops notes
below for the toolchain history.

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
