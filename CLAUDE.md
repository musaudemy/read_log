# ReadLog — Project Memory

> **ReadLog** is an offline-only, Android-first Flutter app for **reading FB2
> e-books** and tracking daily reading progress + statistics across multiple
> books. No backend, no auth, single user; all data lives locally in SQLite
> (Drift) + the imported `.fb2` files in app-private storage. The headline metric
> is **pages read today**, shown prominently in the home app bar — and it is now
> driven by **actually reading in the in-app reader** (the manual page editor was
> removed). It also has **auto-derived reading habits** (uHabits-style ✓/✗ grid +
> streaks) and optional **per-book daily reminders** (local notifications).

This file is the living guide for the codebase. Deep detail lives in `docs/`
(start at [`docs/INDEX.md`](docs/INDEX.md)). The MVP plan + acceptance matrix is
in `plans/2026-06-01/readlog-mvp.md`; the **Habits + Reminders** feature is in
`plans/2026-06-04/habits-feature.md`; the **FB2 Reader + Library** epic (schema
v3 / backup v3) is in `plans/2026-06-05/fb2-reader-feature.md` (+ its
`test-specs.md` and `qa-report.md`). Open/deferred work is in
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
> `reading_entry_dao.g.dart`, `habit_dao.g.dart`, `reader_settings_dao.g.dart`.
> These generated files **are committed**; never hand-edit them — regenerate with
> the `build_runner` command above.

> **Device reader perf gate** — `fvm flutter test integration_test` runs the
> device-only AC-PERF gate (`integration_test/reader_test.dart`: real isolate parse
> + fling-scroll on a >5 MB fixture; **p95 frame < 16 ms**). It needs an emulator
> and is excluded from the headless `fvm flutter test` run.

---

## Stack

| Concern | Choice |
|---------|--------|
| SDK | **Flutter 3.35.7 / Dart 3.9.2** (FVM-pinned via `.fvmrc`) |
| State | `flutter_bloc` 9.x — **one Cubit per feature** (states are `Equatable`) |
| DI | `get_it` 9.x service locator (`lib/core/di/locator.dart`) |
| Navigation | `go_router` 15.x (`lib/app/router.dart`) |
| Local DB | `drift` **2.29.0** (+ `drift_dev` 2.29.0) on SQLite, `sqlite3_flutter_libs`, `path_provider`, `path` |
| FB2 reader | **pure-Dart** FB2 parse (`xml` — already transitive via drift) in a background **isolate** (`compute`); synthetic char-based pages; continuous vertical scroll; images decoded lazily (`Image.memory` + `cacheWidth`) |
| File identity | `uuid` (client-generated row ids — the backend seam) + `crypto` sha256 (import dedupe by content hash) — both already transitive |
| Charts | `fl_chart` **0.69.2** (isolated behind `PeriodBarChart`) |
| Notifications | `flutter_local_notifications` **20.1.0** + `timezone` **0.10.1** + `flutter_timezone` **5.1.0** — per-book reminders, all behind `ReminderScheduler` (`core/notifications/`) |
| Value objects | `Equatable` (no codegen) |
| Dates | civil-date helpers in `core/utils/date_x.dart`; stored as ISO `yyyy-MM-dd` **TEXT** (`intl` available for display) |
| Backup | **backup v3** — a schema-driven full snapshot + the imported `.fb2` files in a **zip** (`archive`, `share_plus`, `file_picker`). No legacy JSON compat. |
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
- **`archive`** is the only *genuinely new* dep the FB2 epic added (backup v3 zip
  read/write); `xml` / `uuid` / `crypto` were already transitive (drift→xml; others
  pull crypto/uuid). Confirmed it doesn't perturb the analyzer-7 / `test` pin. **Do
  not bump drift** to "fix" anything here.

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
    di/locator.dart               # get_it registrations (DB, DAOs, repos, cubits) + clock/scheduler/id-gen/file-store seams
    database/                     # Drift: AppDatabase (schemaVersion 3), tables, DAOs (+ habit_dao, reader_settings_dao),
                                  #   migration (v1→v2, v2→v3), DatabaseOpenException. The id-gen seam is wired into
                                  #   AppDatabase's CONSTRUCTOR (the v2→v3 UUID backfill runs before getIt exists)
    fb2/                          # PURE FB2 engine (no Flutter/Drift) — sp-r2
      fb2_parser.dart             #   XML → Fb2Document (nodes, TOC tree, binaries, totalChars); typed Fb2ParseException
      fb2_document.dart           #   plain isolate-transferable nodes/metadata/TOC value types
      synthetic_pages.dart        #   the ONE offset↔page mapping (pageSize 1500; finished-at-tail rule)
      fb2_metadata.dart           #   <title-info> extraction + missing-field reporting
    reader/reading_tracker.dart   # PURE dwell/monotonic tracker (confirmed vs bookmark) — sp-r7, fake-clock testable
    notifications/                # ReminderScheduler seam (shared infra)
      reminder_scheduler.dart     #   interface + LocalNotificationsReminderScheduler + NoopReminderScheduler
      reminder_book.dart          #   minimal ReminderBook value type (keeps core/notifications book-agnostic)
    progress/                     # ProgressEngine (PURE): pagesReadForDay (the clamp) + recomputeBook (the one walk) + ReadingEntry
    utils/                        # DateRange/Period, date_x (civilDate), Result, failures, id_generator (uuid seam),
                                  #   zero_fill, hhmm  ← shared
    theme/                        # M3 tokens, light/dark ThemeData, typography, spacing, reading_theme (reader palettes/fonts)
    widgets/                      # StatTile, EmptyState, AppTextField, ProgressBar, StreakChip, confirmDestructive()
    backup/                       # backup v3 (pure): snapshot.dart (generic per-table dump + reminder denylist),
                                  #   backup_archive.dart (zip read/write + zip-slip sanitize)
  features/
    books/
      domain/                     # Book entity (+ uuid/format/filePath/fileHash/totalChars/series/bookmarkOffset/confirmedOffset),
                                  #   BookRepository (frozen v3 interface: previewImport/commitImport/resetReadingProgress/updateCurrentPage),
                                  #   ImportPreview + BookMetadata
      data/                       # BookRepositoryImpl (transactional write path + import copy-then-insert + reset),
                                  #   BookFileStore (app-private books/<uuid>.fb2, sha256 dedupe), CoverStore
      presentation/{cubit,pages,widgets}   # BookshelfCubit (3-shelf split from ONE watchAllBooks), ImportCubit,
                                  #   BookReminderCubit; bookshelf_page (cover cards), read-only book_detail_page, CoverCard
    reader/                       # NEW feature — the continuous-scroll FB2 reader (sp-r6/r7)
      domain/                     # ReaderRepository + ReaderSettingsStore (interfaces), ReaderBook, ReaderSettings, ReaderPageChange
      data/                       # ReaderRepositoryImpl (BookDao + BookFileStore), ReaderSettingsStoreImpl, fb2_parse_runner (isolate seam)
      presentation/{cubit,pages,widgets}   # ReaderCubit (load/scroll→page/settings/exit-commit), ReaderPage,
                                  #   reader_node_view (lazy Image.memory), controls overlay, TOC sheet, settings sheet, Save/Keep dialog
    habits/                       # auto-derived reading goals + uHabits-style grid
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
      data/backup_service.dart    # backup v3: schema-driven snapshot + zip-with-.fb2-files; atomic import
                                  #   (validate version → extract to tmp (zip-slip safe) → DB-txn restore + recompute
                                  #   via ProgressEngine.recomputeBook → atomic books/ dir swap → startup reconcile)
      presentation/{cubit,settings_page.dart}
test/                             # mirrors lib/ (unit + bloc + widget); e2e/{golden_flow,habits_flow,fb2_golden_flow}_test.dart
                                  #   (fb2_golden_flow = TC-R9-E2E-001: import→read→exit-commit→backup round-trip)
integration_test/                 # device-grade gates: app_test.dart (engine money-path), reader_test.dart
                                  #   (TC-R9-INT-001 AC-PERF p95 frame < 16 ms — device-only)
```

### Drift tables (schema v3)

| Table | Purpose | v3 additions (over v2) |
|-------|---------|--------------|
| `Books` → `BookRow` | one row per tracked book | `+ uuid` (TEXT, **NOT NULL UNIQUE** — client-generated id; the backend seam), `+ format` (TEXT, default `'fb2'`), `+ filePath`/`+ fileHash` (TEXT null — the imported `.fb2` + its sha256), `+ totalChars` (INT, default 0 — synthetic-page input), `+ seriesName`/`+ seriesIndex` (TEXT null), `+ bookmarkOffset`/`+ confirmedOffset` (INT, default 0 — **char offsets**: resume position vs monotonic confirmed progress). `ReadingEntries` got `+ uuid` too. v2's reminder/category cols unchanged. |
| `ReadingEntries` → `ReadingEntryRow` | one row per `(book, civil day)` — drives every stat **and** habit grid | `+ uuid` (backfilled) |
| `Habits` → `HabitRow` | one row per reading **goal** definition (✓/✗ derived from `ReadingEntries`) | unchanged from v2 |
| `ReaderSettings` → `ReaderSettingsRow` *(NEW)* | reader display/behaviour settings, keyed by **nullable `bookId`** (the `null` row = global default; a per-book row overrides field-by-field) | id, `bookId` INT null (UNIQUE), `fontScale` REAL, `fontFamily`/`themeMode`/`orientationLock` TEXT |

> **v2→v3 migration is additive + non-destructive** (AC-R17): legacy books are kept and stay fully
> trackable (`format` defaults `'fb2'`, offsets `0`). `uuid` can't be added `NOT NULL UNIQUE` to a
> populated table in one step — the migration adds it **nullable → backfills via the id-generator seam
> (wired into `AppDatabase`'s constructor, NOT `getIt`, since migration runs before DI) → `CREATE
> UNIQUE INDEX`**. Verified by a frozen v2 fixture (`test/helpers/v2_schema.dart` +
> `app_database_migration_test.dart`, TC-R1-MIG-*).

---

## Conventions (follow these)

- **Cubit per feature** — feature state lives in `features/<f>/presentation/cubit`;
  every state extends `Equatable`. No business math in widgets — cubits call the
  repo/engine; widgets read `Book`'s `ProgressEngine`-backed getters.
- **Repos wrap DAOs** — `features/<f>/data` repository impls call `core/database`
  DAOs and map rows → domain models. The `domain` layer holds entities +
  repository interfaces and has **no Flutter/Drift imports**. SQL aggregation
  stays in DAOs (only `SUM`/`GROUP BY`); business rules stay out of DAOs.
- **One source of truth for math** — the `max(0, …)` day-delta clamp, `isValidPage`,
  and the per-book `recomputeBook` walk live in **exactly one place**:
  `lib/core/progress/progress_engine.dart`; the offset↔page mapping lives only in
  `lib/core/fb2/synthetic_pages.dart`. Enforced by AC-NF5 grep tests
  (`test/core/progress/ac_nf5_grep_test.dart`, TC-R9-GREP-001/002 +
  `habit_engine_grep_test.dart`). Never duplicate the clamp or the recompute walk.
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

## FB2 Reader + Library (schema v3 / backup v3)

The headline metric is now driven by **reading in the app**, not manual entry
(`AC-R6`: manual book creation + the page editor were removed). The reader is a
**new caller** of the unchanged `updateCurrentPage` engine above — it adds no new
math (the AC-NF5 single-clamp/single-recompute invariant still holds).

### Import → library
- **FB2-only, file-driven.** A book is created by importing an `.fb2` file (in-app
  pick **or** the Android `.fb2` `VIEW`/`SEND` intent-filter → "Open with → ReadLog").
  Two-step flow: **`previewImport(path)`** parses (pure `Fb2Parser`) + sha256-hashes +
  **dedupes by content hash before any copy** (AC-R3) → **`commitImport(...)`** copies
  the file to app-private `<appDocs>/books/<uuid>.fb2`, then inserts one linked row
  (`format`, `filePath`, `fileHash`, `totalChars`, `totalPages` **derived** from
  `totalChars`). The copy is rolled back if the row insert throws (no orphan file).
- **Metadata** (title/author/series) is auto-read from `<description>`; only **missing**
  fields prompt the user (`AC-R2`). The cover is extracted from the FB2 `<coverpage>`
  and cached by uuid (`CoverStore`); the card shows a typographic placeholder if none.
- **3 shelves** — Reading / Not started / Finished — derived **in `BookshelfCubit`
  from a single `watchAllBooks()` stream** (Eng C9), not three DB queries. Shelf rule:
  `finishedAt != null` → Finished; else `isStarted` (`confirmedOffset > 0`) → Reading;
  else Not started.

### Reading → synthetic page → `updateCurrentPage`
A "page" for reflowable FB2 is **synthetic**: a content-stable unit of
`SyntheticPages.pageSize` (= 1500) chars. `totalPages = ceil(totalChars / pageSize)`;
`pageForOffset = floor(offset / pageSize)` (clamped to the last page). Positions are
stored as **char offsets** (device-independent — retuning `pageSize` never invalidates
a saved position). The FB2 parses **in a background isolate** (`compute`, with a
timeout → typed error state); images decode **lazily** (`Image.memory` + a `cacheWidth`
cap — the real OOM risk), never eagerly for the whole book.

### The dwell / bookmark / confirmed model (the non-obvious heart of r7)
`ReadingTracker` (PURE, fake-clock testable) keeps **two decoupled positions** as you
scroll:

```
confirmedOffset  — the furthest *read* char offset. MONOTONIC up-only (AC-R11): it
                   never decrements. A page advances confirmed only if it was reached
                   by a CONTIGUOUS SCROLL and dwelled on ≥ kReadingDwellFloor (~1.5 s)
                   — the peek-prevention floor (AC-R12). Drives stats on exit.
bookmarkOffset   — the LATEST position incl. peeks/jumps (AC-R13). Drives "reopen
                   here". A TOC jump moves the bookmark only — NEVER confirmed.
finished         — furthest CONFIRMED offset reaches totalChars (the C3 tail rule —
                   do NOT infer from floor/ceil coinciding at the last page).
```

**On exit/background** (`ReaderCubit.notifyExit`/`commitOnExit`), the tracker is settled
and confirmed progress is committed **exactly once** through
`updateCurrentPage(book, page-for-confirmed, now)` — so the headline / streaks / stats
/ habits update with no engine change (AC-R16). If the reader skimmed **ahead** of
confirmed (`bookmarkPage > confirmedPage`), a conditional **Save (bookmark) / Keep
(confirmed)** dialog is offered, default **Keep** (AC-R14). A deliberate re-read uses
**`resetReadingProgress`** (transactional wipe + `confirmDestructive` blast-radius copy).

Reader **settings** (font size/family, day/night palette, orientation lock) persist as a
**global default + per-book overrides** in the `ReaderSettings` table (the `null`-`bookId`
row is the global default; a per-book row overrides it field-by-field) — AC-R8.

### ADRs (hold the line)
ADR-1 FB2-only (no manual UI; `updateCurrentPage` retained, reader-driven) ·
ADR-2 synthetic pages from char offsets · ADR-3 monotonic up-only progress (single
`ProgressEngine`; reset for re-read) · ADR-4 bookmark decoupled from confirmed ·
ADR-5 dwell-floor peek detection **+ the Save/Keep dialog (both IN the MVP** — the
RESOLVED owner decision overrode the reviewers' "defer") · ADR-6 continuous vertical
scroll; global+per-book settings · ADR-7 client UUID + injected id-generator seam
(backend = a future swappable repository decorator; **no sync infra built**) ·
ADR-8 backup v3 (schema-driven snapshot + zip-with-files; recompute on import; reject
newer; reminders excluded) · ADR-9 reader/library UI designer-owned.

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

The DB is at **`schemaVersion 3`** (`lib/core/database/app_database.dart`). The
**v1→v2** (habits + reminders) and **v2→v3** (FB2 reader: book `uuid`/`format`/file/
chars/series/offset cols + `ReadingEntries.uuid` + the `ReaderSettings` table) migrations
are both done — additive, non-destructive, guarded by `if (from < 2)` / `if (from < 3)`,
each proved by a frozen prior-version fixture (`v1_schema.dart` / `v2_schema.dart` +
`app_database_migration_test.dart`). The **`uuid NOT NULL UNIQUE` backfill** is the
non-obvious one: nullable add → backfill via the **id-generator seam wired into
`AppDatabase`'s constructor** (migration runs *before* `getIt` — never reach into the
locator) → `CREATE UNIQUE INDEX`. To evolve the schema **further** (next is `3 → 4`):

1. Edit `core/database/tables.dart` (add column/table/index).
2. **Bump `schemaVersion`** in `AppDatabase` (`3 → 4`).
3. Add a new `if (from < 4) { … }` step in `MigrationStrategy.onUpgrade(m, from, to)`
   (leave the `from < 2` / `from < 3` steps intact); keep `beforeOpen`'s
   `PRAGMA foreign_keys = ON`. A NOT NULL column added to a non-empty table needs a
   `withDefault(...)`; a `NOT NULL UNIQUE` id needs the nullable→backfill→index dance.
4. Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs`.
5. Add a migration test opening a prior-version DB (follow the `v2_schema.dart`
   fixture pattern — Drift's `SchemaVerifier` infra is deferred).
6. **Backup v3 needs no edit** for a new table/column — the snapshot is generic; just
   confirm the schema-coverage guard (TC-R8-SNAP-004) still passes (a new field is
   auto-included or must be added to the explicit denylist).

## Backup format — backup v3 (zip-with-files; replaces JSON v1/v2)

Backup v3 (ADR-8) is a **`.zip`** of a **schema-driven full snapshot**
(`backup.json` = every table, every column, version-tagged) **+ each book's raw
`.fb2` file** under `books/`. It **replaces** the v1/v2 JSON envelope outright — no
back-compat (no real backups existed). New columns/tables flow through with **no
backup-code change** (the snapshot is generic — `core/backup/snapshot.dart`); a
schema-coverage guard test fails if a field is neither snapshotted nor on the
explicit **denylist** (`books.reminder_enabled` / `reminder_time` — reminders are
device-local and excluded; the user re-arms them on restore).

**Import is atomic + crash-safe** (`BackupService.importFromBytes`, C1 /
AC-BACKUP-CRASHSAFE):
1. **Validate** the manifest version — a **newer** `schemaVersion` is rejected with
   `BackupVersionException` **before any mutation**; a malformed manifest throws too.
2. **Extract** `books/*.fb2` into a sibling `books_import_tmp/`, **sanitizing each
   entry against zip-slip**.
3. **DB restore in ONE transaction** — wipe every table, generic-insert all snapshot
   rows, then **recompute** `pagesRead`/`currentPage`/`finishedAt` per book from the
   raw entry `endPage` sequence via **`ProgressEngine.recomputeBook`** (the file's
   derived values are *never trusted*). Rolls back on failure; tmp discarded.
4. **Last-step atomic `books/` dir swap** (old→`books_old/`, tmp→`books/`), guarded by
   a `.swap_pending` marker.
5. **Startup `reconcile()`** completes a swap interrupted in the crash window, so the
   DB (already pointing at the new library) and the files end up consistent.

The full export→wipe→import round-trip (lossless + recomputed + files restored +
reminders absent) is proven headlessly by `test/e2e/fb2_golden_flow_test.dart` step 8.

---

## Out of scope

Backend / sync / auth · multi-device · **EPUB / PDF** formats (FB2 ships; EPUB is a
near-clone of the pure-Dart path, PDF would need a native raster path — TODO-F2) ·
footnote/table/verse **popups & rich layout** (they degrade legibly today — TODO-F1) ·
tags/genres · social · **backdated logging UI** (schema ready, needs a forward
cross-day `pagesRead` recompute) · **"merge" import** (only "replace" ships). **Web is
unsupported** — Drift's native SQLite needs `dart:ffi`, so the target is Android
(`flutter build apk`).

> **No longer out of scope:** **FB2 e-book reading** + a cover-card library shipped
> 2026-06-05 (the in-app reader now *drives* the reading metrics). Reading
> **habits**/goals and per-book **reminders** shipped 2026-06-04.

**Category hook (deferred feature):** nullable `Books.categoryId` /
`Habits.categoryId` columns + backup fields already landed (always `null`), and the
habit read-path takes an inert `categoryId` param. The category *feature* (a
`Categories` table + category-scoped habits) is **deferred** — it is now a pure
**additive** change with no schema/backup bump. Do not remove the unused columns.

All open/deferred work — including the migrated MVP items (backdated logging; "pages
left · ETA"; personal-best day) — is tracked in [`TODOS.md`](TODOS.md).

---

## Status

**FB2 Reader + Library shipped (2026-06-05).** **709 tests green** · `flutter analyze`
0 issues · `dart format` idempotent · `ProgressEngine` + `SyntheticPages` +
`ReadingTracker` + `Fb2Parser` + `Fb2Metadata` coverage 100% · **QA health score
97/100 → SHIP** (`plans/2026-06-05/qa-report.md`). 0 Critical/High/Medium findings;
two documented Low items (both no-action). The headless FB2 golden flow
(`fb2_golden_flow_test.dart`, TC-R9-E2E-001) exercises import→read→exit-commit→backup
round-trip end-to-end. The one device-gated item is the **AC-PERF p95-frame gate**
(`integration_test/reader_test.dart`, TC-R9-INT-001 — run on an emulator; CI has none),
exactly like the MVP's AC-NF6 deferral. Schema is at **v3** (migrations v1→v2→v3,
fixture-verified); backup is **v3** (zip-with-files, replaces JSON). Prior baselines:
Habits + Reminders 522 green / QA 97 (`plans/2026-06-04/`); MVP 301 green / QA 96
(`plans/2026-06-01/`). `flutter build apk --debug` is the canonical device build — see
the devops notes below.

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
