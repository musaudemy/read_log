---
name: test-specs
status: spec
created: 2026-06-04
parent: habits-feature
type: test-specification
mode: test-first
author: testing-agent
---

# ReadLog — Habits + Per-Book Reminders — Test Specifications (Test-First / Contracts)

> **What this is:** the complete, implementation-ready **test contract** for the Habits + Reminders
> feature. These are SPECIFICATIONS (Given/When/Then + stable TC IDs + fixtures + mocking strategy +
> coverage targets) — **not** test code. Actual `.dart` test files are authored during `/implement`
> by `flutter-tester`, with the engine unit specs (§3) written **first** (TDD) before the engine, and
> DAO/bloc specs written before their owning code where the wave order allows (SP-H2 ∥ SP-H1 → … → SP-H6).
>
> **These TCs are the acceptance contract.** Implementing agents write code to make them pass. They do
> **not** weaken or delete a TC; if a TC looks wrong, escalate to the Architector, who decides whether to
> amend the ACH and re-run this spec.
>
> Companion to `plans/2026-06-01/test-specs.md` (the MVP contract) — same style, same harnesses, same
> determinism rules. This file covers **only the new surface**; the MVP TCs still hold.

---

## 0. Authoritative location & convention reconciliation

The sub-plan bodies contain superseded text; the **"Review-Driven Updates (2026-06-04 — authoritative)"**
sections + the parent's **"Resolved Decisions & Folded Fixes"** win. This spec targets those decisions.

| Concern | Authoritative decision (used by this spec) | Source |
|---|---|---|
| "Met" rule | single definition `HabitEngine.isMet(type, targetPages, dayTotalPages)` — yes/no `>0`, count `>= target` | SP-H2 RDU; ACH-04/NF2 |
| Current streak | **reuse** `ProgressEngine.currentStreak(metDates, today)` — `HabitEngine` does **not** redefine it; only adds `bestStreak` | SP-H2 RDU; ACH-NF2 |
| Count-streak input | `metDates = [day for (day, met) in history if met]` — **NEVER** `distinctEntryDates` | SP-H2 RDU A-1; ACH-13 |
| Today cell | tri-state: met=✓, today-not-yet-met=**neutral (never ✗)**, past-miss=✗; today cell + streak share the **same `met(today)` boolean** | SP-H2/H3 RDU A-2; ACH-14 |
| Clock | the **same injected `clock`** the `TodayTotalCubit` uses (registered in `locator.dart`); no hidden `DateTime.now()` | SP-H2 RDU E-5 |
| `HabitType` mapping | one `HabitType.fromStorage(String)` / `.toStorage()` on the domain enum; reused by repo mapper **and** backup DTO | SP-H1/H5 RDU Q-4 |
| `HH:mm` validator | one validator in `core/utils`, reused by reminder form **and** backup reader | SP-H4/H5 RDU Q-3 |
| Zero-fill skeleton | `sumByDateInRange → byDate map → daysIn zero-fill` extracted to a `core/utils` helper, reused by `HabitRepositoryImpl.watchHistory` **and** `StatisticsRepositoryImpl.seriesForPeriod` | SP-H2 RDU Q-2 |
| Category hook | nullable `Books.categoryId` + `Habits.categoryId` (always null this iteration); optional always-null `int? categoryId` param on the repo read-path; null backup fields | parent Resolved Decisions; SP-H1/H2/H5 RDU |
| Schedule mode | `AndroidScheduleMode.inexactAllowWhileIdle` (no exact-alarm permission); copy "around HH:mm" | SP-H4 RDU A-5.1 |
| Scheduler init | own try/catch, **after `runApp`**, **never** inside the `DatabaseOpenException` recovery path | SP-H4 RDU A-6; ACH-16 |
| Backup envelope | `kBackupSchemaVersion 1 → 2`; reads v1 (habits=[], reminders off); rejects `> 2` only | SP-H5; ACH-10 |
| Migration fixture | hand-rolled v1 DDL via `customStatement` (no `SchemaVerifier` infra yet); seed → open v2 → assert intact | SP-H1 RDU A-4; ACH-18 |
| Errors | `HabitFormCubit` returns `Result<T>` + the existing `ValidationFailure` (no bespoke strings) | SP-H3 RDU Q-3 |
| Single subscription | `HabitsCubit` subscribes **once** to the per-day-totals stream for the list window, applies each habit's `isMet` in-memory | SP-H3 RDU P-1 |
| Test runner cmd | per SP-H6 ACs the project uses **`fvm flutter test` / `fvm flutter analyze`** | SP-H6 |
| Headless E2E | drive real cubits/repos over **real in-memory Drift** in a plain `test()` awaiting **streams** — the `golden_flow_test.dart` technique (do **not** mount `ReadLogApp` in `testWidgets` — it hangs) | `test/e2e/golden_flow_test.dart` header |

If `HabitEngine` lands at a path other than `lib/features/habits/domain/habit_engine.dart`, the
coverage-target paths in §1.4/§13 follow the file, but the single-definition + no-Flutter/Drift-import
contracts (ACH-NF2/NF3, SP-H2 AC-4) are non-negotiable.

---

## 1. Test Strategy & Pyramid

### 1.1 Layer → test type → tool

```
              /\
             /  \    test/e2e/habits_golden_flow_test.dart  → 1 headless habit E2E
            /----\                                            (runAsync-style, real in-memory Drift)
           /      \   Reminders (ReminderScheduler)          → mocked FlutterLocalNotificationsPlugin
          /--------\
         /  Widget   \  HabitTile · HabitHistoryGrid · form · tab nav · reminder switch (flutter_test)
        /------------\
       /   Bloc       \  HabitsCubit · HabitFormCubit · HabitDetailCubit · reminder-toggle (bloc_test + mocktail)
      /----------------\
     / Migration v1→v2  \  hand-rolled v1 DDL fixture → open v2 (NativeDatabase.memory / temp file)
    /--------------------\
   / DAO + repo (Drift)   \  HabitDao CRUD/archive · watchHistory zero-fill+live · count-streak from met-days
  /------------------------\
 /   Pure unit              \  HabitEngine.isMet + bestStreak  (≥90%, table-driven, injected clock)
----------------------------
+ Backup (model + service, in-memory Drift): v2 round-trip incl. grid+streak; v1 read; version reject.
```

| Layer | What | Tool | Mocking strategy |
|---|---|---|---|
| **Pure unit** | `HabitEngine.isMet`, `HabitEngine.bestStreak` | `flutter_test` (`test`) | none — pure; deterministic dates |
| **DAO / repo** | `HabitDao` CRUD/archive/sortOrder; `HabitRepositoryImpl.watchHistory` / streak | `flutter_test` + **in-memory Drift** | **no mocks** — real DB (reuse `newTestDatabase()`); inject fixed `clock` |
| **Migration** | v1→v2 onUpgrade | `flutter_test` + real Drift (memory or temp file) | none — hand-rolled v1 DDL via `customStatement` |
| **Bloc** | `HabitsCubit`, `HabitFormCubit`, `HabitDetailCubit`, reminder-toggle cubit | `bloc_test` + `mocktail` | **mock repos + mock `ReminderScheduler`**; fake clock; controllable `StreamController` |
| **Reminders** | `ReminderScheduler` | `flutter_test` + `mocktail` | **mock `FlutterLocalNotificationsPlugin`** (+ Android-impl); assert args; no real notifications |
| **Widget** | `HabitTile`, `HabitHistoryGrid`, form fields, Habits tab, reminder switch | `flutter_test` + `pumpApp` | mock cubits or seed real cubits with fakes |
| **Backup** | `backup_model` (v2 DTOs) + `BackupService` | `flutter_test` + in-memory Drift | mock `ReminderScheduler` (assert `rescheduleAll`) |
| **E2E** | one habit golden flow | `flutter_test` (plain `test()`, real event loop) | **none** — real DI graph over real in-memory Drift; injected fixed clock; noop scheduler |

### 1.2 Mocking strategy (precise)

- **Cubit tests → mock repos + mock scheduler.** `class MockHabitRepository extends Mock implements HabitRepository {}`,
  `class MockReminderScheduler extends Mock implements ReminderScheduler {}`. Reactive sources are simulated
  with a `StreamController<…>.broadcast()` the test pushes into, so live-update and single-subscription
  behaviour is deterministic.
- **DAO/repo/migration/backup-service tests → real in-memory Drift.** Reuse `newTestDatabase()`
  (`AppDatabase.forTesting(NativeDatabase.memory())`) — fresh per test, `tearDown` closes. `PRAGMA
  foreign_keys = ON` asserted via the existing `foreignKeysEnabled(db)` helper.
- **`ReminderScheduler` tests → mock the plugin.** `class MockFlnPlugin extends Mock implements
  FlutterLocalNotificationsPlugin {}` (+ a mock `AndroidFlutterLocalNotificationsPlugin` for the
  permission call). Assert `zonedSchedule` / `cancel` / `getNotificationAppLaunchDetails` args with
  `verify`/`captureAny`. No real platform channel, no real timezone DB writes.
- **Clock injection:** every cubit/engine/repo that needs "today" takes the injected `DateTime
  Function()` clock (the one in `locator.dart`). Tests pass a fixed instant. **No test may depend on the
  wall clock.**
- **`registerFallbackValue`** in `setUpAll` for any custom types passed to `any()` (e.g. `Habit`,
  `HabitType`, `NotificationDetails`, `TZDateTime`, `BooksCompanion`).

### 1.3 Determinism rules (mandatory for every TC)

1. Fixed clock — anchor date for most specs: **`2026-06-15` (Monday), 09:00 local** unless a TC says
   otherwise. (A mid-month Monday keeps a 21-day grid inside one month and gives a clean weekday axis.)
2. No `DateTime.now()` / `DateTime.timestamp()` in production paths under test.
3. No real notifications, no real timezone-DB mutation, no real file I/O except the migration temp-file
   variant and any backup file round-trip (temp dir).
4. Streams driven by test-owned controllers; assert emissions, then `await controller.close()`.
5. Each test fully independent; fresh DB / fresh cubit / fresh mocks in `setUp`; `addTearDown(db.close)`.

### 1.4 Coverage targets (ACH-NF3/NF4)

| Target | Threshold | Enforced by |
|---|---|---|
| `lib/features/habits/domain/habit_engine.dart` | **≥ 90%** line | `fvm flutter test --coverage` + lcov gate |
| `HabitRepositoryImpl` read-paths (watchHistory / streak) | every public method covered (in-memory Drift) | review of TC list |
| `ReminderScheduler` | every public method covered (mocked plugin) | review |
| All 3 habit cubits + reminder-toggle path | every public transition via `bloc_test` | review |
| Key habit widgets (§9) | ≥ 1 render + ≥ 1 behaviour test each | review |
| Migration v1→v2 | the hand-rolled fixture test green (ACH-18) | SP-H1 AC-1 |
| Static | `fvm flutter analyze` **0 issues**; `dart format` idempotent | SP-H6 AC-4 |
| Anti-duplication | grep: exactly ONE `isMet`; `HabitEngine` has no `currentStreak`; `max(0,` still single | ACH-NF2 / TC-HENG-GREP-001 |

> Coverage is measured on `HabitEngine` specifically; we do **not** chase 100% on UI/glue.

### 1.5 Test file layout (mirrors `lib/`, extends the existing tree)

```
test/
  features/
    habits/
      domain/
        habit_engine_test.dart            # TC-HENG-*
        habit_engine_grep_test.dart       # TC-HENG-GREP-001 (anti-duplication, static)
        habit_test.dart                   # TC-HENG-MAP-* (HabitType.fromStorage/toStorage, entity)
      data/
        habit_dao_test.dart               # TC-HDAO-*
        habit_repository_impl_test.dart   # TC-HREPO-*
      presentation/cubit/
        habits_cubit_test.dart            # TC-HBLOC-LIST-*
        habit_form_cubit_test.dart        # TC-HBLOC-FORM-*
        habit_detail_cubit_test.dart      # TC-HBLOC-DETAIL-*
      presentation/widgets/
        habit_tile_test.dart              # TC-HWID-TILE-*
        habit_history_grid_test.dart      # TC-HWID-GRID-*
        habit_form_page_test.dart         # TC-HWID-FORM-*
    books/
      presentation/
        reminder_toggle_test.dart         # TC-HBLOC-REM-* (book reminder cubit/path)
  core/
    database/
      app_database_migration_test.dart    # TC-HMIG-* (v1→v2 fixture)
    notifications/
      reminder_scheduler_test.dart        # TC-REM-*
    backup/
      backup_model_habits_test.dart       # TC-HBAK-* (model v2 / v1 read / reject)
    utils/
      hhmm_validator_test.dart            # TC-REM-VAL-* (shared HH:mm validator)
  features/backup/data/
    backup_service_habits_test.dart       # TC-HBAK-SVC-* (service round-trip incl. grid+streak)
  app/
    home_shell_habits_test.dart           # TC-HWID-TAB-* (3rd tab nav)
    router_habits_test.dart               # TC-HWID-ROUTE-* (/habit routes)
  e2e/
    habits_golden_flow_test.dart          # TC-HINT-001 (headless habit E2E)
  helpers/
    db_harness.dart                       # REUSE (newTestDatabase, foreignKeysEnabled, seedBook)
    v1_schema.dart                        # NEW: the frozen v1 CREATE TABLE DDL strings (fixture)
    mock_scheduler.dart                   # NEW: MockReminderScheduler + MockFlnPlugin + fallbacks
    habit_fixtures.dart                   # NEW: canonical Habit + reading-entry seed helpers
    noop_scheduler.dart                   # REUSE (inert midnight scheduler for E2E)
```

### 1.6 Canonical fixtures (realistic data — no `foo`/`bar`)

Defined once in `test/helpers/habit_fixtures.dart`:

```
habitReadToday   : name "Read every day",        type yesno,  targetPages null
habitFiftyADay   : name "Read 50 pages a day",   type count,  targetPages 50
habitTwentyADay  : name "Read 20 pages a day",   type count,  targetPages 20
habitOneADay     : name "Read 1 page a day",     type count,  targetPages 1     // ≡ read-today
bookDune         : "Dune" / Frank Herbert / total 412 / start 0
bookSapiens      : "Sapiens" / Yuval Noah Harari / total 443 / start 0
ANCHOR_TODAY     : 2026-06-15 (Monday) 09:00      // default injected "today"
REMINDER_TIME    : "20:30"                          // a realistic evening reminder
```

`seedReading(dao, bookId, isoDate, endPage, pagesRead)` writes one entry via the real
`ReadingEntryDao.upsertForDay`. The E2E uses the parent-mandated count target **50** verbatim (§10).

---

## 2. Traceability Matrix (every ACH → ≥1 TC) — no orphans

| ACH | Criterion (short) | Primary TC(s) | Layer(s) |
|----|---|---|---|
| **ACH-01** | Create habit: name + type; count target ≥1 | TC-HBLOC-FORM-001..006, TC-HDAO-001, TC-HWID-FORM-001/002 | bloc, dao, widget |
| **ACH-02** | Edit / delete / **archive** (archive keeps history, hides) | TC-HDAO-004/005/006, TC-HBLOC-FORM-010/011, TC-HREPO-040/041, TC-HWID-TILE-005 | dao, bloc, repo, widget |
| **ACH-03** | Habits tab lists habits w/ recent ✓/✗ + current streak | TC-HBLOC-LIST-001..004, TC-HWID-TILE-001/002, TC-HWID-TAB-001 | bloc, widget |
| **ACH-04** | "Met" from day **total** (yes/no >0; count ≥ target) | TC-HENG-ISMET-001..009, TC-HREPO-010/011 | unit, repo |
| **ACH-05** | Detail: expandable ~3-week grid + current & best streak | TC-HBLOC-DETAIL-001..004, TC-HWID-GRID-001..003 | bloc, widget |
| **ACH-06** | Multiple books both count toward the daily total | TC-HREPO-020, TC-HINT-001(step f) | repo, e2e |
| **ACH-07** | Per-book reminder schedules a notification; tap → `/book/:id` | TC-REM-001..004, TC-HBLOC-REM-001, TC-HWID-REM-001 | unit, bloc, widget |
| **ACH-08** | Reminders persist across reboot (reschedule on boot + app start) | TC-REM-010 (rescheduleAll), TC-REM-011 (enabled-only), TC-HBAK-SVC-004 | unit |
| **ACH-09** | Permission requested; denial degrades, no crash | TC-REM-020/021, TC-HBLOC-REM-002/003 | unit, bloc |
| **ACH-10** | Backup incl. habits + reminders; round-trip lossless; **v1 files import** | TC-HBAK-001..006, TC-HBAK-SVC-001..004 | unit, svc |
| **ACH-11** | Migration v1→v2 preserves existing books & entries | **TC-HMIG-001** (+ -002/-003) | migration |
| **ACH-12** | Logging pages updates a habit's ✓/✗ + streak **live** | TC-HREPO-030 (live), TC-HBLOC-LIST-005, TC-HINT-001(steps c/e) | repo, bloc, e2e |
| **ACH-13** | **Count-streak from met-days** (read < target → grid ✗ & streak 0) | **TC-HREPO-013** (+ unit TC-HENG-BEST-*) | repo, unit |
| **ACH-14** | Today cell never ✗ before the day passes; streak counts prior run | **TC-HREPO-014**, TC-HENG-ISMET-009, TC-HWID-GRID-002 | repo, unit, widget |
| **ACH-15** | Cold-start notification opens the book | TC-REM-030 (warm handler), **TC-REM-031** (cold launch-details) + **device checklist §11.4** | unit, manual |
| **ACH-16** | Scheduler-init failure never triggers the DB-recovery screen | **TC-REM-040** (init isolation), TC-REM-041 (dispose on reset) | unit |
| **ACH-17** | Backup round-trip preserves habit **grid+streak** & reads v1 | **TC-HBAK-SVC-002** (grid+streak), TC-HBAK-005 (v1 read) | svc, unit |
| **ACH-18** | Migration v1→v2 **fixture** proves data preserved | **TC-HMIG-001** | migration |
| **ACH-NF1** | Clean uHabits-style M3 UI; light/dark; tokens-only | TC-HWID-THEME-001, TC-HWID-GRID-003 (a11y), §11.1 manual | widget, manual |
| **ACH-NF2** | Streak reuses `ProgressEngine.currentStreak`; "met" once | **TC-HENG-GREP-001**, TC-HREPO-013 | static, repo |
| **ACH-NF3** | Injected clock; engine ≥90%; repo/cubit/widget; reminder mocked | §1.4 gate + whole suite | meta |
| **ACH-NF4** | analyze 0; suite green; `dart format` idempotent | TC-HNF-001/002 + suite | static |

**SP-level AC cross-check:** SP-H1 AC1↔TC-HMIG-001; AC2↔TC-HDAO-*; AC3↔TC-HNF-DI-001; AC4↔TC-HNF-001.
SP-H2 AC1↔TC-HENG-ISMET-*; AC2↔TC-HENG-GREP-001+TC-HENG-BEST-*; AC3↔TC-HREPO-030; AC4↔TC-HENG-PURITY-001+§1.4.
SP-H3 AC1↔TC-HBLOC-FORM-*; AC2↔TC-HBLOC-LIST-*+TC-HWID-TILE-*; AC3↔TC-HBLOC-DETAIL-*+TC-HWID-GRID-*; AC4↔TC-HWID-TAB/ROUTE-*; AC5↔TC-HREPO-030+TC-HBLOC-LIST-005.
SP-H4 AC1↔TC-REM-001..004; AC2↔TC-REM-030/031; AC3↔TC-REM-010/011; AC4↔TC-REM-020/021+TC-HBLOC-REM-002/003; AC5↔TC-REM-005+TC-HBLOC-REM-004.
SP-H5 AC1↔TC-HBAK-002; AC2↔TC-HBAK-SVC-001/002; AC3↔TC-HBAK-005+TC-HBAK-SVC-003; AC4↔TC-HBAK-003/006+TC-HBAK-SVC-005; AC5↔TC-HBAK-SVC-004. **✔ none orphaned.**

---

## 3. Unit Specs — `HabitEngine` (HIGHEST PRIORITY, ≥90%, table-driven)

> File under test: `lib/features/habits/domain/habit_engine.dart`. **Pure, deterministic, table-driven.**
> Written FIRST (TDD) in Wave 1 before the engine implementation. No Flutter/Drift imports.

### 3.1 `isMet(HabitType type, int? targetPages, int dayTotalPages) → bool` — THE single "met" rule

Contract: yes/no → `dayTotalPages > 0`; count → `dayTotalPages >= targetPages` (target guaranteed ≥1 by
validation). This is the **only** definition of "met" (ACH-NF2).

| TC ID | Given (type, target, dayTotal) | Then | ACH |
|---|---|---|---|
| **TC-HENG-ISMET-001** | (yesno, null, 1) | **true** (read anything → met) | ACH-04 |
| **TC-HENG-ISMET-002** | (yesno, null, 0) | **false** (nothing read → not met) | ACH-04 |
| TC-HENG-ISMET-003 | (yesno, null, 137) | **true** (any positive total) | ACH-04 |
| **TC-HENG-ISMET-004** | (count, 50, 50) | **true** (exactly target → met) | ACH-04 |
| **TC-HENG-ISMET-005** | (count, 50, 49) | **false** (target−1 → not met) | ACH-04 |
| TC-HENG-ISMET-006 | (count, 50, 51) | **true** (over target) | ACH-04 |
| TC-HENG-ISMET-007 | (count, 50, 0) | **false** (no reading) | ACH-04 |
| **TC-HENG-ISMET-008** | (count, 1, 1) | **true** — target=1 behaves exactly like "read today" | ACH-04 |
| **TC-HENG-ISMET-009** | (count, 1, 0) | **false** (target=1 not met at 0; consistency with yes/no) | ACH-04/14 |
| TC-HENG-ISMET-PROP-001 | random count target T∈[1,500], dayTotal D∈[0,1000] (≥200 cases) | `isMet == (D >= T)` always | ACH-04 |

> Contract note for implementers: with `type == count`, `targetPages` is non-null (validation guarantees
> it). The engine MUST NOT silently treat a null target on a count habit as "always met" — if reachable,
> that is a programming error; document the precondition. (No TC exercises an illegal null-target count
> because the form/repo prevent it; see TC-HBLOC-FORM-003.)

### 3.2 `bestStreak(Iterable<DateTime> metDates) → int` — longest consecutive-day run (pure)

> Input is the **met-days** only (days where `isMet` was true), any order, civil-date granularity. `bestStreak`
> is the longest run of consecutive civil days. Independent of "today" (unlike `currentStreak`).

| TC ID | Given metDates | Then | ACH |
|---|---|---|---|
| **TC-HENG-BEST-001** | {} (empty) | **0** | ACH-05/13 |
| TC-HENG-BEST-002 | {06-10} (single) | **1** | ACH-05 |
| **TC-HENG-BEST-003** | {06-10, 06-11, 06-12} (all consecutive) | **3** | ACH-05 |
| **TC-HENG-BEST-004** | {06-08, 06-09, 06-12, 06-13, 06-14} (two runs 2 & 3) | **3** (longest run) | ACH-05 |
| TC-HENG-BEST-005 | {06-10, 06-12, 06-14} (all gaps) | **1** | ACH-05 |
| TC-HENG-BEST-006 | {06-12, 06-10, 06-11} (unsorted) | **3** (order-independent) | ACH-05 |
| TC-HENG-BEST-007 | {06-10, 06-10, 06-11} (duplicate day) | **2** (duplicates collapse, not double-counted) | ACH-05 |
| TC-HENG-BEST-008 | run spanning month boundary {05-30, 05-31, 06-01} | **3** (civil-date adjacency across month) | ACH-05 |
| TC-HENG-BEST-009 | run spanning a DST week (e.g. 2026-03-08 US, met every day Mon..Sun) | **7** (DST never breaks adjacency; uses civil day-number, not 24h) | ACH-05 |
| TC-HENG-BEST-PROP-001 | random consecutive run length k embedded in noise | returns **≥ k**; for a single clean run of length k → **k** | ACH-05 |

### 3.3 Anti-duplication (static / grep) — ACH-NF2

| TC ID | Check | How |
|---|---|---|
| **TC-HENG-GREP-001** | (a) `isMet(` defined **exactly once** in `lib/`; (b) `HabitEngine` does **not** define/override `currentStreak` (only `ProgressEngine` does); (c) `max(0,` still appears **exactly once** in `lib/` (the original `ProgressEngine.pagesReadForDay`) | read files / grep: `grep -rn "int isMet" lib/` → 1; `grep -rn "currentStreak" lib/features/habits/` → 0 definitions (calls allowed); `grep -rn "max(0," lib/` → 1 |
| **TC-HENG-PURITY-001** | `habit_engine.dart` (and `habit_day.dart`) have **no** `package:flutter` / `package:drift` imports | static assertion test (read file, assert no matching import line) |

### 3.4 `HabitType.fromStorage` / `.toStorage` (single mapping — Q-4)

| TC ID | Given | Then | ACH |
|---|---|---|---|
| TC-HENG-MAP-001 | `HabitType.fromStorage('yesno')` | `HabitType.yesno` | ACH-01 |
| TC-HENG-MAP-002 | `HabitType.fromStorage('count')` | `HabitType.count` | ACH-01 |
| TC-HENG-MAP-003 | `HabitType.yesno.toStorage()` / `count.toStorage()` | `'yesno'` / `'count'` | ACH-01 |
| TC-HENG-MAP-004 | round-trip: `fromStorage(t.toStorage()) == t` for both | identity | ACH-01 |
| **TC-HENG-MAP-005** | `HabitType.fromStorage('weekly')` (unknown) | throws **`FormatException`** (no silent default — reused by backup reader) | ACH-10 |

---

## 4. DAO Specs — `HabitDao` (in-memory Drift, real DB)

> Harness: reuse `newTestDatabase()` + `foreignKeysEnabled(db)`. Fresh DB per test; `addTearDown(db.close)`.

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| **TC-HDAO-001** | empty DB | `insert(habitFiftyADay)` (count, target 50) | row exists; id assigned; `type=='count'`, `targetPages==50`, `archivedAt==null`, `sortOrder==0` (default), `categoryId==null` | ACH-01 |
| TC-HDAO-002 | empty DB | `insert(habitReadToday)` (yes/no) | row exists; `type=='yesno'`, `targetPages==null` | ACH-01 |
| TC-HDAO-003 | 1 habit | `getById(id)` / `getById(999)` | returns habit / **null** | ACH-01 |
| TC-HDAO-004 | 1 habit | `updateHabit(name→"Read 60 a day", target→60)` | persisted; other fields unchanged | ACH-02 |
| **TC-HDAO-005** | 2 active habits | `archive(id1, at: today)` | `watchActiveHabits()` emits **without** id1; `watchAllHabits()` still includes it with `archivedAt==today` | ACH-02 |
| TC-HDAO-006 | 1 habit | `delete(id)` | row gone; `watchAllHabits()` emits without it | ACH-02 |
| **TC-HDAO-007** | 3 habits inserted with `sortOrder` 0,1,2 | `watchActiveHabits()` | emitted **ordered by sortOrder asc** (stable list order) | ACH-03 |
| TC-HDAO-008 | 2 habits, max sortOrder 1 | `nextSortOrder()` | returns **2** (max+1; empty table → 0) | ACH-03 |
| **TC-HDAO-009 (reactivity)** | listen `watchActiveHabits()` | insert a habit | stream **emits** new list incl. it (`emitsInOrder`) | ACH-03/12 |
| TC-HDAO-010 (un-archive) | archived habit | `updateHabit(archivedAt→null)` (or `unarchive(id)`) | reappears in `watchActiveHabits()` | ACH-02 |

---

## 5. Repository read-path Specs — `HabitRepositoryImpl` (in-memory Drift) — the CRITICAL count-streak gate

> Orchestrates: `ReadingEntryDao.sumByDateInRange` → shared zero-fill (`daysIn`) → `HabitEngine.isMet`
> per day → `HabitDay(date, met)`; current streak = `ProgressEngine.currentStreak(metDates, today)` where
> **`metDates = days where met`**; best = `HabitEngine.bestStreak(metDates)`. Anchored on the injected
> `clock`. An always-null `int? categoryId` param exists on each read-path (global SUM unchanged when null).

### 5.1 `watchHistory(habit, DateRange [, categoryId]) → Stream<List<HabitDay>>` — zero-fill + tri-state

Seed today = **2026-06-15** (Mon). Range = last 21 days (2026-05-26 … 2026-06-15).

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| **TC-HREPO-010** | yes/no habit; entries: 06-13 pagesRead 30, 06-14 pagesRead 0-equivalent (no entry), 06-15 (today) pagesRead 12 | `watchHistory` | **21 `HabitDay`s**, ascending, none skipped/duplicated; 06-13 met=✓, days with no reading met=✗ (except today rule below), 06-15 met=✓ | ACH-04/05 |
| **TC-HREPO-011** | count habit target 50; 06-13 dayTotal 50, 06-14 dayTotal 49 | `watchHistory` | 06-13 **met=✓**, 06-14 **met=✗** (boundary: target vs target−1 reflected in the grid) | ACH-04 |
| TC-HREPO-012 | zero-fill: range has days with **no** entries | `watchHistory` | every gap day present as a `HabitDay(met=false)` (count==21); proves DRY zero-fill helper used | ACH-05 |
| **TC-HREPO-013 (CRITICAL — count-streak from met-days, ACH-13/NF2)** | count habit **target 50**; read **10 pages/day on 06-11..06-15** (5 days, dayTotal 10 each, never reaches 50) | `watchHistory` + `watchCurrentStreak` | grid for those 5 days **all ✗**; **current streak == 0** (because `metDates` is empty — must NOT feed `distinctEntryDates`, which would wrongly give 5) | **ACH-13/NF2** |
| **TC-HREPO-014 (today-not-yet-met → neutral + prior run, ACH-14)** | count habit target 50; 06-13 dayTotal 60 (✓), 06-14 dayTotal 55 (✓), **06-15 (today) dayTotal 20** (< 50, not yet met) | `watchHistory` + `watchCurrentStreak` | today's `HabitDay` flagged **today-not-yet-met → neutral, NOT ✗**; **current streak == 2** (counts the 06-13/06-14 run ending yesterday, via `ProgressEngine.currentStreak` semantics); the today cell + streak derive from the **same `met(today)==false`** | **ACH-14** |
| TC-HREPO-015 (today met → ✓ + extends) | as -014 but 06-15 dayTotal 70 (✓) | `watchCurrentStreak` | today=✓; streak == **3** (run now ends today) | ACH-05/14 |
| TC-HREPO-016 (range spans month boundary) | range 2026-05-26..06-15 crossing May→June, sparse mets | `watchHistory` | correct civil-day count, mets mapped to the right dates across the month edge | ACH-05 |
| TC-HREPO-017 (yes/no streak) | yes/no habit; entries every day 06-11..06-15 (any pages) | `watchCurrentStreak` | streak == **5** (here met-days == entry-days, so it matches — contrast with -013 for count) | ACH-05 |

### 5.2 `bestStreak(habit [, categoryId]) → Future<int>` / live update

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| TC-HREPO-020 (multi-book global, ACH-06) | count habit target 50; bookDune +30 on 06-15 **and** bookSapiens +25 on 06-15 (global dayTotal 55) | `watchHistory(06-15)` | 06-15 **met=✓** (55 ≥ 50) — both books summed into the day total the habit sees | **ACH-06** |
| **TC-HREPO-030 (live update after page write, ACH-12)** | listen `watchHistory` + `watchCurrentStreak` for a count habit target 50; today dayTotal currently 30 (✗) | write a **+25** entry today (now 55) via `ReadingEntryDao.upsertForDay` | both streams **re-emit**: today flips ✗→✓; streak increments — proves the grid rides the same Drift `.watch()` | **ACH-12** |
| TC-HREPO-031 (best across history) | count habit target 50; met on 06-08,06-09,06-10 then gap then 06-14 | `bestStreak` | **3** (longest met-run; delegates to `HabitEngine.bestStreak(metDates)`) | ACH-05 |
| **TC-HREPO-032 (mid-history target change re-evaluates, F-2)** | count habit; history dayTotals 06-13=30, 06-14=30; first computed with **target 20** → both met (streak/best 2); then re-read with **target 50** | `watchHistory` after the new target | with target 50 the **same past days** now show ✗ (history reflects the **current** goal — no per-day snapshot); streak/best recompute accordingly | ACH-05 / F-2 |
| **TC-HREPO-033 (archived bounded at archivedAt, E-4)** | habit archived at 06-10; reading entries exist on 06-08..06-15 | `watchHistory` for the archived habit (detail) | grid is **bounded at `archivedAt`** (no days after 06-10); un-archive restores the full range | ACH-02 |
| TC-HREPO-034 (category hook is inert) | any habit; call `watchHistory(habit, range, categoryId: null)` vs no-arg | both | **identical** result (null categoryId ⇒ global SUM; `isMet` unchanged) | parent hook |

> **Implementer contract (the heart of ACH-13/NF2):** `currentStreak` for a habit MUST be
> `ProgressEngine.currentStreak(metDates, today: clock())` with `metDates = [hd.date for hd in history if
> hd.met]`. Copying `StatisticsRepositoryImpl.watchCurrentStreak` (which feeds `distinctEntryDates`) is the
> documented **anti-pattern** and fails TC-HREPO-013.

---

## 6. Migration Specs — v1 → v2 (CRITICAL, ACH-18/ACH-11)

> File under test: `lib/core/database/app_database.dart` (`schemaVersion 2`, `onUpgrade`). The repo has
> **no prior-version fixture** — we hand-roll one from the **current generated v1 DDL** (frozen in
> `test/helpers/v1_schema.dart`). Drift `SchemaVerifier` infra is deferred to a future v3 (SP-H1 Decision 5A).

`test/helpers/v1_schema.dart` holds the **exact v1 `CREATE TABLE`** statements as they exist today
(books + reading_entries + the `idx_reading_entries_date` index — copy from the current `*.g.dart`
`createStatements`, frozen so a later schema edit can't silently change the "v1" baseline).

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| **TC-HMIG-001 (the fixture, ACH-18)** | open a raw DB (memory **or** temp file) at `schemaVersion=1`: run the frozen v1 `CREATE TABLE` via `customStatement`; set `PRAGMA user_version = 1`; seed **1 book** (title "Dune", total 412, start 0, currentPage 0) + **1 reading entry** (book, '2026-06-14', endPage 40, pagesRead 40) | construct `AppDatabase` (v2) on that same executor/file and force-open (run a `SELECT 1`) | (a) the book row is **intact** (title/total/start/currentPage preserved); (b) the reading entry **intact** (endPage 40, pagesRead 40, date '2026-06-14'); (c) the pre-existing book has **`reminderEnabled == false`** (backfilled by the column default) and `reminderTime == null`; (d) the `Habits` table is **queryable** and empty; (e) **both** `Books.categoryId` and `Habits.categoryId` columns exist and are **null**; (f) **`PRAGMA foreign_keys` ON**; (g) `schemaVersion == 2` | **ACH-11/18** |
| TC-HMIG-002 (additive, non-destructive) | the seeded v1 fixture from -001 | after upgrade, `BookDao.watchActiveBooks().first` and `ReadingEntryDao.watchEntriesInRange('2000-01-01','2999-12-31').first` | the original book + entry are present and unchanged (no rows lost, none duplicated) | ACH-11 |
| TC-HMIG-003 (fresh v2 onCreate) | brand-new empty DB (no fixture) | open via `newTestDatabase()` | `schemaVersion==2`; `Habits` + reminder + both `categoryId` columns exist; FK ON; all tables empty; `onCreate` path builds everything (no `onUpgrade` run) | ACH-11 |
| TC-HMIG-004 (column default backfill, A-4.2) | v1 fixture with **2** pre-existing books | after upgrade | **every** pre-existing book has `reminderEnabled == false` (the `ALTER TABLE ADD COLUMN … DEFAULT 0` backfilled non-empty rows — a NOT NULL add without default would have thrown) | ACH-11 |

> **Implementer contract:** `reminderEnabled` declared `boolean().withDefault(const Constant(false))` so
> the generated `ADD COLUMN` succeeds on a non-empty table. `onUpgrade`: `if (from < 2) { createTable(habits);
> addColumn(books, reminderEnabled); addColumn(books, reminderTime); addColumn(books, categoryId);
> addColumn(habits, categoryId)? }` — note `Habits.categoryId` ships inside the new table's `createTable`,
> only `Books.categoryId` is an `addColumn`. Keep `beforeOpen` FK pragma. **The existing
> `test/core/database/app_database_test.dart` TC-DAO-OPEN-002 / TC-DAO-MIG-001 assert `schemaVersion == 1`
> — those MUST be updated to `2` (see §12 Conflict Analysis).**

---

## 7. Bloc Specs — `bloc_test` (mock repos + mock scheduler, fake clock, controllable streams)

> Pattern: mock repository returns a test `StreamController`; assert state sequence with `expect:`/`verify:`.
> All states `Equatable`. `registerFallbackValue` in `setUpAll`.

### 7.1 HabitsCubit (list) — single subscription (P-1)

| TC ID | Given (mock repo) | Act | Expect | ACH |
|---|---|---|---|---|
| TC-HBLOC-LIST-001 | active habits → [] | subscribe | [Loading, Loaded(habits:[], empty:true)] | ACH-03 |
| TC-HBLOC-LIST-002 | active → [habitReadToday, habitFiftyADay] + their grids/streaks | subscribe | [Loading, Loaded] with both rows, each carrying recent ✓/✗ + current streak | ACH-03 |
| TC-HBLOC-LIST-003 | active controller seeded [h1] then push [h1,h2] | subscribe, add | emits Loaded([h1]) then Loaded([h1,h2]) (**reactive**) | ACH-03/12 |
| TC-HBLOC-LIST-004 | active stream emits error | subscribe | Error (friendly) or Loaded→Error; **no crash** | ACH-03 |
| **TC-HBLOC-LIST-005 (live met-flip)** | a count habit row showing ✗ today; per-day-totals stream pushes a value crossing target | add | the row's today cell + streak update live | ACH-12 |
| **TC-HBLOC-LIST-006 (single subscription, P-1)** | N habits in the list window | subscribe | the cubit opens **exactly ONE** subscription to the per-day-totals stream (not one per tile) and applies each habit's `isMet` in-memory — assert via a spy stream / a `listen` counter on the mock (≤1 active listener) | ACH-NF2 / perf |

> **Implementer contract (P-1):** `HabitsCubit` subscribes once to the shared per-day-totals stream for
> the list's date window; for each habit it computes `isMet` in-memory. TC-HBLOC-LIST-006 fails if the
> implementation creates K DAO streams (one per habit).

### 7.2 HabitFormCubit (add/edit) — `Result` + `ValidationFailure` (Q-3)

| TC ID | Given | Act | Expect | ACH |
|---|---|---|---|---|
| TC-HBLOC-FORM-001 | new form, type=yesno | submit {name:"Read every day", type:yesno} | valid → `repo.insert` called (targetPages null) → Success | ACH-01 |
| **TC-HBLOC-FORM-002** | new | submit {name:""} | **`ValidationFailure`** (name required); `repo.insert` **NOT** called | ACH-01 |
| TC-HBLOC-FORM-003 | new, type=count | submit {name:"X", type:count, target:null} | **`ValidationFailure`** (count requires target ≥1); no insert | ACH-01 |
| **TC-HBLOC-FORM-004** | new, type=count | submit {target:0} | **`ValidationFailure`** (target ≥1); no insert | ACH-01 |
| TC-HBLOC-FORM-005 | new, type=count | submit {target:-3} | invalid; no insert | ACH-01 |
| TC-HBLOC-FORM-006 | new, type=count | submit {name:"Read 50 a day", target:50} | **valid**; insert called with target 50 | ACH-01 |
| **TC-HBLOC-FORM-007 (type switch clears target)** | form type=count, target set to 50 | switch type → yesno | state target becomes **null** (cleared); switching back to count requires re-entering a target (no stale 50) | ACH-01 |
| TC-HBLOC-FORM-008 (type switch sets requirement) | form type=yesno | switch type → count | a target field appears and is **required** (submit without it → ValidationFailure) | ACH-01 |
| TC-HBLOC-FORM-010 (edit) | seed existing count habit | submit edited {name} | `repo.updateHabit` called with merged habit; Success | ACH-02 |
| TC-HBLOC-FORM-011 (edit invalid) | seed existing | submit {name:""} | `ValidationFailure`; `repo.updateHabit` **NOT** called | ACH-02 |
| TC-HBLOC-FORM-012 (repo failure) | repo.insert throws | valid submit | failure state (typed/friendly); no crash | ACH-01 |

> **Implementer contract:** validation returns the existing `Result<T>` with `ValidationFailure` (reuse —
> no bespoke error strings, Q-3). Target validity uses the shared count-target rule (≥1).

### 7.3 HabitDetailCubit (grid + streak + expand)

| TC ID | Given | Act | Expect | ACH |
|---|---|---|---|---|
| **TC-HBLOC-DETAIL-001** | repo `watchHistory(habit, 21d)` → grid; `watchCurrentStreak` → 3; `bestStreak` → 5 | construct | Loaded(grid: 21 days, currentStreak:3, bestStreak:5); default range **3 weeks (21 days)** | ACH-05 |
| **TC-HBLOC-DETAIL-002 (expand 3w→6w)** | seeded | `expandRange()` (or `setWeeks(6)`) | re-queries `watchHistory` for **42 days**; grid grows to 42; streaks recompute over the wider window where applicable | ACH-05 |
| TC-HBLOC-DETAIL-003 (expand 6w→12w) | at 6w | expand again | **84 days** (12 weeks); the cap is 12w | ACH-05 |
| TC-HBLOC-DETAIL-004 (live) | detail open; page logged today crosses target | repo stream re-emits | grid today cell + currentStreak update live | ACH-12 |
| TC-HBLOC-DETAIL-005 (archived bound) | archived habit | construct | grid bounded at `archivedAt`; an un-archive action is exposed | ACH-02 |

### 7.4 Reminder-toggle path (book reminder cubit / BookForm path) — mocked scheduler

| TC ID | Given (mock `ReminderScheduler` + mock repo) | Act | Expect | ACH |
|---|---|---|---|---|
| **TC-HBLOC-REM-001 (enable → schedule)** | scheduler.requestPermission → **granted** | enable reminder at "20:30" on bookId 7 | persists `reminderEnabled=true, reminderTime="20:30"` via repo; calls `scheduler.scheduleBookReminder(7, title, "20:30")` **once** | ACH-07 |
| **TC-HBLOC-REM-002 (denied → stays off)** | requestPermission → **denied** | enable reminder | toggle **stays off** (`reminderEnabled` not persisted true); `scheduleBookReminder` **NOT** called; a "denied / open settings" hint state emitted; **no crash** | ACH-09 |
| TC-HBLOC-REM-003 (permanent denial hint, R-3) | permission permanently denied | enable | emits a state offering "Open settings"; toggle off | ACH-09 |
| **TC-HBLOC-REM-004 (disable → cancel)** | reminder currently on | disable | persists `reminderEnabled=false`; calls `scheduler.cancelBookReminder(7)` once | SP-H4 AC5 |
| TC-HBLOC-REM-005 (change time → reschedule) | reminder on at "20:30" | change to "07:15" | persists new time; calls schedule again with "07:15" (idempotent by stable id) | ACH-07 |

---

## 8. Reminder Specs — `ReminderScheduler` (mocked `FlutterLocalNotificationsPlugin`)

> File under test: `lib/core/notifications/reminder_scheduler.dart`. **No real notifications / timezone-DB
> mutation.** Mock the plugin (+ Android resolver). Inject the clock so "next HH:mm" is deterministic.
> `tz` is initialized to a fixed zone in `setUp` (or the next-fire computation is itself injected/clock-based).

| TC ID | Given (clock = 2026-06-15 09:00 local) | When | Then | ACH |
|---|---|---|---|---|
| **TC-REM-001 (schedule today)** | mock plugin | `scheduleBookReminder(7, "Dune", "20:30")` | `zonedSchedule` called once with a fire time **today 20:30** (still in the future) | ACH-07 |
| **TC-REM-002 (schedule tomorrow)** | clock 21:00 | `scheduleBookReminder(7, "Dune", "20:30")` | fire time is **tomorrow 20:30** (today's slot already passed) | ACH-07 |
| **TC-REM-003 (inexact mode pinned, A-5.1)** | mock plugin | any schedule | `zonedSchedule` called with **`AndroidScheduleMode.inexactAllowWhileIdle`** and `matchDateTimeComponents: DateTimeComponents.time` (daily repeat) — capture & assert the named arg | ACH-07 |
| **TC-REM-004 (stable id + payload)** | mock plugin | schedule for bookId 7 | notification **id is a deterministic function of bookId** (same bookId ⇒ same id across calls; different bookId ⇒ different id); **payload == `/book/7`** | ACH-07 |
| **TC-REM-005 (cancel)** | scheduled | `cancelBookReminder(7)` | `plugin.cancel(idFor(7))` called once | SP-H4 AC5 |
| **TC-REM-010 (rescheduleAll)** | books: #1 enabled "08:00", #2 disabled, #3 enabled "21:30" | `rescheduleAll(books)` | `zonedSchedule` called for **#1 and #3 only**; #2 not scheduled | ACH-08 |
| TC-REM-011 (rescheduleAll enabled-only / idempotent) | call `rescheduleAll` twice | — | each enabled book scheduled with its stable id (re-scheduling overwrites, not duplicates) | ACH-08 |
| **TC-REM-020 (permission granted)** | Android resolver mock → true | `requestPermission()` | returns **granted** | ACH-09 |
| **TC-REM-021 (permission denied, no throw)** | resolver mock → false (or throws) | `requestPermission()` | returns **denied**; **does not throw** (degrades) | ACH-09 |
| **TC-REM-030 (warm tap → route)** | tap handler wired with payload `/book/7` | simulate `onDidReceiveNotificationResponse(payload:"/book/7")` | invokes the router callback with **`/book/7`** | ACH-07/15 |
| **TC-REM-031 (cold-start launch details, ACH-15)** | `plugin.getNotificationAppLaunchDetails()` → `didNotificationLaunchApp=true, payload="/book/7"` | bootstrap reads launch details | initial route resolved to **`/book/7`**; a **deleted-book** id resolves to **NotFoundPage** (guarded, no crash, F-5) | ACH-15 |
| **TC-REM-040 (init isolation, ACH-16 — CRITICAL)** | scheduler `init()` made to throw (tz/plugin failure injected) | bootstrap runs scheduler init in its **own** try/catch **after `runApp`** | the failure is swallowed (feature degrades, reminders off); it **does NOT** propagate to / render the `DatabaseOpenException` recovery screen; the app stays on the normal shell | **ACH-16** |
| **TC-REM-041 (dispose on reset, A-7)** | scheduler registered with a `dispose` | `getIt.reset()` (the DB-recovery retry path) | the scheduler's tap-callback/registration is torn down (mirrors `TodayTotalCubit.dispose`) — assert `dispose` invoked | ACH-16 |
| TC-REM-005b (cancel-on-delete wiring, R-4) | book #7 has a reminder; book-delete path | delete book 7 | the books delete path calls `scheduler.cancelBookReminder(7)` (verify the wiring lives in the books feature) | SP-H4 AC5 |

### 8.1 Shared `HH:mm` validator (`core/utils`) — reused by reminder form + backup reader (Q-3)

| TC ID | Given | Then | ACH |
|---|---|---|---|
| TC-REM-VAL-001 | "20:30" | valid | ACH-07 |
| TC-REM-VAL-002 | "00:00" / "23:59" | valid (boundaries) | ACH-07 |
| TC-REM-VAL-003 | "24:00" | **invalid** (hour out of range) | ACH-07 |
| TC-REM-VAL-004 | "7:5" / "7:05" | spec the canonical form: **"HH:mm" zero-padded required → "7:5" invalid**; document whether "07:05" only | ACH-07 |
| TC-REM-VAL-005 | "8am" / "" / "20-30" | **invalid** (FormatException on the backup-reader path) | ACH-10 |

> **Implementer contract:** one validator function in `core/utils`, used by the reminder time field **and**
> `BackupBook.fromJson`'s reminder-time read (so a bad `HH:mm` in a backup → `FormatException`, §10).

---

## 9. Widget Specs — `flutter_test` (`pumpApp`; mock cubits or seeded fakes)

> `Key`s on interactive widgets. Pump light+dark where styling matters. No business math in widgets —
> assert rendering + interaction callbacks only. Read ✓/✗ from the cubit/`HabitDay`, never recompute.

### 9.1 HabitTile

| TC ID | Then | ACH |
|---|---|---|
| **TC-HWID-TILE-001** | given a habit + recent `HabitDay`s + streak → renders **name**, a **flat newest→oldest run** of ✓/✗ cells, and a **`StreakChip`** (reuse the existing atom — **no new streak ring**) | ACH-03 |
| **TC-HWID-TILE-002 (discoverability, D-1)** | renders the **"Auto-tracked from your reading"** subtitle; when today is unmet, shows the **"X pages to go today"** nudge (count) / **"Read anything today"** (yes/no) that **routes to the Books tab** when tapped | ACH-NF1 / D-1 |
| TC-HWID-TILE-003 (today neutral) | a tile whose today cell is not-yet-met renders today as **neutral** (never red ✗) | ACH-14 |
| TC-HWID-TILE-004 | auto-fit cell width: a wide vs narrow constraint renders without overflow at the recent-run length | ACH-NF1 |
| TC-HWID-TILE-005 (archived absent) | the active list (HabitsPage) does **not** render archived habits | ACH-02 |

### 9.2 HabitHistoryGrid (detail)

| TC ID | Then | ACH |
|---|---|---|
| **TC-HWID-GRID-001** | given 21 `HabitDay`s → renders a **weekday-aligned calendar** with **21 day cells**; met=✓, past-miss=✗ (muted, not alarming) | ACH-05 |
| **TC-HWID-GRID-002 (today never ✗)** | the today cell, when `met==false` and it is today, renders **neutral** (not ✗) — same `met(today)` boolean as the streak | ACH-14 |
| **TC-HWID-GRID-003 (a11y)** | each cell exposes a `Semantics` label like **"2026-06-13: met"** / **"…: not met"** / **"…: today, not yet"**; screen-reader reachable; tap is **read-only** (no toggle) | ACH-NF1 |
| TC-HWID-GRID-004 (expand control) | tapping the 3w/6w/12w control fires the cubit's expand (selected segment reflects state) | ACH-05 |
| TC-HWID-GRID-005 (best streak StatTile, detail only) | detail renders **best streak** via `StatTile`; `StreakChip(hideWhenZero:false)` so a new habit reads "0 days" intentionally | ACH-05 / D-2 |

### 9.3 HabitFormPage

| TC ID | Then | ACH |
|---|---|---|
| **TC-HWID-FORM-001** | submitting an empty name shows inline "required" error; submit blocked | ACH-01 |
| **TC-HWID-FORM-002** | type segmented control = **Yes/No · Count**; selecting **Count** reveals the target field; target 0/blank shows a field error; switching back to Yes/No hides + clears it | ACH-01 |
| TC-HWID-FORM-003 (target-change confirm, Dec 4B) | editing a **count target** on an existing habit pops a `confirmDestructive(...)` ("this re-evaluates your whole history"); confirming proceeds, cancel aborts; a note "history reflects your current goal" is shown | ACH-05 / F-2 |

### 9.4 Reminder switch (Books feature)

| TC ID | Then | ACH |
|---|---|---|
| **TC-HWID-REM-001** | BookForm/BookDetail renders a **"Daily reminder"** switch + a time picker; toggling on (granted) calls the cubit enable path with the chosen time; copy reads **"around HH:mm"** (R-2) | ACH-07 |
| TC-HWID-REM-002 (denied hint) | when permission denied, the switch stays off and an explanatory hint ("enable in system settings") renders; no crash | ACH-09 |

### 9.5 Tab + routes + theme

| TC ID | Then | ACH |
|---|---|---|
| **TC-HWID-TAB-001** | HomeShell shows a **3rd destination** `Books \| Habits \| Stats` (key `tab_habits`); tapping it shows `HabitsPage`; **no** habit-status indicator on the app bar (user pick) | ACH-03 |
| TC-HWID-TAB-002 (empty state) | HabitsPage with no habits shows **"Add your first reading habit"** + the auto-tracked subtitle; FAB → `/habit/new` | ACH-03 |
| **TC-HWID-ROUTE-001** | router resolves `/habit/new` → form, `/habit/:id` → detail, `/habit/:id/edit` → form(edit) | ACH-03/05 |
| TC-HWID-ROUTE-002 | unknown `/habit/999` (no such id) → **NotFound** screen (no crash) | ACH-05 |
| TC-HWID-THEME-001 | HabitTile + HabitHistoryGrid build under `AppTheme.light` **and** `AppTheme.dark` without exception; ✓ uses primary/success, ✗ muted (tokens-only) | ACH-NF1 |

---

## 10. Backup Specs — v2 envelope (reads v1) — model + service

> Files under test: `lib/core/backup/backup_model.dart` (now v2 + `BackupHabit` + reminder/category fields),
> `lib/features/backup/data/backup_service.dart`. Reuse the existing strict-reader / `FormatException` style.

### 10.1 Model (`backup_model.dart`)

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| **TC-HBAK-001 (round-trip model)** | a `BackupModel` v2 with 2 books (one with reminder "20:30"), N entries, 2 habits (1 count target 50, 1 yes/no) | `toJson` → `fromJson` | **deep-equal** to original (lossless incl. habits + reminders + null categoryId) | ACH-10 |
| **TC-HBAK-002 (envelope v2)** | export | inspect JSON | `schemaVersion == 2`; has `books[]` (with `reminderEnabled`, `reminderTime`, `categoryId`), `readingEntries[]`, **`habits[]`** (id, name, type, targetPages, createdAt, archivedAt, sortOrder, categoryId) | ACH-10 |
| **TC-HBAK-003 (version reject >2)** | JSON `schemaVersion: 3` | `fromJson` | throws **`BackupVersionException`**; no parsing of rows | ACH-10 |
| TC-HBAK-004 (version 0/negative) | `schemaVersion: 0` | `fromJson` | throws `BackupVersionException` (only 1 and 2 are readable) | ACH-10 |
| **TC-HBAK-005 (reads v1)** | a **v1** JSON (`schemaVersion: 1`, **no `habits` key**, books **without** reminder/category fields) | `fromJson` | imports cleanly: `habits == []`; each book `reminderEnabled == false`, `reminderTime == null`, `categoryId == null` (via `orDefault`) | ACH-10/17 |
| **TC-HBAK-006a (bad habit type)** | v2 JSON, a habit with `type: "weekly"` | `fromJson` | throws **`FormatException`** (reuses `HabitType.fromStorage`, TC-HENG-MAP-005) | ACH-10 |
| **TC-HBAK-006b (bad reminder time)** | v2 JSON, a book with `reminderTime: "8am"` | `fromJson` | throws **`FormatException`** (reuses the shared `HH:mm` validator) | ACH-10 |
| TC-HBAK-006c (count target <1 in file) | v2 JSON, count habit `targetPages: 0` | `fromJson` | throws `FormatException` (count requires ≥1) | ACH-10 |
| TC-HBAK-007 (null/absent categoryId tolerated) | v2 JSON with `categoryId: null` **and** a variant omitting the key | `fromJson` | both parse; `categoryId == null` (no FormatException — `orDefault: null`) | parent hook |
| TC-HBAK-008 (yes/no targetPages null) | v2 JSON, yes/no habit with `targetPages: null` | `fromJson` | parses; `targetPages == null` (null allowed for yes/no) | ACH-10 |

### 10.2 Service (`backup_service.dart`, in-memory Drift + mock scheduler)

| TC ID | Given | When | Then | ACH |
|---|---|---|---|---|
| **TC-HBAK-SVC-001 (export→import equal, rows)** | seed DB: 2 books (1 with reminder), entries, 2 habits | `exportToJson()` → wipe → `importReplace(json)` | books (incl. reminder fields) + entries + **habits** all reinserted; row-level snapshot equal | ACH-10 |
| **TC-HBAK-SVC-002 (CRITICAL — grid+streak round-trip, ACH-17)** | seed: a **count habit target 50** + reading entries that make a known grid (e.g. 06-13 ✓, 06-14 ✗, 06-15 ✓) and a known current streak | export → wipe → `importReplace` | re-derive the habit's **grid (✓/✗ per day) AND current streak** post-import via `HabitRepositoryImpl` — assert **identical** to pre-export (not just that `Habits` rows match; the visible state derives from the recomputed `ReadingEntries`) | **ACH-17** |
| **TC-HBAK-SVC-003 (v1 file imports)** | a v1 JSON (no habits, no reminders) | `importReplace(v1Json)` | succeeds; DB has the books/entries, **0 habits**, all `reminderEnabled == false`; no error | ACH-10 |
| **TC-HBAK-SVC-004 (reschedule after commit, F-9)** | replace-import with 2 reminder-enabled books; mock `ReminderScheduler` | `importReplace` | after the txn **commits** (and after init), `scheduler.rescheduleAll(restoredBooks)` called **once**, idempotent by stable id; not called mid-transaction | ACH-08 |
| **TC-HBAK-SVC-005 (transactional rollback)** | replace-import; inject a failure mid-insert | `importReplace` | **rollback** — DB left in pre-import state (books/entries/**habits** all unchanged); no partial wipe; `rescheduleAll` **NOT** called | SP-H5 AC4 |
| TC-HBAK-SVC-006 (habits inserted verbatim) | import habits (definitions are raw — nothing derived to recompute for the habit row itself) | `importReplace` | habit rows inserted as-is (name/type/target/sortOrder/archivedAt preserved); only book pagesRead/currentPage/finishedAt are recomputed (existing behaviour) | ACH-10 |
| TC-HBAK-SVC-007 (version reject before mutation) | `schemaVersion: 3` file | `importReplace` | `BackupVersionException`; **no DB mutation** (existing data intact) | ACH-10 |

---

## 11. QA Pass Plan (SP-H6 deliverable → `plans/2026-06-04/qa-report.md`)

> Run after the suite is green (Wave 4). Methodical, ACH-by-ACH, using the project taxonomy + rubric.
> Code-based + headless E2E + static checks (mobile app; reminders need a device — §11.4).

### 11.1 ACH-by-ACH checklist (pass/fail per ACH)

For **each** ACH-01..ACH-18 + ACH-NF1..NF4: mark `PASS` only if its mapped TC(s) (§2) are green **and**
(for UI/UX) an emulator sanity check confirms the user-visible behaviour. Record evidence (test name).

Critical manual sanity checks (beyond automated):
- Light **and** dark visual scan of the Habits tab, tile, and detail grid (ACH-NF1) — ✓/✗ contrast, the
  today cell is clearly **neutral** (not red), 48dp targets, no clipped text.
- `textScaleFactor 2.0` on HabitTile + HabitHistoryGrid — no `RenderFlex` overflow.
- A **new** habit reads "0 days" intentionally and shows the auto-tracked subtitle (discoverability D-1).
- The "X pages to go today" nudge routes to **Books** (the signature delight).
- Offline: airplane mode → Habits + grid + streak fully functional (derived from local data).

### 11.2 Issue taxonomy + severity (`skills/testing/issue-taxonomy.md`)

Classify every finding by **Category** (Visual/UI · Functional · UX · Content · Performance ·
Console/Errors · Accessibility) and **Severity** (critical · high · medium · low), with the standard
format (Location / Category / Problem / Repro / Expected / Actual / Evidence).
Mobile Console mapping: Flutter **red-screen / uncaught exception / `RenderFlex` overflow / failed
assertion / unhandled `Future`** → "Console".

### 11.3 Health score (`skills/testing/health-score-rubric.md`)

Weighted: Console 15 · Links 10 · Visual 10 · Functional 20 · UX 15 · Performance 10 · Content 5 ·
Accessibility 15. "Links" → **navigation/deep-link integrity** (the 3rd tab, `/habit/*` routes resolve,
the cold/warm notification deep link, no dead ends). Report `Health Score: XX/100` + breakdown +
Top-3-to-fix + SHIP / FIX FIRST / BLOCKED. Self-regulation: re-evaluate every 5 issues; stop if WTF > 20%;
hard cap 50.

### 11.4 Device-only reminder checklist (CI cannot cover — document explicitly)

The scheduler is mocked in CI; these MUST be checked manually on an Android device/emulator and recorded
in the QA report:

1. **Fires ~time:** enable a per-book reminder a few minutes out → a notification appears **around** the
   chosen `HH:mm` (inexact is expected/acceptable, R-2).
2. **Warm tap (ACH-07/15):** with the app backgrounded, tap the notification → opens **`/book/:id`**.
3. **Cold tap (ACH-15):** fully kill the app, tap the notification → app launches **directly into
   `/book/:id`** (via `getNotificationAppLaunchDetails`); a reminder for a since-**deleted** book → lands on
   **NotFound**, not a crash (F-5).
4. **Reboot (ACH-08):** reboot the device → the BOOT_COMPLETED receiver + next app-open `rescheduleAll`
   restore the reminder (a reminder may legitimately not fire between reboot and first app-open — document).
5. **Permission denial (ACH-09):** deny POST_NOTIFICATIONS → enabling degrades (toggle off + "open
   settings" hint), **no crash**; granting later + reopening reschedules.
6. **Init isolation (ACH-16):** corrupt the timezone/plugin init (or simulate) → the app still opens to the
   normal shell, NOT the "database may be corrupt" recovery screen (cross-check with TC-REM-040).

### 11.5 Fix loop (max 3 attempts → escalate)

```
for each failing ACH / issue (severity order: critical → high → medium → low):
  1. locate source (grep symbol / component)
  2. route to owning worker:
       HabitEngine math / streak input    → flutter-developer (SP-H2)
       HabitDao / migration / repo paths  → flutter-developer (SP-H1/H2)
       habit cubits / widgets / tab/route → flutter-feature-builder/flutter-developer (SP-H3)
       ReminderScheduler / manifest       → flutter-developer (+ devops) (SP-H4)
       backup model/service               → flutter-developer (SP-H5)
  3. apply minimal fix; re-run mapped TC(s) + `fvm flutter analyze`
  4. green → mark verified; regression → revert immediately
  5. still failing after 3 → ESCALATE to Architector with diagnosis
```

### 11.6 QA report shape

```
## QA Report — ReadLog Habits + Reminders
Scope: habits + reminders feature | Tier: Standard | Health Score: XX/100
ACH matrix: [ACH-01 PASS … ACH-NF4 PASS] (any FAIL with issue refs; reminder device items noted)
Issues: critical/high/medium/low counts + documented list
Device reminder checklist: [fires / warm tap / cold tap / reboot / denial / init-isolation] PASS|N-A
Top 3 to fix · Recommendation: SHIP / FIX FIRST / BLOCKED
Coverage: HabitEngine XX% (gate ≥90%)
fvm flutter analyze: 0 | fvm flutter test: N passed | habit E2E: green
grep: isMet defined 1× ✔ · HabitEngine has no currentStreak ✔ · max(0, == 1 ✔
```

---

## 12. Headless E2E — `test/e2e/habits_golden_flow_test.dart` (TC-HINT-001)

> **One** end-to-end script, real production DI graph over **real in-memory Drift**, injected fixed clock,
> **noop midnight scheduler** + **mocked/noop `ReminderScheduler`**. Reuse the `golden_flow_test.dart`
> technique verbatim: a plain `test()` on the real event loop, `await`-ing cubit **streams** (never polling
> `.state`), `TestWidgetsFlutterBinding.ensureInitialized()`, `getIt.reset()` in setUp/tearDown. **Do NOT**
> mount `ReadLogApp` in `testWidgets` (documented to hang with real Drift). The HabitsCubit/HabitDetailCubit
> render is proven over these cubits by §9.

**TC-HINT-001 — habit golden flow (covers ACH-01, 03, 04, 05, 06, 12, 13, 14):**

| Step | Action (via real repos/cubits) | Assert | ACH |
|---|---|---|---|
| a | Wire DI over fresh in-memory `AppDatabase`, fixed clock = 2026-06-15 09:00; create a **count habit target 50** via `HabitRepository` | habit appears in `HabitsCubit` active list; recent grid all ✗; streak 0 | ACH-01/03 |
| b | Add bookDune; **log 30 pages today** (setPage 30 from start 0) | habit's **today cell ✗** (30 < 50); `watchCurrentStreak == 0` (NOT 1 — the day isn't met) | **ACH-04/13** |
| c | (today-not-yet rule) read the today `HabitDay` | today flagged **neutral / not-yet-met**, **not ✗**; streak still 0 | **ACH-14** |
| d | **Log +25 more** today on bookDune (now 55 total) | the `watchHistory` + `watchCurrentStreak` streams **re-emit**: today flips to **✓**; **streak == 1** | **ACH-12/04** |
| e | Open `HabitDetailCubit` for the habit | default **21-day** grid; today ✓; currentStreak 1; bestStreak ≥1 | ACH-05 |
| f | Add bookSapiens; **log 10 pages today** (global today total now 65) | habit **stays ✓** today (still ≥50); proves a **2nd book's pages count toward the same global habit** | **ACH-06** |
| g | **Relaunch** (export → open a brand-new on-disk `AppDatabase` via `openFile(tempFile)` → wire fresh DI → import → close → re-open) | the habit + its derived grid (today ✓) + streak **persist** identically across the restart | ACH-12 (persistence) |

> Notes for implementers: drive `HabitRepository` / `HabitsCubit` / `HabitDetailCubit` and the existing
> `ProgressUpdateCubit` (for page logging) directly. Await `watchCurrentStreak` / `watchHistory` streams to
> the expected value with `emitsThrough`, exactly as the MVP golden flow awaits `todayCubit.stream`. For
> step g, reuse the persistence pattern from `golden_flow_test.dart` (temp file, two cold starts). The fixed
> clock must be the **same instant** before/after the relaunch so "today" matches. The `ReminderScheduler`
> is registered as a **noop/mock** here (reminders are device-tested, §11.4) — habit derivation is the focus.

---

## 13. Static / Non-functional & meta TCs

| TC ID | Check | How | ACH |
|---|---|---|---|
| **TC-HNF-001 (analyze)** | `fvm flutter analyze` → **0 issues** (new files included) | CI command | ACH-NF4 |
| TC-HNF-002 (format) | `dart format` idempotent on the new files | `dart format --set-exit-if-changed lib test` | ACH-NF4 |
| **TC-HNF-DI-001** | get_it resolves `HabitDao`, `HabitRepository`, `ReminderScheduler` as **singletons**; the 3 habit cubits as factories | unit test on `configureDependencies()` → `getIt<…>()` identity | SP-H1 AC3 |
| TC-HNF-DEPS-001 | new deps `{flutter_local_notifications, timezone, flutter_timezone}` resolve on Dart 3.9.2; **no** exact-alarm/backend deps added | inspect `pubspec.lock`; assert `pub get` succeeds | SP-H4 |
| **TC-HENG-GREP-001 / TC-HENG-PURITY-001** | single `isMet`; no `HabitEngine.currentStreak`; `max(0,` == 1; engine has no Flutter/Drift imports | grep / read (see §3.3) | ACH-NF2 |

---

## 14. Conflict Analysis (test-first → existing tests)

The feature touches files that **already have green tests** which encode the **v1** DB schema and the
**v1** backup envelope; those assertions break **intentionally** when the schema/envelope become 2. This is
**expected breakage** the implementing agent MUST update as part of SP-H1/SP-H5 — it is not a design problem.
(Verified against source: `registerDatabaseDependencies` already accepts an optional `todayTotalScheduler`
with a `?? real` default — locator.dart — so the same optional-noop pattern for `ReminderScheduler` is
idiomatic and keeps existing call sites compiling.)

### Existing tests affected: 2 files (3 assertions)

`test/core/database/app_database_test.dart`:
- **TC-DAO-OPEN-002** (line ~41) asserts `db.schemaVersion == 1` → must become **`== 2`** after SP-H1.
- **TC-DAO-MIG-001** (line ~62) asserts `db.schemaVersion == 1` and only checks Books/ReadingEntries exist
  → must become **`== 2`** and may additionally assert the `Habits` + reminder + `categoryId` columns exist
  (overlaps with the new TC-HMIG-003; keep both — one in the data-layer suite, one as the canonical
  migration spec).

`test/features/backup/data/backup_service_test.dart`:
- (line ~455) asserts the exported `model.schemaVersion == 1` → must become **`== 2`** after SP-H5 (the
  envelope bump). This is the backup analogue of the migration version edit; mechanical, intended by ACH-10.

**Expected breakage (update as part of the plan):**
- The two `schemaVersion == 1` assertions above (→ 2). Mechanical, intended by ACH-11/18.
- `test/e2e/golden_flow_test.dart` and `test/helpers/db_harness.dart` use `registerDatabaseDependencies` /
  `AppDatabase.forTesting`; both should keep compiling. **Risk:** if `ReminderScheduler` is wired into the
  production DI graph (`registerDatabaseDependencies` or `main`), the MVP golden flow / any test calling it
  may now require a scheduler arg. Mitigation: give `ReminderScheduler` a **default noop/optional injection**
  in the registration (mirror `todayTotalScheduler: noopMidnightScheduler`) so existing call sites are
  unaffected — and the MVP golden flow already imports `helpers/noop_scheduler.dart`, so a `noopReminderScheduler`
  helper should live alongside it. **This is the one wiring seam to watch.**

**Unexpected breakage:** none anticipated. The migration is additive (new table + nullable/defaulted
columns); existing Books/ReadingEntries SQL is untouched; the engine/backup additions are new symbols.

**Verdict: CLEAR** (with the mechanical `schemaVersion` updates + the scheduler-default-injection seam
called out above). No existing behaviour is invalidated; the only required edits are the **three
version-number assertions** (2 in the migration test → `== 2`, 1 in the backup test → `== 2`) and ensuring
the new `ReminderScheduler` registration defaults to a noop so MVP tests keep passing.

### Open decisions surfaced for the Architector (do not block spec; confirm at implement)

1. **`HH:mm` canonical form** (§8.1 TC-REM-VAL-004): spec = zero-padded `"HH:mm"` only ("7:05" rejected).
   Confirm the time picker emits zero-padded (it does by default) so this is internally consistent.
2. **Grid expand caps** (§7.3 TC-HBLOC-DETAIL-003): spec = 3w → 6w → 12w (max 84 days). Confirm 12w is the
   intended ceiling (parent says "expandable ~3-week", CEO P-4 says "3w/6w/12w").
3. **Streak when today-not-yet-met** is already resolved in the codebase: `ProgressEngine.currentStreak`
   counts the run **ending yesterday** when today is unlogged (verified in source). §5/§12 rely on this —
   no new decision needed, but TC-HREPO-014 pins it for the habit context.
4. **`reminderTime` default in backup** (§10 TC-HBAK-005): a v1 book → `reminderEnabled=false,
   reminderTime=null`. Confirm a disabled book always serializes `reminderTime=null` (not a stale time).

---

## 15. Summary counts

| Suite | TCs (approx) |
|---|---|
| Unit — HabitEngine.isMet | 10 |
| Unit — HabitEngine.bestStreak | 10 |
| Unit — anti-duplication / purity / HabitType map | 7 |
| DAO — HabitDao | 10 |
| Repo — watchHistory / streak (incl. **count-streak F-2, today-neutral, multi-book, live**) | 14 |
| Migration — v1→v2 fixture | 4 |
| Bloc — HabitsCubit (incl. single-subscription) | 6 |
| Bloc — HabitFormCubit | 11 |
| Bloc — HabitDetailCubit | 5 |
| Bloc — reminder-toggle path | 5 |
| Reminders — ReminderScheduler (incl. **cold-start, init-isolation, dispose**) | ~16 |
| Reminders — shared HH:mm validator | 5 |
| Widget — HabitTile | 5 |
| Widget — HabitHistoryGrid | 5 |
| Widget — form / reminder switch | 5 |
| Widget — tab / routes / theme | 6 |
| Backup — model (v2 / v1 read / reject) | ~11 |
| Backup — service (incl. **grid+streak round-trip ACH-17, reschedule, rollback**) | 7 |
| Static / NF / meta | 5 |
| Integration — headless habit E2E | 1 (7-step) |
| **Total** | **~160 TCs** across 1 headless E2E + full unit/dao/repo/migration/bloc/widget/reminder/backup coverage |

> **Highest-leverage, must-be-GREEN-before-ship:**
> **TC-HENG-ISMET-001..009** (the single met rule), **TC-HREPO-013** (count-streak from met-days, ACH-13/NF2 —
> the headline Eng-critical gap), **TC-HREPO-014 + TC-HWID-GRID-002** (today never ✗ / ACH-14),
> **TC-HMIG-001** (v1→v2 fixture, ACH-18/11), **TC-HBAK-SVC-002** (grid+streak round-trip, ACH-17),
> **TC-HBAK-005** (reads v1), **TC-REM-003** (inexact mode), **TC-REM-031** (cold-start deep link, ACH-15),
> **TC-REM-040** (scheduler-init never hits DB-recovery, ACH-16), **TC-HENG-GREP-001** (one isMet / no
> duplicate streak), **TC-HBLOC-LIST-006** (single subscription), **TC-HINT-001** (the headless flow).
