---
name: test-specs-goals-and-analytics
status: ready
created: 2026-06-15
parent: goals-and-analytics
---

# Test Specs — Reading Goals + Statistics Analytics Refactor

> Test-first contract for `plans/2026-06-15/goals-and-analytics.md`. Organized by
> the plan's stages (0→4). Every acceptance criterion (AC-G1..AC-G9, AC-NF) and
> every `TC-G-*` id named in the plan's AC table is specified below with
> **ID · title · Arrange · Act · Assert · file**. Tooling matches the repo:
> `flutter_test` + `bloc_test` + `mocktail`, in-memory Drift
> (`NativeDatabase.memory()` via `newTestDatabase()`), the frozen prior-version
> SQLite fixtures (`test/helpers/vN_schema.dart`), injected `clock` +
> `MidnightScheduler` seams (no wall-clock waits), pure unit tests for
> engines/date helpers, `pumpWidget`/`pumpApp` widget tests, and grep gates that
> read `lib/` source. FVM-pinned SDK (`fvm flutter test`).

## Conventions used by these specs
- **Schema is at v7 today → bumps to v8** in this plan. Every existing migration
  group currently asserts `expect(db.schemaVersion, 7)` and exercises `db.habitDao`
  + `HabitsCompanion`. After Stage 0 the live schema is **8** and `Habits` is gone;
  the rewrite items below enumerate exactly which assertions flip.
- **"Met" is the single rule** `GoalEngine.isMet(int targetPages, int dayTotal) =>
  dayTotal >= targetPages` in `lib/features/statistics/domain/goal_engine.dart`.
  It replaces `HabitEngine.isMet` (which took `(HabitType, int?, int)`); the goal
  rule is the old **count** branch only — pure, no `DateTime.now()`.
- **Injected clock everywhere**; "today" = the civil day of the injected anchor.
- All cubit states are `Equatable`; identical re-queries must not re-emit.
- Grep gates count **definitions** (typed signatures), never doc-mentions/calls,
  and path-assert the single home (mirror `ac_nf5_grep_test.dart` /
  `habit_engine_grep_test.dart`).

---

## Stage 0 — Schema v8 + Goals data layer + GoalEngine + DB-layer habit removal

Files under test: `core/database/tables.dart` (drop `Habits`, add `Goals`),
`app_database.dart`(+`.g`), `daos/goal_dao.dart`(+`.g`),
`features/statistics/domain/{goal.dart,goal_engine.dart}`,
`features/statistics/data/statistics_repository_impl.dart` (+ interface),
`core/backup/*` (unchanged — verify), and the migration/snapshot/backup test
rewrites.

### 0.1 GoalEngine — pure unit (AC-G3 · TC-G-ENGINE-001)

**File:** `test/features/statistics/domain/goal_engine_test.dart`

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-ENGINE-001a | met when dayTotal ≥ target (table-driven) | none (pure static) | `GoalEngine.isMet(target, dayTotal)` over a `(target, dayTotal, expected)` table: `(50,50,true) (50,51,true) (50,137,true) (1,1,true) (1,2,true)` | each call `== expected` |
| TC-G-ENGINE-001b | not met when dayTotal < target | none | `GoalEngine.isMet` over `(50,49,false) (50,0,false) (1,0,false) (100,99,false)` | each `== false` |
| TC-G-ENGINE-001c | boundary equality: dayTotal == target is met | none | `GoalEngine.isMet(50,50)` and `isMet(1,1)` | both `true` (the `>=`, not `>`) |
| TC-G-ENGINE-001d | property: isMet == (dayTotal >= target) over 300 random cases | `Random(20260615)`; `target ∈ [1,500]`, `dayTotal ∈ [0,1000]` | `GoalEngine.isMet(target, dayTotal)` | `== (dayTotal >= target)` for every draw (mirror `TC-HENG-ISMET-PROP-001`) |
| TC-G-ENGINE-001e | zero target degenerate guard | `target = 0` | `GoalEngine.isMet(0, 0)` / `isMet(0, 5)` | document chosen behaviour: `0 >= 0 == true`. (Validation forbids `< 1` at the repo/form layer — TC-G-GOAL-003 — so `0` never reaches the engine in production; this test pins the pure arithmetic so the form-layer guard is the only gate.) |

> Note: unlike `HabitEngine.isMet`, `GoalEngine.isMet` takes no `HabitType` and no
> nullable target — it is the single count rule. No "yesno"/null-target throw case
> carries over (that surface is deleted with Habits).

### 0.2 GoalEngine grep gate (AC-G3 / AC-NF · TC-G-GREP-001)

**File:** `test/features/statistics/domain/goal_engine_grep_test.dart`
(relocated home of the old `habit_engine_grep_test.dart`'s `isMet` gate; reads
`lib/` source like `ac_nf5_grep_test.dart`).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-GREP-001a | exactly ONE `isMet` definition in `lib/` | walk every non-`.g.dart` file under `lib/` | count matches of `RegExp(r'\bbool\s+isMet\s*\(')` | count `== 1` |
| TC-G-GREP-001b | the one `isMet` lives in `statistics/domain/goal_engine.dart` | as above, capturing the matching file path | normalize `\`→`/` | the single hit path `contains('features/statistics/domain/goal_engine.dart')` |
| TC-G-GREP-001c | `HabitEngine.isMet` is gone | walk `lib/` | search for `HabitEngine` token and for `features/habits/` files | no `HabitEngine` references remain; `Directory('lib/features/habits')` does not exist (cross-check with TC-G-NAV-001) |
| TC-G-GREP-001d | `goal_engine.dart` imports no Flutter/Drift | read `lib/features/statistics/domain/goal_engine.dart` | match `RegExp(r'''import\s+['\"]package:(flutter|drift)/''')` | `false` (pure Dart; auto-covered by the statistics/domain purity gate too) |
| TC-G-GREP-001e | no `DateTime.now()` inside `goal_engine.dart` | read the file | search `DateTime.now()` | not present |

### 0.3 GoalDao CRUD (AC-G2 · TC-G-GOAL-001..003)

**File:** `test/core/database/daos/goal_dao_test.dart`
(real in-memory Drift via `newTestDatabase()`; pattern from `habit_dao` usage).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-GOAL-001 | set the daily goal row creates one `Goals(period='daily')` row | fresh DB; `watchDailyGoal()`/`getDailyGoal()` returns null | `goalDao.setDailyGoal(targetPages: 50, now: DateTime(2026,6,15))` | exactly one row in `goals`; `period == 'daily'`; `targetPages == 50`; `createdAt`/`updatedAt` set |
| TC-G-GOAL-002 | update the daily goal upserts in place (UNIQUE period — no second row) | seed `setDailyGoal(50)` at t0 | `setDailyGoal(targetPages: 100, now: t1>t0)` | still **one** `goals` row; `targetPages == 100`; `period` still `'daily'`; `createdAt` preserved, `updatedAt == t1` (or document the upsert keeps createdAt). A raw duplicate `INSERT ... period='daily'` throws (UNIQUE index active) — assert via `expectLater(db.customInsert(...), throwsA(anything))` |
| TC-G-GOAL-003a | clear deletes the row → no goal | seed `setDailyGoal(50)` | `clearDailyGoal()` | `goals` row count `== 0`; `getDailyGoal()` returns null |
| TC-G-GOAL-003b | no row = no goal (idempotent clear) | fresh DB | `clearDailyGoal()` then `getDailyGoal()` | no throw; returns null; row count `0` |
| TC-G-GOAL-003c | reactive `watchDailyGoal()` emits null→set→cleared | listen to `goalDao.watchDailyGoal()` | set(50), then clear() | emits `[null?, GoalRow(target=50), null]` (initial null may be elided per Drift watch semantics — assert the set then clear transitions) |

> Validation (`targetPages >= 1`) is a **repo/form** rule, not a DB CHECK — see
> TC-G-REPO-003 and TC-G-SHEET-002. The DAO itself stores whatever it is given.

### 0.4 StatisticsRepository goal methods + per-day goal-met derivation (AC-G2 · folded into existing repo)

**File:** `test/features/statistics/data/statistics_repository_goal_test.dart`
(real in-memory Drift; reuses `db.bookDao`/`db.readingEntryDao` seeding like
`snapshot_test.dart`). The new interface methods live on the **existing**
`StatisticsRepository`: `watchDailyGoal()`, `setDailyGoal(int)`,
`clearDailyGoal()`, and a per-day goal-met derivation that reuses
`sumByDateInRange` + `zeroFillByDate`.

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-REPO-001 | `watchDailyGoal`/`setDailyGoal`/`clearDailyGoal` round-trip through the repo | real repo over in-memory DB | `setDailyGoal(50)`; read `watchDailyGoal().first`; `clearDailyGoal()`; read again | first read = goal(target 50); after clear = null |
| TC-G-REPO-002 | per-day **goal-met** derivation reuses `sumByDateInRange` + `zeroFillByDate` + `GoalEngine.isMet` | seed entries: 06-13=20, 06-14=60, 06-15=0 (no entry); set goal target=50 | call the new `goalMetByDate(range, anchor)` (or equivalent) for 06-13..06-15 | one flag per civil day in the range; met = `[06-13:false (20<50), 06-14:true (60>=50), 06-15:false (0<50)]`; **zero days included** (06-15 has no entry yet is present and false). Day count == `daysIn(range).length` |
| TC-G-REPO-003 | `setDailyGoal` validates `targetPages >= 1` | fresh repo | `setDailyGoal(0)` and `setDailyGoal(-3)` | each returns a `ValidationFailure`/throws (match the repo's `Result`/throw convention); **no** `goals` row written |
| TC-G-REPO-004 | no goal set → derivation yields no marks (all-null/false, but day axis still produced) | seed entries but **no** goal | derive goal-met for a range | returns a no-goal signal (e.g. empty/`null` met flags) while the per-day **page counts** are still available from `seriesForPeriod`; the calendar will render counts with no marks (Working assumption) |
| TC-G-REPO-005 | derivation is DST-safe over a spring-forward week | set goal target=1; seed one entry mid-week | derive over the US 2026-03-02..03-08 week | exactly 7 met-flags, one per civil day, no skipped/duplicated date (reuses `daysIn`) |

### 0.5 Migration v7 → v8 (AC-G1 · TC-G-MIG-001) — NEW fixture + group

**New fixture file:** `test/helpers/v7_schema.dart` (mirror `v6_schema.dart`):
frozen v7 DDL captured from `sqlite_master` (= the v8 statements **plus** the
`habits` table, **minus** the `goals` table), with `V7BookSeed`/`V7EntrySeed`/
`V7ReaderSettingsSeed`/**`V7HabitSeed`** seed classes, `buildV7DatabaseFile(...)`
that stamps `PRAGMA user_version = 7`, and `driftEpochSeconds`.

**New group** in `test/core/database/app_database_migration_test.dart`:
`group('migration v7 -> v8 (habits dropped + goals created / AC-G1)')`.

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-MIG-001a | v7 fixture upgrades to v8 (schemaVersion bumped) | `seedV7File()` **with ≥1 habit row** + 1 book + 1 entry + reader settings | open real `AppDatabase(NativeDatabase(file))`; force-open (`customSelect('SELECT 1')`) → runs `onUpgrade(7→8)` | `db.schemaVersion == 8`; `foreignKeysEnabled(db) == true` |
| TC-G-MIG-001b | `habits` table is DROPPED (absent from schema) | as above (seeded with habits) | introspect `sqlite_master` | `SELECT name FROM sqlite_master WHERE type='table' AND name='habits'` returns **no rows**; a raw `SELECT * FROM habits` throws (table gone) |
| TC-G-MIG-001c | `goals` table is created and EMPTY | as above | introspect + count | `goals` present in `sqlite_master`; `SELECT COUNT(*) FROM goals == 0` (migration creates, never seeds); a `GoalDao.setDailyGoal(50)` round-trips post-migration |
| TC-G-MIG-001d | Books / ReadingEntries byte-intact | seed book `Dune` (uuid `uuid-book-1`, offsets 3000/4200) + entry 06-14 endPage 40 pagesRead 40 | open at v8 | `book.title=='Dune'`, `uuid`, `confirmedOffset==3000`, `bookmarkOffset==4200`, `format` unchanged; entry `endPage==40`, `pagesRead==40` (never recomputed) |
| TC-G-MIG-001e | ReaderSettings / ReaderControls / Bookmarks / Highlights intact | seed a global + per-book reader_settings row + a controls row; (bookmarks/highlights left empty) | open at v8 | `readerSettingsDao.globalRow()` survives (themeMode/readingMargin/fontWeight/lineSpacing); `readerControlsDao.getRow()` survives; `bookmarks`/`highlights` tables still present + queryable |
| TC-G-MIG-001f | the drop is FK-safe + idempotent (debug-logged) | seed habits | open at v8 (drop emits `DROP TABLE IF EXISTS`) | open succeeds, no FK error; re-opening the same file again (already v8) is a no-op, no throw |
| TC-G-MIG-001g | fresh v8 onCreate: `goals` present + empty, `habits` absent | `newTestDatabase()` | introspect | `db.schemaVersion == 8`; `goals` exists + empty; `habits` does NOT exist; `GoalDao` reads back null |

#### Rewrite of existing v1→v7 migration groups (AC-G1 — the dominant hidden cost)

Same file `app_database_migration_test.dart`. Enumerate the exact assertion
flips (Eng S2/T1, R3 — ~10 sites / 6 groups):

1. **schemaVersion expectation: `7 → 8` everywhere.** Every `expect(db.schemaVersion, 7)`
   becomes `expect(db.schemaVersion, 8)`. Sites currently at lines (per the read):
   `109` (TC-HMIG-001), `184` (TC-HMIG-003), `304` (TC-R1-MIG-001), `484`
   (TC-R1-MIG-009), `578` (TC-MIG-V3V4-001), `734` (TC-A-MIG-001), `781`
   (fresh v5 onCreate), `870` (TC-C-MIG-001), `965` (fresh v6 onCreate),
   `1048`/`1051` & `1133` (TC-MIG-V6V7-001 / -005). Each upgrade now runs through
   the `from<8` step.
2. **Flip every "habits survives" assertion to "habits dropped".**
   - **TC-HMIG-001** (lines 138–155): the block that queries `db.habitDao.watchAllHabits()`,
     inserts a `HabitsCompanion.insert(...)` and asserts `habit.categoryId`/`targetPages`/
     `archivedAt`/`sortOrder` — **delete it** and replace with: `habits` table absent
     (via `sqlite_master`), `goals` present+empty. (The legacy v1→…→v8 path drops habits.)
   - **TC-HMIG-003** (line 194): `expect(await db.habitDao.watchAllHabits().first, isEmpty)`
     → remove; assert `goals` table empty + queryable instead.
   - **TC-R1-MIG-007** (lines 414–435): `seedV2File(habitCount: 1)` + the
     `db.habitDao.getAllHabits()` "habit intact" assertion → keep the book/entry
     "additive/non-destructive" assertions but **drop** the habit-survives assertion;
     add `habits` table absent at v8. (The seed may still create a v2 habit row in the
     fixture — that row is legitimately dropped on the way to v8.)
   - **TC-R1-MIG-009** (line 487): `expect(await db.habitDao.watchAllHabits().first, isEmpty)`
     → remove (fresh onCreate has no habits table).
   - **TC-A-MIG-001** (lines 755–757): `seedV4File(habits: [...])` + the
     `db.habitDao.getAllHabits()` "habit intact" assertion → drop the habit-survives
     assertion; the v4 habit row is dropped at v8. Keep book/entry/reader_settings/controls intact.
   - **TC-C-MIG-001** (lines 894–896) and **TC-MIG-V6V7-003** (lines 1103–1105):
     same flip — remove the `db.habitDao.getAllHabits()` "Read 50 pages a day" survives
     assertions; add `habits` absent at v8 (or simply stop asserting habit survival).
3. **Delete every `HabitsCompanion` round-trip** in this file (TC-HMIG-001 lines
   142–148). `HabitsCompanion` no longer exists after `Habits` leaves `tables.dart`,
   so any remaining reference is a compile error — that is the canary the rewrite is
   complete.
4. **`db.habitDao` getter removal**: every `db.habitDao.*` call in this file must be
   removed/replaced; `AppDatabase` no longer exposes `habitDao` after Stage 0.
5. The **fixture seed helpers** (`V2HabitSeed`/`V4HabitSeed`/`V5HabitSeed`/`V6HabitSeed`)
   may keep seeding habit rows into their **own prior-version** fixtures (those versions
   legitimately had a `habits` table) — the upgrade to v8 drops them. The new
   `v7_schema.dart` is the only one whose **post-upgrade** assertion is "dropped".

> Gate for Stage 0: `build_runner` compiles (no `Habits`/`HabitsCompanion`/`habitDao`
> references survive in `lib/` or this test file), `flutter analyze` 0, full suite green.

### 0.6 Backup (AC-G9 · TC-G-BACKUP-001..002) + snapshot guard update

**Snapshot test update file:** `test/core/backup/snapshot_test.dart` —
`seedEverything()` swaps the `db.habitDao.insertHabit(HabitsCompanion.insert(...))`
block for `db.statisticsRepository`/`GoalDao.setDailyGoal(50)` (seed one `goals`
row), and the "other tables present" assertion line `snap.rowsFor('habits')...`
→ `snap.rowsFor('goals').single['target_pages'] == 50` (column name per the
generated snake_case). The schema-coverage guard **TC-R8-SNAP-004** needs **no
logic edit** — it derives expected columns from the live schema, so dropping
`habits` and adding `goals` self-updates; the denylist assertion stays
`{'books.reminder_enabled','books.reminder_time'}`. **Assert** TC-R8-SNAP-004
still passes against the v8 schema (the `goals` columns are auto-covered, no new
denylist entry needed).

**Backup regression test file:**
`test/features/backup/data/backup_service_goals_test.dart` (mirror
`backup_service_v3_test.dart` setup: in-memory Drift + temp `books/` +
`BackupArchive.write`).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-BACKUP-001 | export→import round-trips a `goals` row (generic snapshot covers it) | seed a book with file + entries + `setDailyGoal(50)` | `zip = service.exportToBytes()`; wipe DB + files; `service.importFromBytes(zip)` | after import: exactly one `goals` row, `targetPages==50`, `period=='daily'`; book/entries restored + recomputed (existing v3 round-trip assertions still hold) |
| TC-G-BACKUP-002 | importing an OLD backup containing a populated `habits` table succeeds, rows silently dropped, live tables restored+recomputed (regression — no code) | hand-build a backup zip whose `backup.json` manifest is `formatVersion:3, schemaVersion:8` (≤ live) and whose `tables` map contains a populated `habits` array (e.g. 2 rows) **plus** valid `books`/`reading_entries` rows + their `.fb2` files | `service.importFromBytes(zip)` | **no throw**; the `habits` rows are silently ignored (no `habits` table exists to receive them — `backup_service.dart:283` iterates live tables only); `books`/`reading_entries` are restored and `pagesRead`/`currentPage`/`finishedAt` recomputed via `ProgressEngine.recomputeBook`; `goals` left empty (the old backup had none) |
| TC-G-BACKUP-002b | a backup tagged with a **newer** schemaVersion (99) is still rejected before mutation | manifest `schemaVersion:99` | `service.importFromBytes(zip)` | `throwsA(isA<BackupVersionException>())`; DB untouched (regression guard preserved — mirrors `TC-R8-SVC-003`) |

---

## Stage 1 — Remove Habits feature shell + test helpers + nav

Files: delete `lib/features/habits/**`; `app/router.dart`; `app/home_shell.dart`
(3→2 tabs, Stats→Tracking, retain tab-switch callback); `locator.dart`; delete
`test/features/habits/**`, `test/app/router_habits_test.dart`,
`test/e2e/habits_flow_test.dart`, `test/helpers/habit_fixtures.dart`; prune habit
refs from `test/helpers/{mock_di,mocks,db_harness}.dart`; update
`test/app/home_shell_test.dart`.

### 1.1 Navigation + removal (AC-G1 · TC-G-NAV-001)

**File:** `test/app/home_shell_test.dart` (rewrite of the existing file).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-NAV-001a | shell shows exactly **2** tabs: Books · Tracking | pump `HomeShell` over mock repos (drop `HabitRepository`/`HabitsCubit` registrations — Stage 1 prunes `mock_di`) | first frame + seed empty streams | `find.byType(NavigationBar)` has `destinations.length == 2`; `find.byKey(Key('tab_books'))` + `find.byKey(Key('tab_tracking'))` each `findsOneWidget`; **`find.byKey(Key('tab_habits'))` findsNothing**; **`find.byKey(Key('tab_stats'))` findsNothing** (renamed) |
| TC-G-NAV-001b | tab switch Books ↔ Tracking; Tracking shows the analytics body; Books FAB import unaffected | pump shell | tap `tab_tracking` then `tab_books` | `NavigationBar.selectedIndex` toggles `0`↔`1`; on Tracking the calendar/analytics body is hit-testable and `import_book_fab` is offstage; on Books the `import_book_fab` is hit-testable |
| TC-G-NAV-001c | headline today-total label survives the rename (unchanged) | pump shell; push `45` | pumpAndSettle | `find.byKey(Key('app_bar_today_total'))` present; `find.text('45')`; non-interactive (no `InkWell`/`GestureDetector` descendant) — AC-G8 untouched-headline guard |
| TC-G-NAV-001d | router declares no `/habit/*` route | read `lib/app/router.dart` (grep gate) | search route paths | no occurrence of `'/habit'` / `'/habit/:id'` / habit route names |
| TC-G-NAV-001e | no `features/habits/**` and no habit refs in `test/helpers/*` | filesystem + grep | walk `lib/features` and `test/helpers` | `Directory('lib/features/habits')` does not exist; `test/helpers/habit_fixtures.dart` absent; `mock_di.dart`/`mocks.dart`/`db_harness.dart` contain no `Habit`/`habit` token (mirror grep style) |
| TC-G-NAV-001f | `flutter analyze` 0 issues | n/a (gate, not a unit test) | `fvm flutter analyze` | 0 issues (asserted at the stage gate) |

### 1.2 Grep gate relocation verification (AC-NF)

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-GREP-RELOC | the `isMet` grep gate now lives in `test/features/statistics/...` and the old `habit_engine_grep_test.dart` is deleted | filesystem | check paths | `test/features/statistics/domain/goal_engine_grep_test.dart` exists; `test/features/habits/domain/habit_engine_grep_test.dart` absent |
| TC-G-NF5-UNCHANGED | `ac_nf5_grep_test.dart` needs no edit and still passes | run the existing test unchanged | run suite | `TC-R9-GREP-001`/`-002`/`-002b`/`-003`/`-004`/`-005` all green; note `TC-R9-GREP-004` lists `lib/features/habits/domain` in its `domainDirs` but already guards with `if (!dir.existsSync()) continue;` — so it passes with the dir gone (verify, **do not edit**) |

---

## Stage 2a — New Period/anchor model + pure fold helpers + their tests

Files: `core/utils/date_range.dart` (+ `monthGridDays(anchor)`, `weeksIn(span)`,
`monthsIn(span)` + folds; redefine `forPeriod` semantics);
`statistics_cubit.dart`+`state` (navigable `anchor` axis; bump `_generation` on
period AND prev/next; produce month-grid/week-rows/month-rows alongside the
still-present chart).

### 2a.1 DateRange fold helpers (AC-G4/G5/G6 · TC-DATE-FOLD-*)

**File:** `test/core/utils/date_range_test.dart` (extend the existing file — also
update the `forPeriod` group below for the new semantics, Eng #6).

New period semantics to pin (the core of the refactor):
- `Period.day` anchors a **calendar month** (`forPeriod(day, anchor)` = first..last
  day of the anchor's month).
- `Period.week` anchors a **3-month window of weeks** (the navigable span; weeks are
  Monday-aligned).
- `Period.month` anchors a **12-month window** (rolling year ending the anchor's month).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-FORPERIOD-DAY | `forPeriod(day, 2026-06-15)` = the whole month | anchor 06-15 | `DateRange.forPeriod(Period.day, anchor)` | `start == 2026-06-01`, `endInclusive == 2026-06-30` (replaces the old "rolling last 7 days" — **rewrite TC-DATE-DAY-001**) |
| TC-G-FORPERIOD-WEEK | `forPeriod(week, anchor)` = a 3-month window of full weeks | anchor 2026-06-15 | `forPeriod(Period.week, anchor)` | start = Monday on/before the window's first day; end = Sunday on/after the window's last day; span covers ~3 months ending the anchor's week (assert the documented window math) |
| TC-G-FORPERIOD-MONTH | `forPeriod(month, anchor)` = rolling 12 months ending the anchor's month | anchor 2026-06-15 | `forPeriod(Period.month, anchor)` | start = `2025-07-01`, end = `2026-06-30` (12 months inclusive, ending current) |
| TC-G-FOLD-GRID-001 | `monthGridDays(anchor)` covers the month + leading/trailing blanks, Mon-aligned | anchor in a month that **starts on Sunday** (e.g. 2026-03-01 is a Sunday) | `DateRange.monthGridDays(d(2026,3,15))` | returns a list where index 0 is the Monday of the grid's first week; the first real day (Mar 1, a Sunday) is preceded by **6 leading blanks** (max leading, Mon-first); every real civil day Mar 1..Mar 31 appears exactly once; trailing blanks pad to a whole number of 7-day rows |
| TC-G-FOLD-GRID-002 | every civil day of the month is in exactly one grid cell | anchor 2026-06-15 (June, 30 days, starts Monday) | `monthGridDays` | the non-blank cells == `daysIn(forPeriod(day, anchor))`; no day duplicated/missing; total cells % 7 == 0 |
| TC-G-FOLD-GRID-003 | leap-Feb produces 29 day cells | anchor 2024-02-10 | `monthGridDays` | 29 non-blank cells (Feb 1..29); blanks pad to full weeks |
| TC-G-FOLD-WEEKS-001 | `weeksIn(span)` partitions every civil day into exactly one week bucket; bucket totals sum to the period total | a per-day series for a 3-month window with known per-day pages | fold the series via `weeksIn` | each week bucket is 7 contiguous Mon..Sun civil days; `Σ(week totals) == Σ(all day pages)`; each day appears in exactly one bucket |
| TC-G-FOLD-WEEKS-DST-SPRING | a spring-forward week folds to exactly 7 unique days | window including US 2026-03-02..03-08 | `weeksIn` over the window | the transition week has 7 unique civil days, no skip/dup (reuses calendar stepping — would FAIL `Duration(days:1)`) |
| TC-G-FOLD-WEEKS-DST-FALL | a fall-back week folds to exactly 7 unique days | window including US 2026-10-26..11-01 | `weeksIn` | 7 unique civil days; repeated-hour date appears once |
| TC-G-FOLD-WEEKS-YEAR | a week spanning Dec→Jan stays one bucket | window including 2026-12-28..2027-01-03 | `weeksIn` | that Mon..Sun week is a single bucket crossing the year boundary (mirror existing `TC-DATE-WEEK-004`) |
| TC-G-FOLD-MONTHS-001 | `monthsIn(span)` produces 12 month buckets; totals sum to period total | a per-day series across a rolling 12-month window | fold via `monthsIn` | exactly 12 buckets, ascending, ending the anchor's month; `Σ(month totals) == Σ(all day pages)`; each day in exactly one month bucket |
| TC-G-FOLD-MONTHS-LEAP | a 12-month window including Feb of a leap year buckets all 29 days into that month | window ending 2024-03 (includes Feb 2024) | `monthsIn` | the Feb 2024 bucket sums all 29 days' pages |
| TC-G-FOLD-PROP | property: for random per-day series, week-fold-sum == month-fold-sum == flat-sum | `Random(seed)`; random pages over a window | fold both ways | both partitions sum to the same total; no day double-counted (mirror `TC-DATE-DAYS-PROP-001` style) |

**zero_fill update file:** `test/core/utils/zero_fill_test.dart` — the existing
tests use literal ranges, not `forPeriod`, so they are semantics-agnostic and pass
unchanged; **add** one test that `zeroFillByDate` over a full-month range (the new
Day semantics) yields one row per civil day of that month (e.g. June → 30 rows),
proving the calendar's per-cell page counts are continuous.

### 2a.2 StatisticsCubit two-axis (AC-G4/G5/G6 + AC-NF · TC-G-CUBIT-*)

**File:** `test/features/statistics/presentation/cubit/statistics_cubit_test.dart`
(extend/rewrite the existing file; mock `StatisticsRepository`, injected `clock`
anchored 2026-06-15, streak via test-owned `StreamController`). State gains a
navigable `anchor` and the folded views (`monthGrid`/`weekRows`/`monthRows`)
alongside the still-present chart series (Stage 2a keeps the old chart on screen).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-CUBIT-001 | initial Day view anchors the current month | clock 2026-06-15; stub repo for the June month | build cubit; streak tick | `state.period == Period.day`; `state.anchor` is in June 2026; the produced month-grid covers June; total = stubbed June total |
| TC-G-CUBIT-002 | `setPeriod(week)` re-queries the 3-month window AND bumps `_generation` | stub Day + Week | `setPeriod(Period.week)` | `state.period == Week`; week-rows produced; `repo.*ForPeriod(Week, anchor:...)` called; a stale Day result that resolves late is discarded (see -004) |
| TC-G-CUBIT-003 | `setPeriod(month)` produces 12 month-rows | stub Month | `setPeriod(Period.month)` | `state.period == Month`; 12 month buckets ending June 2026 |
| TC-G-CUBIT-004 | `prev()`/`next()` move the anchor and re-query; `_generation` bumps on prev/next too | stub two anchors (June, May) | `prev()` then read | `state.anchor` moves to the previous month/window; a re-query for the new anchor fires; a slow in-flight result for the old anchor that resolves after `prev()` is **discarded** (assert via delayed stub + verify the final state reflects the new anchor) — Eng A3/D2 |
| TC-G-CUBIT-005 | rapid nav discards ALL stale folds (generation guard) | stub anchors A,B,C with controllable completers; `prev()` x3 fast | fire completers out of order | only the latest generation's fold reaches `state`; intermediate stale results never emitted (mirror the `_generation` discipline in `_query`) |
| TC-G-CUBIT-006 | **next is clamped at the present** — no future window | clock 2026-06-15; period Day (June) | `next()` while already on the current month | `next()` is a no-op (or sets a `canGoNext == false` flag); `state.anchor` stays June; no future query fired (D-FUTURE) |
| TC-G-CUBIT-007 | can navigate back then forward up to (not past) present | start June; `prev()` to May; `next()` to June; `next()` again | observe | May→June works; the 2nd `next()` clamps at June (no July) |
| TC-G-CUBIT-008 | a write to a NON-current visible month still live-updates it | viewing May (via `prev()`); the reactive streak/data stream re-emits with new May totals | stream re-emits | the cubit re-queries for the **currently anchored** month (May), not "today's" month, and the May grid updates live — Eng T4 |
| TC-G-CUBIT-009 | streak preserved across period/anchor changes | streak stream at 3 | `setPeriod`/`prev`/`next` | `state.streak == 3` carried into each new snapshot (folded like today) |
| TC-G-CUBIT-010 | per-book breakdown preserved | stub breakdown `[Dune:35, Sapiens:10]` | initial + period switch | `state.breakdown` sorted desc, present in every view (chart removal does not remove breakdown — AC-G7) |
| TC-G-CUBIT-011 | identical re-query does not re-emit (Equatable) | same stubbed data; two identical streak ticks | tick twice | exactly ONE `StatisticsLoaded` emission (mirror the existing de-dup test) |
| TC-G-CUBIT-012 | `setPeriod` to the SAME period is a no-op | initial Day | `setPeriod(Period.day)` | no extra query (mirror existing no-op test) |

> Stage 2a gate: suite green with the old chart still on screen (the new
> month-grid/week/month data is produced into state but not yet the sole UI).

---

## Stage 2b — Swap the page to the 3 new views; delete the old chart

New widgets: `month_calendar_view.dart`, `weekly_totals_view.dart`,
`monthly_totals_view.dart`, `period_navigator.dart`; remove `period_bar_chart.dart`
from the page (keep `per_book_breakdown.dart`); revisit per-view `isEmpty`.

### 2b.1 Month calendar view (AC-G4 · TC-G-CAL-001..005)

**File:** `test/features/statistics/presentation/widgets/month_calendar_view_test.dart`
(pattern lifted from `habit_history_grid_test.dart`: tri-state + Semantics +
weekday alignment, plus per-cell page counts; pumped via `pumpApp`).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-CAL-001 | weekday-aligned (Mon–Sun) full month grid | a June 2026 month-grid (30 days, June 1 = Monday) with per-day page counts | pump `MonthCalendarView(grid)` | 7 weekday header labels Mon..Sun in order; exactly 30 day cells; leading/trailing blanks are `SizedBox.shrink` (not cells); for a month starting Sunday (March 2026) assert 6 leading blanks |
| TC-G-CAL-002 | each day cell shows its page count | day cells with pages e.g. 06-14=60, 06-15=0 | pump | the `06-14` cell renders `60`; a `0`-page day still renders (e.g. shows `0` or a muted dash per the design spec) — **calendar always renders at zero** (D-EMPTY) |
| TC-G-CAL-003 | tri-state goal mark when a goal is set (✓ / today-neutral / ✗) | grid with a goal target=50: 06-13 met=false (past-miss), 06-14 met=true, 06-15 = today not-yet-met | pump with `ensureSemantics()` | 06-14 shows `Icons.check`; 06-13 shows `Icons.close`; **06-15 (today) is neutral — never `Icons.close`** (the lifted "today never ✗" rule, D-GOAL-MET) |
| TC-G-CAL-003b | with NO goal set, day cells show counts and **no marks** | grid with no goal | pump | no `Icons.check`/`Icons.close` anywhere; page counts still rendered (Working assumption) |
| TC-G-CAL-004 | per-cell Semantics labels (a11y, lifted from the grid) | grid with goal; 06-14 met, 06-13 miss, 06-15 today-not-yet | pump with `ensureSemantics()` | `find.bySemanticsLabel` matches `'2026-06-14: 60 pages, met'` / `'2026-06-13: ... not met'` / `'2026-06-15: today, not yet'` (exact strings per design spec; the page count is part of the label) |
| TC-G-CAL-004b | cells are read-only (no tap target) | any grid | pump | no `InkWell`/`GestureDetector` inside a day cell (auto-derived, like the old grid) |
| TC-G-CAL-005a | header shows the month + month total | June grid, total 120 | pump | header text contains `June 2026` (or the localized month) and `120` (the month total) |
| TC-G-CAL-005b | **next clamped at current month** in the navigator | view current month (June 2026) | inspect `PeriodNavigator` | the "next" control is disabled/absent; "prev" enabled (D-FUTURE) — see TC-G-NAVW-001 |
| TC-G-CAL-005c | builds under dark theme without exception | dark brightness | pump | `tester.takeException() == null` (mirror `TC-HWID-THEME-001`) |

### 2b.2 Weekly totals view (AC-G5 · TC-G-WEEK-001..002)

**File:** `test/features/statistics/presentation/widgets/weekly_totals_view_test.dart`

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-WEEK-001 | each week row shows its date span + total pages | a 3-month window folded into ~13 week rows with known totals | pump `WeeklyTotalsView(weekRows)` | one row per week; each row renders its Mon..Sun span (e.g. `Jun 1 – Jun 7`) and the week's total pages; rows in chronological order |
| TC-G-WEEK-001b | a zero-page week still renders a row (span + 0) | window with one empty week | pump | the empty week row is present, total `0` (no gaps in the week axis) |
| TC-G-WEEK-002 | next clamped at present; per-window navigation | window ending the current week | inspect navigator | "next" disabled at the present window; "prev" pages back a 3-month window; never loads full history (window-scoped — the cubit only queries the window range) |

### 2b.3 Monthly totals view (AC-G6 · TC-G-MONTH-001..002)

**File:** `test/features/statistics/presentation/widgets/monthly_totals_view_test.dart`

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-MONTH-001 | 12 month rows, each showing its total | 12 month buckets ending June 2026 with totals | pump `MonthlyTotalsView(monthRows)` | exactly 12 rows, ascending Jul 2025 → Jun 2026; each shows the month label + total; a zero-total month still renders |
| TC-G-MONTH-002 | rolling 12 months ending the current month; next clamped | view the current 12-month window | inspect navigator | the window ends at the anchor's month; "next" disabled at present (D-FUTURE) |

### 2b.4 Period navigator widget (AC-G4/G5/G6 clamp · TC-G-NAVW-001)

**File:** `test/features/statistics/presentation/widgets/period_navigator_test.dart`

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-NAVW-001a | prev/next callbacks fire and label renders | navigator with `label='June 2026'`, `canGoNext=true` | tap prev / tap next | `onPrev`/`onNext` invoked once each; label shown |
| TC-G-NAVW-001b | next disabled when at present (`canGoNext=false`) | `canGoNext=false` | tap next | next control is disabled (no callback); prev still works (D-FUTURE) |

### 2b.5 Chart removed; breakdown retained (AC-G7 · TC-G-CHART-001)

**File:** `test/features/statistics/presentation/pages/statistics_page_test.dart`
(replaces the old chart-bearing stats page tests in one commit) **+** a grep gate.

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-CHART-001a | `PeriodBarChart` removed from the page (widget) | pump the Tracking page over a mock cubit in Day view | pumpAndSettle | `find.byType(PeriodBarChart)` findsNothing; the `MonthCalendarView` is shown for Day |
| TC-G-CHART-001b | per-book breakdown still present | breakdown `[Dune:35, Sapiens:10]` | pump | `find.byType(PerBookBreakdown)` (or its keyed equivalent) findsOneWidget; renders both titles |
| TC-G-CHART-001c | grep gate: no `PeriodBarChart` reference remains in the stats page source | read `lib/features/statistics/presentation/pages/*` | search `PeriodBarChart` | not referenced by the page (the widget file may be deleted entirely — assert it is not imported by the page) |
| TC-G-CHART-001d | per-view `isEmpty` revisited (D-EMPTY) | Day view with no reading (all-zero month) | pump | the Day view renders the **all-zero calendar**, NOT `EmptyState.stats()`; Week/Month (or per-book) MAY still show an empty hint — assert the Day branch never short-circuits to the empty placeholder |

---

## Stage 3 — Goal setup UI + calendar marks

Files: `goal_cubit.dart`(+state), `widgets/goal_edit_sheet.dart`, goal entry point
on the Tracking tab; wire goal-met into `month_calendar_view` day cells.

### 3.1 GoalCubit (AC-G2 · TC-G-GOALCUBIT-*)

**File:** `test/features/statistics/presentation/cubit/goal_cubit_test.dart`
(bloc_test + mocktail; mock the goal methods on `StatisticsRepository`).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-GOALCUBIT-001 | watches the daily goal; emits loaded(null) then loaded(goal) | `watchDailyGoal` stream emits null then goal(50) | build cubit | states: `GoalLoaded(null)` → `GoalLoaded(target:50)` |
| TC-G-GOALCUBIT-002 | `setGoal(50)` calls the repo and reflects success | stub `setDailyGoal` ok | `setGoal(50)` | `repo.setDailyGoal(50)` called once; stream re-emit drives `GoalLoaded(50)` |
| TC-G-GOALCUBIT-003 | `setGoal(0)`/`setGoal(-1)` surfaces a validation failure, no write | stub `setDailyGoal` returns `ValidationFailure` for `<1` | `setGoal(0)` | a `GoalError`/validation state emitted; `repo.setDailyGoal` either not called or returns failure (match repo contract); no `GoalLoaded` with target 0 |
| TC-G-GOALCUBIT-004 | `clearGoal()` clears and re-emits no-goal | seed goal(50) | `clearGoal()` | `repo.clearDailyGoal()` called; `GoalLoaded(null)` |

### 3.2 Goal edit sheet (AC-G2 · TC-G-SHEET-*)

**File:** `test/features/statistics/presentation/widgets/goal_edit_sheet_test.dart`

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-SHEET-001 | enter a valid target and save | pump the sheet over a mock GoalCubit | type `50`, tap Save | `cubit.setGoal(50)` invoked; sheet dismisses |
| TC-G-SHEET-002 | target < 1 is rejected with an inline error, Save blocked | pump | type `0`, tap Save | a validation message shown; `cubit.setGoal` NOT called (form-level guard, mirror `Habit.isValidShape`) |
| TC-G-SHEET-003 | empty/non-numeric input handled | pump | type `''` / `abc` | Save disabled or inline error; no crash |
| TC-G-SHEET-004 | a "Clear goal" control invokes clear | pump with an existing goal(50) | tap Clear (confirm if `confirmDestructive`) | `cubit.clearGoal()` invoked |
| TC-G-SHEET-005 | tokens-only styling, builds in dark theme | pump dark | n/a | `takeException() == null` (no raw color/size literals — AC-NF, verified by inspection + theme build) |

### 3.3 Calendar marks appear/disappear with goal (AC-G4/G2 · TC-G-MARK-*)

**File:** integration in `test/features/statistics/presentation/widgets/month_calendar_view_test.dart`
(extends 2b.1) — marks are driven by whether a goal is present in state.

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-MARK-001 | setting a goal makes tri-state marks appear | pump calendar with no goal (no marks); rebuild with goal=50 + per-day met flags | rebuild | marks (`Icons.check`/`Icons.close`/neutral-today) now present; counts unchanged |
| TC-G-MARK-002 | clearing the goal removes all marks | pump calendar with goal+marks; rebuild with goal=null | rebuild | no `Icons.check`/`Icons.close`; counts still shown |

### 3.4 Midnight rollover re-anchors marks/streak (AC-G8 · TC-G-ROLL-001)

**File:** `test/features/statistics/presentation/cubit/statistics_cubit_rollover_test.dart`
(or extend the cubit test) — uses the **shared `MidnightScheduler` seam** exactly
like `today_total_cubit_test.dart`'s `FakeMidnightTimer` (no new `Timer`).

| ID | Title | Arrange | Act | Assert |
|----|-------|---------|-----|--------|
| TC-G-ROLL-001a | foreground midnight re-anchors "today" via the shared scheduler | clock 2026-06-15 23:59; viewing the June grid (today=06-15 neutral); inject `FakeMidnightTimer` | advance clock to 06-16 00:00:30; `fire()` the armed timer | the cubit re-derives "today" = 06-16; the 06-15 cell can now resolve met/miss (it is no longer "today"); a NEW timer armed for the next midnight (06-17); old timer cancelled |
| TC-G-ROLL-001b | resume after backgrounding past midnight re-anchors | clock advances past midnight while backgrounded | `didChangeAppLifecycleState(resumed)` | re-derive for the new civil day; streak re-evaluated over met-days; no stacked subscriptions/timers (mirror `TC-BLOC-TODAY-005`) |
| TC-G-ROLL-001c | **no new Timer type** — uses the injected `MidnightScheduler` | grep/inspection | n/a | the cubit takes a `MidnightScheduler`/`scheduler` parameter (injectable) and does not call `Timer(...)` directly (mirror the `today_total_cubit` arming) |

### 3.5 Optional / non-blocking (NOT AC-blocking — cut-first)

**File:** `test/features/statistics/presentation/widgets/goal_streak_chip_test.dart`
and nudge tests. **Marked NON-BLOCKING** — if the optional extras ship in Stage 3,
add these; if cut, omit with no AC impact.

| ID | Title (NON-BLOCKING) | Assert |
|----|-------|--------|
| TC-G-OPT-STREAK | goal-streak chip reuses `ProgressEngine.currentStreak` over **met-days** (not entry-days) | chip shows the consecutive met-day count; grep: no new `currentStreak` definition (reuse only) |
| TC-G-OPT-NUDGE | "X pages to go today" nudge routes to the **Books** tab via the retained tab-switch callback (D-NUDGE) | tapping the nudge invokes the tab-switch callback to Books; nudge hidden once today's goal is met |

---

## Stage 4 — e2e + docs

Replace `habits_flow` e2e with a goals/tracking flow.

### 4.1 Goals / tracking golden flow (AC-G1..G9 integration · TC-G-E2E-001)

**File:** `test/e2e/goals_flow_test.dart` (replaces
`test/e2e/habits_flow_test.dart`; drives the **real** DI graph
`registerDatabaseDependencies` over a real in-memory Drift DB + real cubits/repos,
awaiting cubit STREAMS — same `test()`-not-`testWidgets()` rationale documented in
the old habits flow; `NoopReminderScheduler` + `noopMidnightScheduler`).

| ID | Title | Arrange | Act (the script) | Assert |
|----|-------|---------|------------------|--------|
| TC-G-E2E-001 | set goal → log reading → calendar tri-state mark → clear goal → marks gone; headline unaffected throughout | real DB; real `StatisticsRepository`/`StatisticsCubit`/`GoalCubit`; import one FB2 book (Dune) via the real import path | (1) set daily goal target 50 → calendar for today shows **neutral** today cell, no past marks; headline "pages today" == 0. (2) log 30 pages today (< 50) → today cell **neutral** (never ✗), goal-met(today)=false; headline == 30. (3) log +25 (55 ≥ 50) → today cell flips **✓** live; headline == 55. (4) `prev()` to a past month with a met day → that cell shows ✓; a past below-target day shows ✗. (5) clear goal → ALL marks gone, page counts remain; headline still == 55 (reading data untouched). | each step's assertion holds; the headline today-total tracks only reading (AC-G8 untouched), marks driven only by the goal's presence + `GoalEngine.isMet`; relaunch (export→fresh on-disk DB→import→reopen) preserves the goal row + derived marks (regression of TC-G-BACKUP-001) |

### 4.2 Docs (non-test gate)
Update `CLAUDE.md`, `docs/`, `TODOS.md` — verified by review, not a test case.

---

## Traceability Matrix

| AC | TC-G ids | Test file(s) |
|----|----------|--------------|
| AC-G1 (habits removed + table dropped + groups updated) | TC-G-MIG-001(a–g), v1→v7 group rewrite, TC-G-NAV-001(a–f), TC-G-GREP-RELOC, TC-G-NF5-UNCHANGED | `test/core/database/app_database_migration_test.dart`, `test/helpers/v7_schema.dart`, `test/app/home_shell_test.dart`, `test/core/progress/ac_nf5_grep_test.dart` (verify-only) |
| AC-G2 (single daily goal set/edit/clear; `targetPages≥1`; storage extensible) | TC-G-GOAL-001..003, TC-G-REPO-001/003/004, TC-G-GOALCUBIT-001..004, TC-G-SHEET-001..005 | `test/core/database/daos/goal_dao_test.dart`, `test/features/statistics/data/statistics_repository_goal_test.dart`, `test/features/statistics/presentation/cubit/goal_cubit_test.dart`, `test/features/statistics/presentation/widgets/goal_edit_sheet_test.dart` |
| AC-G3 (`GoalEngine.isMet` single + pure + path-asserted) | TC-G-ENGINE-001(a–e), TC-G-GREP-001(a–e) | `test/features/statistics/domain/goal_engine_test.dart`, `test/features/statistics/domain/goal_engine_grep_test.dart` |
| AC-G4 (Day = full month calendar, tri-state + Semantics, always renders, next clamped) | TC-G-FORPERIOD-DAY, TC-G-FOLD-GRID-001..003, TC-G-CAL-001..005, TC-G-MARK-001/002 | `test/core/utils/date_range_test.dart`, `test/features/statistics/presentation/widgets/month_calendar_view_test.dart` |
| AC-G5 (Week = ~3 months of weeks, spans+totals, next clamped, per-window) | TC-G-FORPERIOD-WEEK, TC-G-FOLD-WEEKS-001/DST-SPRING/DST-FALL/YEAR, TC-G-WEEK-001/002, TC-G-NAVW-001 | `test/core/utils/date_range_test.dart`, `test/features/statistics/presentation/widgets/weekly_totals_view_test.dart`, `.../period_navigator_test.dart` |
| AC-G6 (Month = 12 months, totals, rolling, next clamped) | TC-G-FORPERIOD-MONTH, TC-G-FOLD-MONTHS-001/LEAP, TC-G-MONTH-001/002 | `test/core/utils/date_range_test.dart`, `test/features/statistics/presentation/widgets/monthly_totals_view_test.dart` |
| AC-G7 (`PeriodBarChart` removed; breakdown retained) | TC-G-CHART-001(a–d) | `test/features/statistics/presentation/pages/statistics_page_test.dart` |
| AC-G8 (headline + midnight rollover unchanged; marks/streak re-anchor via shared `MidnightScheduler`) | TC-G-NAV-001c, TC-G-ROLL-001(a–c), TC-G-CUBIT-008/009 | `test/app/home_shell_test.dart`, `test/features/statistics/presentation/cubit/statistics_cubit_rollover_test.dart`, `.../statistics_cubit_test.dart` |
| AC-G9 (backup round-trips `Goals`; old `habits` backup import succeeds, rows dropped; snapshot seed swap) | TC-G-BACKUP-001/002/002b, TC-R8-SNAP-004 (verify) + `seedEverything` swap | `test/features/backup/data/backup_service_goals_test.dart`, `test/core/backup/snapshot_test.dart` |
| AC-NF (analyze 0 · format idempotent · single-source invariants · no cross-feature imports · tokens-only · DST-safe · injected clock) | TC-G-GREP-001(a–e), TC-G-NF5-UNCHANGED, TC-G-CUBIT-005/006, TC-G-FOLD-* DST, TC-G-SHEET-005, full suite | `test/features/statistics/domain/goal_engine_grep_test.dart`, `test/core/progress/ac_nf5_grep_test.dart` (verify-only), `test/core/utils/date_range_test.dart`, suite-wide gates |

### Stage→AC coverage check
- **Stage 0:** AC-G1 (migration half), AC-G2 (data), AC-G3, AC-G9.
- **Stage 1:** AC-G1 (nav/removal half), AC-NF (grep relocation).
- **Stage 2a:** AC-G4/G5/G6 (folds + cubit), AC-NF (DST/generation guard).
- **Stage 2b:** AC-G4/G5/G6 (views), AC-G7.
- **Stage 3:** AC-G2 (UI), AC-G4 (marks), AC-G8 (rollover); optional non-blocking extras.
- **Stage 4:** end-to-end AC-G1..G9 integration.

Every TC-G-* id named in the plan's AC table is covered: **TC-G-MIG-001,
TC-G-NAV-001, TC-G-GOAL-001..003, TC-G-ENGINE-001, TC-G-GREP-001, TC-G-CAL-001..005,
TC-G-WEEK-001..002, TC-G-MONTH-001..002, TC-G-CHART-001, TC-G-ROLL-001,
TC-G-BACKUP-001..002**.
