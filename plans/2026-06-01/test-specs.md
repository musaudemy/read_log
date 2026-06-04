---
name: test-specs
status: spec
created: 2026-06-01
parent: readlog-mvp
type: test-specification
mode: test-first
author: testing-agent
---

# ReadLog MVP — Test Specifications (Test-First / Contracts)

> **What this is:** the complete, implementation-ready **test contract** for the ReadLog MVP.
> These are SPECIFICATIONS (Given/When/Then + stable TC IDs + fixtures + mocking strategy +
> coverage targets), **not** test code. Actual `.dart` test files are authored during `/implement`
> (Wave 6 / SP-08) by `flutter-tester`, with the unit specs (SP-04) written **first** (TDD) before
> the engine implementation, and DAO/bloc specs written before their owning code where the wave
> order allows.
>
> **These TCs are the acceptance contract.** Implementing agents write code to make them pass.
> Implementing agents do **not** weaken or delete a TC; if a TC looks wrong, escalate to the
> Architector, who decides whether to amend the AC and re-run this spec.

---

## 0. Authoritative location & convention reconciliation

The sub-plans contain superseded text; the **Review-Driven Updates** sections win. This spec targets
the authoritative decisions:

| Concern | Authoritative decision (used by this spec) | Supersedes |
|---|---|---|
| ProgressEngine location | `lib/core/progress/progress_engine.dart` (pure, no Flutter/Drift imports) | SP-04 body's `features/statistics/domain/progress_engine.dart` |
| `ReadingEntry`, `Period`, `DateRange` | `lib/core/progress/` + `lib/core/utils/` (shared primitives) | SP-03/04 feature-local placement |
| `isValidPage` predicate | single definition in `lib/core/progress/` (used by both form + update cubits) | duplicated range checks |
| Clamp rule `max(0, …)` | **exactly one** definition, in `ProgressEngine` (AC-NF5; grep-verified) | any stub / duplicate |
| `date` storage | ISO `yyyy-MM-dd` **TEXT**, civil local date via `civilDate(DateTime)` / `DateOnly` in `core/utils` | "DateTime midnight" alternative |
| Streak derivation | **pure function in `core/`** (input = distinct sorted entry dates + injected `today`); repo supplies the dates | repo-only opaque derivation |
| Clock | **injected `DateTime now`** everywhere "today" matters; no hidden `DateTime.now()` | implicit now |
| Test runner cmd | plain `flutter test` / `flutter analyze` (per SP-01; project does not use fvm) | skill's `fvm flutter` |

If during implementation `ProgressEngine` and the date utils end up under different paths, the
**coverage-target paths in §3/§11 follow the file wherever it lands**, but the single-definition and
no-Flutter-import contracts (AC-NF5/SP-04 AC-3) are non-negotiable.

---

## 1. Test Strategy & Pyramid

### 1.1 Layer → test type → tool

```
            /\
           /  \   integration_test/  → 1 golden E2E flow (real Drift on device/emulator)
          /----\
         /      \  Widget tests       → atoms + key feature widgets (flutter_test)
        /--------\
       /          \ Bloc tests        → every Cubit (bloc_test + mocktail mock repos)
      /------------\
     / DAO + repo   \ Integration-unit → in-memory Drift (real DB, no mock)
    /----------------\
   /   Pure unit      \ ProgressEngine + date utils + streak  (≥90%, table-driven)
  ----------------------
```

| Layer | What | Tool | Mocking strategy |
|---|---|---|---|
| **Pure unit** | `ProgressEngine`, `date_range`, `isValidPage`, streak fn | `flutter_test` (`test`) | none — pure functions, **injected clock** |
| **DAO / repo** | `BookDao`, `ReadingEntryDao`, `BookRepositoryImpl`, `StatisticsRepositoryImpl` | `flutter_test` + **in-memory Drift** (`NativeDatabase.memory()`) | **no mocks** — real DB; inject a *spy/throwing* DAO only for the rollback test |
| **Bloc** | all Cubits | `bloc_test` + `mocktail` | **mock the repositories** (`Mock…Repository extends Mock`); inject a fake clock + controllable `StreamController` |
| **Widget** | atoms + feature widgets | `flutter_test` + `pumpApp` helper | mock cubits (`MockCubit extends MockBloc`) or seed real cubits with fakes |
| **Integration** | golden flow | `integration_test` | **none** — real app, real Drift; clock injected via a test entrypoint |

### 1.2 Mocking strategy (precise)

- **Cubit tests → mock repos only.** `class MockBookRepository extends Mock implements BookRepository {}` etc.
  Reactive sources are simulated with a `StreamController<…>.broadcast()` the test pushes into, so we can
  assert live updates and re-subscription behaviour deterministically.
- **DAO/repo tests → real in-memory Drift.** `AppDatabase(NativeDatabase.memory())` per test (fresh DB,
  `tearDown` closes it). This exercises real SQL, FK cascade, UNIQUE constraints, and transactions —
  things a mock cannot validate. `PRAGMA foreign_keys = ON` must be asserted as active.
- **Atomic-rollback test** is the one exception: wrap the real DB but inject a collaborator whose **second
  write throws** (e.g. a `BookDao` decorator or a `db.transaction` body that throws after the entry upsert)
  to prove rollback. Prefer forcing the throw *inside* the transaction over mocking Drift internals.
- **Clock injection:** every cubit/engine/repo that needs "today" takes `DateTime Function() clock` (or a
  `Clock`/`DateTime now` param). Tests pass a fixed instant. **No test may depend on the wall clock.**
- **`registerFallbackValue`** for any custom types passed to `any()` (e.g. `Book`, `Period`) in `setUpAll`.

### 1.3 Determinism rules (mandatory for every TC)

1. Fixed clock — anchor date for most specs: **`2026-06-01` (Monday)**, time `09:00` local unless a TC says otherwise.
2. No `DateTime.now()` in production paths under test.
3. No real file I/O except the integration backup round-trip (uses a temp dir / in-app path).
4. Streams driven by test-owned controllers; assert emissions, then `await controller.close()`.
5. Each test fully independent; fresh DB / fresh cubit in `setUp`.

### 1.4 Coverage targets (AC-NF4)

| Target | Threshold | Enforced by |
|---|---|---|
| `lib/core/progress/progress_engine.dart` | **≥ 90%** line | `flutter test --coverage` + lcov gate |
| `lib/core/utils/date_range.dart` (+ civil-date helpers) | **≥ 90%** line | same |
| Streak pure fn (wherever it lives in `core/`) | **≥ 90%** line | same |
| All cubits | every public transition covered via `bloc_test` | review of TC list |
| Key widgets (§6 list) | ≥ 1 render + ≥ 1 behaviour test each | review |
| Integration | 1 golden flow green on Android emulator | SP-08 AC-3 |
| Static | `flutter analyze` **0 issues** | SP-08 AC-4 |
| Single clamp def | `grep` shows exactly ONE `max(0,` for the day-delta rule | AC-NF5 / §11 TC-NF-005 |

> Coverage is measured on `core/` math + utils specifically; we do **not** chase 100% on UI/glue.

### 1.5 Test file layout (mirrors `lib/`, per project convention)

```
test/
  core/
    progress/
      progress_engine_test.dart        # TC-ENG-*
      streak_test.dart                 # TC-STREAK-*
      is_valid_page_test.dart          # TC-VAL-*
    utils/
      date_range_test.dart             # TC-DATE-*
    database/
      book_dao_test.dart               # TC-DAO-* (books)
      reading_entry_dao_test.dart      # TC-DAO-* (entries + aggregation)
      migration_test.dart              # TC-DAO-MIG-*
    backup/
      backup_model_test.dart           # TC-BAK-* (serialization)
  features/
    books/
      data/
        book_repository_impl_test.dart # TC-REPO-*
      presentation/cubit/
        books_cubit_test.dart          # TC-BLOC-BOOKS-*
        book_form_cubit_test.dart      # TC-BLOC-FORM-*
        progress_update_cubit_test.dart# TC-BLOC-UPD-*
      presentation/widgets/
        book_tile_test.dart            # TC-WID-*
        progress_editor_test.dart      # TC-WID-*
        book_form_fields_test.dart     # TC-WID-*
    statistics/
      data/
        statistics_repository_impl_test.dart # TC-REPO-STAT-*
      presentation/cubit/
        today_total_cubit_test.dart    # TC-BLOC-TODAY-*
        statistics_cubit_test.dart     # TC-BLOC-STAT-*
      presentation/widgets/
        period_bar_chart_test.dart     # TC-WID-*
        per_book_breakdown_test.dart   # TC-WID-*
        period_selector_test.dart      # TC-WID-*
    backup/
      data/
        backup_service_test.dart       # TC-BAK-SVC-*
  core/widgets/                        # design atoms
    stat_tile_test.dart                # TC-WID-*
    empty_state_test.dart              # TC-WID-*
    progress_bar_test.dart             # TC-WID-*
    streak_chip_test.dart              # TC-WID-*
    confirm_destructive_test.dart      # TC-WID-*
  app/
    router_test.dart                   # TC-WID-ROUTE-*
    home_shell_test.dart               # TC-WID-SHELL-*
  helpers/
    pump_app.dart                      # WidgetTester.pumpApp + provider helper
    mocks.dart                         # Mock repos / Mock cubits / fallback values
    fake_clock.dart                    # fixed-instant clock + advanceable clock
    db_harness.dart                    # in-memory AppDatabase builder + seed helpers
  fixtures/
    books.dart                         # canonical Book/entry fixtures (realistic data)
integration_test/
  app_test.dart                        # TC-INT-001 golden flow
test_driver/
  integration_test.dart                # integrationDriver()
```

### 1.6 Canonical fixtures (realistic data — no `foo`/`bar`)

Defined once in `test/fixtures/books.dart`:

```
bookDune        : title "Dune",                 author "Frank Herbert",      totalPages 412, startPage 0
bookSapiens     : title "Sapiens",              author "Yuval Noah Harari",  totalPages 443, startPage 0
bookMidStarted  : title "The Pragmatic Programmer", author "Hunt & Thomas",  totalPages 352, startPage 20   // started partway
bookShort       : title "Animal Farm",          author "George Orwell",      totalPages 112, startPage 0
ANCHOR_TODAY    : 2026-06-01 (Monday)            // default injected "today"
```

The integration flow uses the parent-mandated numbers (start 20 / total 300) verbatim — see §7.

---

## 2. Traceability Matrix (every AC → ≥1 TC)

> No AC is left uncovered. Many ACs are covered at multiple layers (unit + bloc + widget + integration).

| AC | Criterion (short) | Primary TC(s) | Layer(s) |
|----|---|---|---|
| **AC-01** | Add book w/ validation (title req, total>0, start∈[0,total]) | TC-BLOC-FORM-001/002/003/004/005/006, TC-WID-FORM-001/002, TC-INT-001(step2) | bloc, widget, int |
| **AC-02** | Edit book details | TC-BLOC-FORM-010/011, TC-REPO-002, TC-DAO-B-003 | bloc, repo, dao |
| **AC-03** | Delete book (confirm) + cascade | TC-DAO-B-004, TC-DAO-CASCADE-001, TC-BLOC-BOOKS-006, TC-WID-CONF-001/002 | dao, bloc, widget |
| **AC-04** | List active books w/ progress % + current/total | TC-BLOC-BOOKS-001/002, TC-WID-TILE-001/002, TC-DAO-B-005 | bloc, widget, dao |
| **AC-05** | Update page → pages-read-today via core algo | TC-ENG-001..006, TC-REPO-010/011, TC-BLOC-UPD-001/002, TC-INT-001(step3) | unit, repo, bloc, int |
| **AC-06** | Start page baseline never counted | **TC-ENG-002**, TC-ENG-003, TC-REPO-012, TC-INT-001(step2-3) | unit, repo, int |
| **AC-07** | Multiple books tracked independently/simultaneously | TC-ENG-DAILY-001, TC-REPO-020, TC-DAO-AGG-002, TC-INT-001(step4) | unit, repo, dao, int |
| **AC-08** | Today's total shown prominently in app bar | TC-BLOC-TODAY-001, TC-WID-SHELL-001, TC-INT-001(step3) | bloc, widget, int |
| **AC-09** | Today total + lists update live (reactive) | TC-DAO-REACT-001/002, TC-BLOC-TODAY-002, TC-BLOC-BOOKS-003, TC-WID-SHELL-002 | dao, bloc, widget |
| **AC-10** | Stats day/week/month bar charts | TC-BLOC-STAT-001/002/003, TC-DATE-PERIOD-*, TC-WID-CHART-001/002, TC-DAO-AGG-003/004 | bloc, unit, widget, dao |
| **AC-11** | Per-book breakdown for period | TC-BLOC-STAT-004, TC-DAO-AGG-005, TC-WID-BRK-001 | bloc, dao, widget |
| **AC-12** | Finished book sectioned, still in history | TC-REPO-030, TC-BLOC-BOOKS-004, TC-BLOC-UPD-003, TC-WID-TILE-003, TC-INT-001(step7) | repo, bloc, widget, int |
| **AC-13** | Corrections never negative; net same-day correct | **TC-ENG-001/004**, TC-REPO-011, TC-BLOC-UPD-002, TC-BLOC-STAT-005, TC-INT-001(step5) | unit, repo, bloc, int |
| **AC-14** | Persists across restart | TC-DAO-PERSIST-001, TC-INT-001(step9) | dao, int |
| **AC-15** | Fully offline, no net/auth | TC-NF-001 (static: no http/auth deps), TC-INT-001(network-off) | static, int |
| **AC-16** | Day rollover correct while foregrounded across midnight | **TC-BLOC-TODAY-004** (+ -005 resume), TC-DATE-001 | bloc, unit |
| **AC-17** | currentPage invariant + finishedAt set/clear, atomic 1 txn | **TC-REPO-040 (atomic), TC-REPO-030/031 (set/clear), TC-REPO-041 (rollback)** | repo |
| **AC-18** | Corrupt/unopenable DB → recovery, no crash (`DatabaseOpenException`) | **TC-DAO-OPEN-001**, TC-WID-SHELL-003 | dao, widget |
| **AC-19** | Export+Import JSON, lossless round-trip, recompute on import | **TC-BAK-001..004, TC-BAK-SVC-001/002, TC-INT-001(step8)** | unit, svc, int |
| **AC-20** | Streak chip = consecutive logged days | **TC-STREAK-001..006**, TC-BLOC-STAT-006, TC-WID-STREAK-001 | unit, bloc, widget |
| **AC-NF1** | Clean M3 UI; light & dark | TC-WID-THEME-001 (atoms render light+dark) | widget |
| **AC-NF2** | Feature-first + clean arch; Cubit; get_it DI; core primitives | TC-NF-002 (DI resolves singletons), TC-ENG-NF-003 (no Flutter import) | unit/static |
| **AC-NF3** | Reactive Drift streams; states `Equatable` | TC-DAO-REACT-001, TC-BLOC-EQ-001 (state equality) | dao, bloc |
| **AC-NF4** | Coverage ProgressEngine+date utils ≥90%; cubits; widgets; int | §1.4 gate + whole suite | meta |
| **AC-NF5** | analyze clean; exactly one clamp definition | **TC-NF-005 (grep one `max(0,`)**, TC-NF-004 (analyze) | static |
| **AC-NF6** | `flutter build apk --debug` succeeds; runs on device | TC-NF-006 (build), TC-INT-001 (runs) | build, int |

**SP-level AC cross-check** (sub-plan ACs all map through the above): SP-03 AC1↔TC-DAO-CASCADE-001;
SP-03 AC2↔TC-REPO-010/011 + TC-DAO-E-001; SP-03 AC3↔TC-DAO-AGG-*; SP-03 AC4↔TC-DAO-REACT-*; SP-03 AC5↔TC-NF-002.
SP-04 AC1↔TC-ENG-*; AC2↔TC-DATE-*; AC3↔TC-ENG-NF-003; AC4↔§1.4. SP-10 AC1-5↔TC-BAK-*. ✔ none orphaned.

---

## 3. Unit Specs — `core/progress` ProgressEngine + `core/utils` date utils (HIGHEST PRIORITY, ≥90%)

> File under test: `lib/core/progress/progress_engine.dart`, `lib/core/utils/date_range.dart`,
> streak fn, `isValidPage`. **Pure, deterministic, table-driven.** Written FIRST (TDD) in Wave 2 before
> the engine implementation. Property checks complement the example tables.

### 3.1 `pagesReadForDay({required int baseline, required int endPage}) → max(0, endPage − baseline)`

Contract: `pagesReadForDay` returns the **non-negative** day delta. Baseline is the page already
reached before today (start-not-counted). Never negative.

| TC ID | Given (baseline, endPage) | When | Then (expected) | AC |
|---|---|---|---|---|
| **TC-ENG-001** | baseline=50, endPage=90 | call | **40** (normal forward read) | AC-05/13 |
| **TC-ENG-002** | baseline=50, endPage=50 | call | **0** (start/baseline NOT counted) | AC-06 |
| **TC-ENG-003** | baseline=20 (startPage), endPage=20 | call | **0** (first-ever read at start page) | AC-06 |
| **TC-ENG-004** | baseline=90, endPage=55 | call | **0** (downward correction → no negative) | AC-13 |
| TC-ENG-005 | baseline=0, endPage=0 | call | **0** (untouched book) | AC-06 |
| TC-ENG-006 | baseline=0, endPage=412 | call | **412** (whole book in one day) | AC-05 |
| TC-ENG-007 | baseline=-5 (defensive), endPage=10 | call | **15** (math holds; guards documented) | — |
| TC-ENG-PROP-001 | random baseline,endPage ∈ [0,10000] (≥200 cases) | call | result **≥ 0 always**; if endPage≥baseline → equals endPage−baseline | AC-13 |

### 3.2 `dailyTotal(Iterable<int> perBookPagesRead) → sum`

| TC ID | Given | Then | AC |
|---|---|---|---|
| TC-ENG-DAILY-001 | [40, 10] | **50** (two books today) | AC-07/08 |
| TC-ENG-DAILY-002 | [] | **0** (no reading today → headline 0, intentional) | AC-08 |
| TC-ENG-DAILY-003 | [35, 10, 0] | **45** (book corrected to 0 contributes nothing) | AC-13 |
| TC-ENG-DAILY-004 | [412, 443, 112] | **967** (no overflow at scale) | — |

### 3.3 `progressPercent(int currentPage, int totalPages) → clamp 0..100`

| TC ID | Given (current, total) | Then | AC |
|---|---|---|---|
| TC-ENG-PCT-001 | (0, 412) | **0** | AC-04 |
| TC-ENG-PCT-002 | (206, 412) | **50** | AC-04 |
| TC-ENG-PCT-003 | (412, 412) | **100** | AC-04/12 |
| TC-ENG-PCT-004 | (500, 412) | **100** (clamp high; over-page → 100) | AC-04 |
| TC-ENG-PCT-005 | (-10, 412) | **0** (clamp low) | AC-04 |
| **TC-ENG-PCT-006** | (0, 0) | **0** (totalPages==0 guard — **no divide-by-zero**) | AC-04 |
| TC-ENG-PCT-007 | (50, 0) | **0** (guard regardless of current) | AC-04 |
| TC-ENG-PCT-PROP-001 | random (current,total>0) ≥200 | result **∈ [0,100]** always | AC-04 |

> Decision to confirm at implement: return type. Spec assumes **int percent 0..100**. If implementation
> uses a `double` fraction 0..1, TCs convert accordingly but the **clamp + zero-guard contract is fixed**.

### 3.4 `isFinished(int currentPage, int totalPages) → bool`

| TC ID | Given (current, total) | Then | AC |
|---|---|---|---|
| TC-ENG-FIN-001 | (411, 412) | **false** (one page short) | AC-12 |
| TC-ENG-FIN-002 | (412, 412) | **true** (exactly total) | AC-12 |
| TC-ENG-FIN-003 | (500, 412) | **true** (beyond total) | AC-12 |
| TC-ENG-FIN-004 | (0, 412) | **false** | AC-12 |
| TC-ENG-FIN-005 | (0, 0) | **true or documented** — define edge: 0-page book. **Spec: treat total==0 as invalid book (blocked at form, AC-01), but fn returns `currentPage>=totalPages` ⇒ true.** Document. | AC-12 |

### 3.5 `isValidPage(int page, {required int startPage, required int totalPages})` (shared predicate — single source)

> Used by BOTH `BookFormCubit` (validating startPage) and `ProgressUpdateCubit` (validating new page).
> Legal page is `startPage ≤ page ≤ totalPages`. **No silent clamp** — invalid returns false → cubit shows inline error.

| TC ID | Given (page; start, total) | Then | AC |
|---|---|---|---|
| TC-VAL-001 | (20; start 20, total 300) | **true** (at start) | AC-01/05 |
| TC-VAL-002 | (300; start 20, total 300) | **true** (at total) | AC-12 |
| TC-VAL-003 | (60; start 20, total 300) | **true** (mid) | AC-05 |
| TC-VAL-004 | (19; start 20, total 300) | **false** (below start) | AC-05 |
| TC-VAL-005 | (301; start 20, total 300) | **false** (above total) | AC-05 |
| TC-VAL-006 | (-1; start 0, total 300) | **false** (negative) | AC-01 |
| TC-VAL-007 | startPage validity: (start=0; total 300) | **true** | AC-01 |
| TC-VAL-008 | startPage validity: (start=300; total 300) | **true** (start may equal total) | AC-01 |
| TC-VAL-009 | startPage validity: (start=301; total 300) | **false** (start>total) | AC-01 |

### 3.6 `date_range.dart` — `forPeriod`, `startOfWeek/Month`, boundaries (week default **Monday**)

> `DateRange forPeriod(Period, {required DateTime anchor})` returns an **inclusive** civil-date range.
> All anchored on injected dates — **no real now**.

| TC ID | Period / anchor | Then (start … end inclusive) | AC |
|---|---|---|---|
| TC-DATE-DAY-001 | Day, anchor 2026-06-01 | spec'd as "last 7 days" view: **2026-05-26 … 2026-06-01** (7 days, today=end) | AC-10 |
| TC-DATE-WEEK-001 | Week, anchor Wed 2026-06-03 | **Mon 2026-06-01 … Sun 2026-06-07** | AC-10 |
| TC-DATE-WEEK-002 | Week, anchor Mon 2026-06-01 | start == anchor (Monday is first day) | AC-10 |
| TC-DATE-WEEK-003 | Week, anchor Sun 2026-06-07 | **Mon 2026-06-01 … Sun 2026-06-07** (Sunday belongs to prior Mon week) | AC-10 |
| TC-DATE-MONTH-001 | Month, anchor 2026-06-15 | **2026-06-01 … 2026-06-30** (30-day month) | AC-10 |
| TC-DATE-MONTH-002 | Month, anchor 2026-02-10 (non-leap **2026**) | **2026-02-01 … 2026-02-28** | AC-10 |
| TC-DATE-MONTH-003 | Month, anchor 2024-02-10 (leap) | **2024-02-01 … 2024-02-29** | AC-10 |
| TC-DATE-MONTH-004 | Month, anchor 2026-12-20 | **2026-12-01 … 2026-12-31** (year-end, no overflow into next year) | AC-10 |
| TC-DATE-WEEK-004 | Week, anchor 2026-12-31 (Thu) | crosses **year boundary**: Mon 2026-12-28 … Sun 2027-01-03 | AC-10 |
| TC-DATE-001 | `startOfDay`/`endOfDay` at anchor 2026-06-01 23:59 | start=00:00:00, end < next-day 00:00 (used for midnight Timer arming) | AC-16 |

### 3.7 `daysIn(DateRange) → List<DateTime>` incl. **DST** (zero-fill axis)

> Critical for chart gap-filling. Must yield **exactly the inclusive day count, none duplicated/skipped**,
> even across DST transitions (civil-date based, not 24h arithmetic). Tests pin a DST-observing zone in
> setUp (e.g. `America/New_York` semantics) and assert civil dates.

| TC ID | Given range | Then | AC |
|---|---|---|---|
| TC-DATE-DAYS-001 | 2026-05-26 … 2026-06-01 | **7** days, in order, no dupes | AC-10 |
| TC-DATE-DAYS-002 | 2026-06-01 … 2026-06-01 | **1** day (single-day range) | AC-10 |
| TC-DATE-DAYS-003 | 2026-06-01 … 2026-06-30 | **30** days | AC-10 |
| **TC-DATE-DST-001** | spring-forward week (e.g. 2026-03-08 in US) → Mon..Sun containing the lost hour | **exactly 7** civil days; each unique; no skipped/duplicated date despite 23h day | GAP-5/AC-10 |
| **TC-DATE-DST-002** | fall-back week (e.g. 2026-11-01 in US) → Mon..Sun containing the repeated hour | **exactly 7** civil days; no duplicate date despite 25h day | GAP-5/AC-10 |
| TC-DATE-DAYS-PROP-001 | random range len L ∈ [1,400] | returns **L** days, strictly increasing civil dates | AC-10 |

### 3.8 Streak (pure) — `currentStreak(List<DateOnly> distinctSortedDates, {required DateOnly today}) → int`

> "consecutive days **up to today** with ≥1 entry." Input is distinct entry dates (repo supplies them).
> Pure + clock-injected ⇒ deterministic.

| TC ID | Given dates (relative to today=2026-06-01) | Then | AC |
|---|---|---|---|
| **TC-STREAK-001** | {05-30, 05-31, 06-01} | **3** (today + 2 prior consecutive) | AC-20 |
| **TC-STREAK-002** | {05-30, 06-01} (gap on 05-31) | **1** (only today; streak broken before) | AC-20 |
| **TC-STREAK-003** | {05-30, 05-31} (today NOT logged yet) | **2** — define: streak counts the **most recent consecutive run ending yesterday** when today unlogged. **Spec decision: if today unlogged, streak = consecutive run ending *yesterday* (so "2"); chip copy "🔥 2 days".** Document precisely. | AC-20 |
| TC-STREAK-004 | {} (no entries ever) | **0** | AC-20 |
| TC-STREAK-005 | {06-01} only | **1** | AC-20 |
| TC-STREAK-006 | {05-25..05-31} 7-run, today unlogged | **7** (run ending yesterday) | AC-20 |
| TC-STREAK-007 | {04-01, 05-30, 05-31, 06-01} | **3** (ignores old isolated date) | AC-20 |
| TC-STREAK-PROP-001 | random consecutive run of length k ending today | returns **k** | AC-20 |

> **Decision flagged for Architector/AC:** TC-STREAK-003/006 encode "today-not-yet-logged ⇒ count run
> ending yesterday." Parent says "consecutive days up to today with ≥1 entry"; the natural reading when
> today is unlogged is the run ending yesterday (otherwise the streak appears to drop to 0 every morning
> until you read — bad UX). If product wants "0 until you log today," flip TC-STREAK-003→0 / -006→0.
> **This is the single semantic ambiguity in the streak spec — confirm before implementing.**

---

## 4. DAO / Repository Specs — in-memory Drift (real DB)

> Harness: `test/helpers/db_harness.dart` builds `AppDatabase(NativeDatabase.memory())`, asserts
> `PRAGMA foreign_keys` is ON, exposes seed helpers. Fresh DB per test; `tearDown` closes. Clock injected.

### 4.1 BookDao — CRUD

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| TC-DAO-B-001 | empty DB | `insert(bookDune)` | row exists, id assigned, defaults applied (author '', startPage 0, currentPage 0, finishedAt null) | SP-03 AC1 |
| TC-DAO-B-002 | 1 book | `getById(id)` | returns the book; `getById(999)` → null | SP-03 AC1 |
| TC-DAO-B-003 | 1 book | `update(title→"Dune (Deluxe)")` | persisted; other fields unchanged | AC-02 |
| TC-DAO-B-004 | 1 book | `delete(id)` | row gone; `watchActiveBooks` emits without it | AC-03 |
| TC-DAO-B-005 | mixed active+finished | `watchActiveBooks()` | emits only `finishedAt == null`; `watchAllBooks()` emits both | AC-04/12 |
| TC-DAO-B-006 | book | `setCurrentPage(id, 60)` | currentPage==60 persisted | AC-05 |

### 4.2 ReadingEntryDao — entries, upsert idempotency, aggregation

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| TC-DAO-E-001 | book, no entry | `upsertForDay(book, '2026-06-01', endPage 60, pagesRead 40)` | one row inserted | SP-03 AC2 |
| **TC-DAO-E-002 (idempotency)** | entry exists for (book,2026-06-01) | `upsertForDay` same day endPage 90, pagesRead 70 | **still exactly ONE row** for (book,date); values updated (UNIQUE(bookId,date) enforced) | SP-03 AC2 / GAP-6 |
| TC-DAO-E-003 | entries on 05-30(end 30),05-31 absent,06-01(end 60) | `latestEntryBefore(book,'2026-06-01')` | returns the **05-30** entry (most recent date < today) | AC-05 |
| TC-DAO-E-004 | no prior entry | `latestEntryBefore(book,'2026-06-01')` | **null** (caller falls back to startPage) | AC-06 |
| TC-DAO-E-005 | duplicate insert attempt same (book,date) via raw insert | insert | throws / conflict (UNIQUE constraint active) | SP-03 AC2 |

### 4.3 Aggregation (SUM / GROUP BY)

Seed (clock today=2026-06-01): bookA entries 05-31 pagesRead 20, 06-01 pagesRead 35; bookB entry 06-01 pagesRead 10.

| TC ID | Query | Then | AC |
|---|---|---|---|
| TC-DAO-AGG-001 | `sumPagesInRange('2026-06-01','2026-06-01')` (today) | **45** (35+10) | AC-08 |
| TC-DAO-AGG-002 | `sumByBookInRange(today,today)` | {bookA:35, bookB:10} | AC-11 |
| TC-DAO-AGG-003 | `sumByDateInRange('2026-05-26','2026-06-01')` | {05-31:20, 06-01:45}; other days absent (caller zero-fills) | AC-10 |
| TC-DAO-AGG-004 | `sumPagesInRange('2026-05-26','2026-06-01')` (week-ish) | **65** (20+45) | AC-10 |
| TC-DAO-AGG-005 | `sumByBookInRange('2026-05-26','2026-06-01')` | {bookA:55, bookB:10} | AC-11 |
| TC-DAO-AGG-006 | empty range '2026-04-01'..'2026-04-30' | sum **0**, maps empty (no nulls leak) | AC-10 |
| **TC-DAO-AGG-007** | after TC-DAO-E-002 multi-edit | period SUM counts the day **once** (70, not 40+70) | GAP-6 |

### 4.4 FK cascade

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-DAO-CASCADE-001** | bookA + 3 entries | `delete(bookA)` | all 3 entries **cascade-deleted** (FK ON DELETE CASCADE); no orphan rows | AC-03 |
| TC-DAO-CASCADE-002 | bookA(3 entries) + bookB(2 entries) | `delete(bookA)` | bookB's 2 entries **untouched** | AC-03 |

### 4.5 Reactivity (streams emit on writes)

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| TC-DAO-REACT-001 | listen `watchActiveBooks()` | insert a book | stream **emits** new list incl. it (expectLater emitsInOrder) | AC-09/NF3 |
| TC-DAO-REACT-002 | listen `watchEntriesInRange(today,today)` / sum stream | upsert today's entry | stream **emits** updated sum | AC-09 |
| TC-DAO-REACT-003 | listen active books | mark a book finished (currentPage=total) | active stream emits **without** it; finished stream emits **with** it | AC-12 |

### 4.6 Repository write-path (the heart — `BookRepositoryImpl.updateCurrentPage(bookId, newPage, today)`)

> Orchestrates: read `latestEntryBefore` → baseline (or startPage) → `ProgressEngine.pagesReadForDay` →
> upsert entry + set currentPage + set/clear finishedAt — **all in ONE `db.transaction`**.

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| TC-REPO-010 | bookMidStarted (start20,total352), no entry, today 06-01 | `updateCurrentPage(id, 60, 06-01)` | entry(06-01, endPage 60, pagesRead **40**); book.currentPage 60; finishedAt null | AC-05 |
| TC-REPO-011 | continuing: entry 06-01 endPage 60 | `updateCurrentPage(id, 55, 06-01)` (correction down, same day) | entry upserted endPage 55, pagesRead **35** (max(0,55−20)); **still 1 row**; currentPage 55 | AC-13/17 |
| TC-REPO-012 | bookMidStarted, first read AT start | `updateCurrentPage(id, 20, 06-01)` | pagesRead **0** (baseline not counted); currentPage 20 | AC-06 |
| TC-REPO-013 | entries 05-31 endPage 100 (baseline becomes 100) | `updateCurrentPage(id, 130, 06-01)` | baseline = **100** (latest before today), pagesRead **30** | AC-05 |
| TC-REPO-020 | bookA + bookB | update each on 06-01 (A+35, B+10) | independent entries; today sum 45 | AC-07 |
| **TC-REPO-030 (finish)** | bookShort (total112), currentPage 100, today | `updateCurrentPage(id, 112, today)` | finishedAt **set** (== injected now); currentPage 112; isFinished true; appears in finished stream | AC-12/17 |
| **TC-REPO-031 (un-finish / F2)** | bookShort finished (finishedAt set, currentPage 112) | `updateCurrentPage(id, 100, today)` (correct below total) | finishedAt **== null** (cleared); currentPage 112? **NO** — invariant: currentPage = max(start, latest endPage)=100; book back in **active** stream | **AC-12/17/F2** |
| TC-REPO-032 (finish idempotent) | finished book (finishedAt = t0) | `updateCurrentPage(id, 112, t1>t0)` again at/over total | finishedAt **stays t0** (`existing ?? now` keeps original) | AC-17 |
| **TC-REPO-040 (atomic happy)** | book + clock | `updateCurrentPage` | entry row AND book row both reflect the write (one consistent state) | AC-17/F1 |
| **TC-REPO-041 (atomic rollback / F1)** | book; inject failure on the **2nd** write (book update) inside the txn | `updateCurrentPage` throws | **NO entry row written** AND **book.currentPage unchanged** (full rollback); error surfaced as `DatabaseFailure` (typed) not raw Drift | **AC-17/F1** |
| TC-REPO-INV-001 | any sequence of updates | after each | assert invariant `currentPage == max(startPage, latestEndPage)` holds | AC-17 |

### 4.7 DB-open failure + migrations

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-DAO-OPEN-001 (F4)** | a corrupt/unopenable DB file (or forced open exception) | construct/open `AppDatabase` | throws **`DatabaseOpenException`** (named), not a raw/uncaught error; no silent crash | **AC-18/F4** |
| TC-DAO-OPEN-002 | healthy DB | open | opens cleanly; schemaVersion == 1 | AC-18 |
| TC-DAO-MIG-001 | open a v1 DB | run MigrationStrategy | tables exist; FKs ON; empty `onUpgrade` no-ops without error (pattern established) | SP-03 (migrations) |

### 4.8 Statistics repository

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| TC-REPO-STAT-001 | seeded entries | `watchTodayTotal(today)` | stream of today's SUM; emits on write | AC-08/09 |
| TC-REPO-STAT-002 | seeded entries | `seriesForPeriod(Day, anchor)` | per-day map within range; gaps left to caller via daysIn | AC-10 |
| TC-REPO-STAT-003 | seeded entries | `breakdownForPeriod(Week, anchor)` | per-book SUM in week | AC-11 |
| TC-REPO-STAT-004 | distinct entry dates | `streakDates()` / `currentStreak(today)` | feeds pure streak fn; returns correct N | AC-20 |

---

## 5. Bloc Specs — `bloc_test` (mock repos, fake clock, controllable streams)

> Pattern: mock repository returns a test `StreamController`; assert state sequence with `expect:`/`verify:`.
> All states **`Equatable`** (TC-BLOC-EQ-001 spot-checks equality/`props`). `registerFallbackValue` in `setUpAll`.

### 5.1 BooksCubit (subscribes to active + finished streams)

| TC ID | Given (mock repo) | Act | Expect states | AC |
|---|---|---|---|---|
| TC-BLOC-BOOKS-001 | watchActiveBooks → [] ; finished → [] | subscribe | [Loading, Loaded(active:[], finished:[])] → empty-state flag true | AC-04 |
| TC-BLOC-BOOKS-002 | active → [dune, sapiens] | subscribe | [Loading, Loaded(active:[dune,sapiens])] | AC-04/07 |
| TC-BLOC-BOOKS-003 (live) | active controller seeded [dune], then push [dune,sapiens] | subscribe, add | emits Loaded([dune]) then Loaded([dune,sapiens]) (**reactive**) | AC-09 |
| TC-BLOC-BOOKS-004 | active→[dune], finished→[animalFarm] | subscribe | Loaded(active:[dune], finished:[animalFarm]) (sectioning data) | AC-12 |
| TC-BLOC-BOOKS-005 | stream emits error | subscribe | Loaded→Error(friendly) or Error state; no crash | AC-18 (graceful) |
| TC-BLOC-BOOKS-006 | delete success | `delete(id)` | calls `repo.delete(id)` once; list updates via stream | AC-03 |

### 5.2 BookFormCubit (add/edit; validation via shared `isValidPage`)

| TC ID | Given | Act | Expect | AC |
|---|---|---|---|---|
| TC-BLOC-FORM-001 | new form | submit {title:"Dune",author:"",total:412,start:0} | validates OK → repo.insert called → success state | AC-01 |
| **TC-BLOC-FORM-002** | new | submit {title:"" …} | **ValidationFailure(title required)**; repo.insert **NOT** called | AC-01 |
| **TC-BLOC-FORM-003** | new | submit {total:0} | invalid (total>0 required); inline error; no insert | AC-01 |
| **TC-BLOC-FORM-004** | new | submit {total:-5} | invalid; no insert | AC-01 |
| **TC-BLOC-FORM-005** | new | submit {total:300, start:301} | invalid (start∉[0,total] via `isValidPage`); no insert | AC-01 |
| **TC-BLOC-FORM-006** | new | submit {total:300, start:-1} | invalid; no insert | AC-01 |
| TC-BLOC-FORM-007 | new | submit {total:300, start:300} | **valid** (start may equal total); insert called | AC-01 |
| TC-BLOC-FORM-008 | field-level | change title→valid then total→0 | per-field error state for total only | AC-01 |
| TC-BLOC-FORM-010 (edit) | seed existing book | submit edited {title} | repo.update called with merged book; success | AC-02 |
| TC-BLOC-FORM-011 (edit) | seed existing | submit invalid edit | ValidationFailure; repo.update NOT called | AC-02 |
| TC-BLOC-FORM-012 | repo.insert throws DatabaseFailure | valid submit | emits failure state (typed, friendly); no crash | AC-18 |

### 5.3 ProgressUpdateCubit (set current page = P; uses `isValidPage` + repo.updateCurrentPage; emits pagesReadToday)

| TC ID | Given (book start20/total300, clock 06-01) | Act | Expect | AC |
|---|---|---|---|---|
| TC-BLOC-UPD-001 (up) | repo.updateCurrentPage(60) → returns pagesReadToday 40 | `setPage(60)` | [Submitting, Success(pagesReadToday:40)] ; repo called with (id,60,06-01) | AC-05 |
| **TC-BLOC-UPD-002 (correction)** | prior 60; repo for (55) returns 35 | `setPage(55)` | Success(pagesReadToday:35); never negative | AC-13 |
| **TC-BLOC-UPD-003 (finish+undo)** | repo for (300) marks finished | `setPage(300)` | Success(finished:true) → UI shows "Marked finished — Undo"; **`undo()`** calls repo.updateCurrentPage(prevPage) → un-finished | AC-12 |
| **TC-BLOC-UPD-004 (invalid, no clamp)** | — | `setPage(301)` | **ValidationFailure**; repo.updateCurrentPage **NOT** called (no silent clamp) | AC-05 |
| TC-BLOC-UPD-005 (invalid below start) | — | `setPage(19)` | ValidationFailure; repo not called | AC-05 |
| TC-BLOC-UPD-006 (repo failure) | repo throws DatabaseFailure | `setPage(60)` | failure state; no crash | AC-18 |
| TC-BLOC-UPD-007 (+1 quick) | currentPage 60 | `incrementPage()` | setPage(61) path; Success | AC-05 |

### 5.4 TodayTotalCubit (app-wide; watches today sum; resume + midnight Timer; cancel-before-resubscribe)

> Lazy singleton. Clock injected (`DateTime Function()`), `Timer`/lifecycle injected/faked. The midnight
> rollover is the **F3 critical** test.

| TC ID | Given | Act | Expect | AC |
|---|---|---|---|---|
| TC-BLOC-TODAY-001 | repo.watchTodayTotal(06-01) → 45 | construct | state.todayTotal == **45** | AC-08 |
| TC-BLOC-TODAY-002 (live) | controller seeded 40 then push 50 | construct, add 50 | emits 40 then **50** (live after a page update) | AC-09 |
| **TC-BLOC-TODAY-003 (resume)** | clock 06-01 → total 45; advance clock to 06-02; repo for 06-02 → 0 | fire `AppLifecycleState.resumed` | **re-derives for 06-02**: cancels old sub, re-subscribes to `watchTodayTotal(06-02)`, emits **0** | AC-16 |
| **TC-BLOC-TODAY-004 (foreground midnight / F3)** | clock 06-01 23:59; total 45; **never backgrounded** | advance fake clock past midnight + fire the armed midnight **Timer** | re-derives for 06-02 → **0**; re-arms next-midnight Timer | **AC-16/F3** |
| **TC-BLOC-TODAY-005 (no sub stacking)** | trigger rollover twice | resume + timer back-to-back | `_sub?.cancel()` awaited each time → **exactly one** active subscription (verify no duplicate emissions / cancel called) | AC-16 |
| TC-BLOC-TODAY-006 (timer arming) | construct at 06-01 09:00 | — | Timer scheduled for **next local midnight** (assert duration ~ to 06-02 00:00), not a fixed 24h | AC-16 |
| TC-BLOC-TODAY-007 (close) | construct | `close()` | Timer cancelled + sub cancelled (no leak / no callback after close) | AC-16 |

### 5.5 StatisticsCubit (selected Period; total + zero-filled series + per-book breakdown + streak)

| TC ID | Given (clock 06-01) | Act | Expect | AC |
|---|---|---|---|---|
| TC-BLOC-STAT-001 | repo series for Day → {05-31:20,06-01:45} | construct (default Day) | state has **7-day zero-filled** series: 05-26..05-30 = 0, 05-31=20, 06-01=45; total(today)=45 | AC-08/10 |
| TC-BLOC-STAT-002 (switch) | Week sum 65 | `selectPeriod(Week)` | re-queries; state.period=Week, total=65, series=Mon..Sun zero-filled | AC-10 |
| TC-BLOC-STAT-003 (month) | Month sum | `selectPeriod(Month)` | re-queries month bucketing; series covers month days/weeks | AC-10 |
| TC-BLOC-STAT-004 (breakdown) | breakdown {bookA:35,bookB:10} | construct Day | state.breakdown sorted desc [bookA:35, bookB:10]; shares computed | AC-11 |
| **TC-BLOC-STAT-005 (no negative)** | a corrected book contributes 0 | construct | no bar/total negative; zero rendered as 0 | AC-13 |
| **TC-BLOC-STAT-006 (streak)** | streakDates → {05-30,05-31,06-01} | construct | state.streak == **3** | AC-20 |
| TC-BLOC-STAT-007 (live) | series controller pushes new entry | add | series/total re-emit (reactive) | AC-09 |
| TC-BLOC-STAT-008 (empty) | all queries empty | construct | total 0, series all-zero, breakdown [], empty-flag true | AC-10/“zero states” |

### 5.6 Equatable contract

| TC ID | Then | AC |
|---|---|---|
| TC-BLOC-EQ-001 | for each cubit state class: two instances with same fields are `==` and share `hashCode`; differing field → `!=`; `props` lists all fields (no missing field that would cause stale-state bugs) | AC-NF3 |

---

## 6. Widget Specs — `flutter_test` (`pumpApp` helper; mock cubits or seeded fakes)

> Use `Key`s on interactive widgets for stable selectors. Pump in both light and dark where styling matters.
> No business math in widgets — assert rendering + interaction callbacks only.

### 6.1 Design atoms (`core/widgets`)

| TC ID | Widget | Then | AC |
|---|---|---|---|
| TC-WID-STAT-001 | StatTile | renders given value + label (e.g. "45" / "pages today") | AC-08/NF1 |
| **TC-WID-STAT-002 (a11y/scale)** | StatTile w/ `statHeadline` | at **`textScaleFactor: 2.0`** renders with **no overflow** (no `RenderFlex overflow`); wraps/ellipsizes | SP-02/AC-NF1 |
| TC-WID-EMPTY-001 | EmptyState | renders icon+title+subtitle; optional CTA tappable fires callback | AC-04 |
| **TC-WID-EMPTY-002 (first-run copy)** | EmptyState (Books) | shows **"Add your first book"**; (Stats) shows **"Log some pages to see your stats."** | SP-07 |
| TC-WID-PROG-001 | ProgressBar | value 0.5 → renders half; 0.0 and 1.0 boundaries render without error | AC-04 |
| **TC-WID-STREAK-001** | StreakChip | given count 3 → renders "🔥 3 days" (or themed); count 0 → renders/hidden per spec | AC-20 |
| TC-WID-THEME-001 | atoms gallery | each atom builds under `AppTheme.light` **and** `AppTheme.dark` without exception | AC-NF1 |
| **TC-WID-CONF-001** | `confirmDestructive(context,…)` | tapping **Confirm** completes future **true** | AC-03 |
| **TC-WID-CONF-002** | `confirmDestructive` | tapping **Cancel** / dismiss completes future **false** (no destructive action when false) | AC-03 |

### 6.2 Books feature widgets

| TC ID | Widget | Then | AC |
|---|---|---|---|
| TC-WID-TILE-001 | BookTile (active) | shows title, author, **progress %**, "current/total" (e.g. 60/300), "read today" chip when >0 | AC-04 |
| TC-WID-TILE-002 | BookTile | "read today" chip **absent/zero** when no reading today | AC-04 |
| TC-WID-TILE-003 | BookTile (finished) | shows **finished badge** (check); rendered in finished section | AC-12 |
| **TC-WID-EDIT-001** | ProgressEditor | entering a valid page + Save fires `onSave(page)`; "+1" increments field | AC-05 |
| **TC-WID-EDIT-002 (no silent clamp)** | ProgressEditor | entering **301** (>total 300) → shows **inline validation error**, does **NOT** clamp to 300, does **NOT** call onSave | AC-05 |
| TC-WID-EDIT-003 | ProgressEditor | keyboard "done"/submit triggers save when valid | AC-05 |
| **TC-WID-FORM-001** | BookFormFields | submitting empty title shows inline "required" error | AC-01 |
| **TC-WID-FORM-002** | BookFormFields | total=0 and start>total each show field error; submit blocked | AC-01 |

### 6.3 Statistics feature widgets

| TC ID | Widget | Then | AC |
|---|---|---|---|
| **TC-WID-CHART-001** | PeriodBarChart | given 7-day series incl. **zero days** → renders **7 bars** (zero-days present as empty/zero bars, axis continuous) | AC-10 |
| TC-WID-CHART-002 | PeriodBarChart | empty series → renders **friendly empty message**, no exception | AC-10 |
| **TC-WID-CHART-003 (a11y)** | PeriodBarChart / headline | `Semantics(label:"Today: N pages")` present on headline; chart has textual per-book summary fallback (screen-reader reachable) | SP-06 a11y |
| TC-WID-SEL-001 | PeriodSelector | tapping Week fires `onChanged(Period.week)`; selected segment reflects state | AC-10 |
| TC-WID-BRK-001 | PerBookBreakdown | renders rows {title, pages, share bar}; sorted desc; empty → nothing/empty msg | AC-11 |

### 6.4 App shell / router

| TC ID | Widget | Then | AC |
|---|---|---|---|
| **TC-WID-SHELL-001** | HomeShell app bar | renders today-total as a **non-interactive label** "Today" + value + "pages today" subtitle (0 reads intentionally) | AC-08 |
| TC-WID-SHELL-002 (live) | HomeShell w/ TodayTotalCubit seeded 40 → push 50 | app bar text updates 40→**50** | AC-09 |
| **TC-WID-SHELL-003 (recovery / F4)** | shell given DB-open-failure state | renders **recovery screen** (not normal shell, not a crash) | AC-18 |
| TC-WID-ROUTE-001 | router | `/` → HomeShell; `/book/new` → form; `/book/:id` → detail; `/book/:id/edit` → form(edit); `/settings` → settings | AC-NF2 |
| TC-WID-ROUTE-002 | router | unknown route `/nope` → **fallback/404** screen | SP-07 |
| TC-WID-NAV-001 | shell tabs | switch Books ↔ Stats works; FAB on Books → `/book/new` | SP-07 |

---

## 7. Integration Golden Flow — `integration_test/app_test.dart` (TC-INT-001)

> **One** end-to-end script, real Drift, real navigation, **injected fixed clock** via a test entrypoint
> (`app.main()` variant that registers a fake `Clock` in get_it so "today" is deterministic). Uses
> `Key`s for stable selectors and `pumpAndSettle()` after each action. Network assumed off (offline app).
> Numbers are the **parent-mandated** values.

**TC-INT-001 — golden flow (covers AC-01,04,05,06,07,08,09,10,11,12,13,14,19):**

| Step | Action | Assert |
|---|---|---|
| 1 | Launch app (empty DB) | **empty state** on Books ("Add your first book"); app-bar today-total shows **0** "pages today" | AC-08 |
| 2 | Add Book #1: title, author, **total 300, start 20** → Save | book appears in active list; progress reflects start (0% read since current==start); finished badge absent | AC-01/06 |
| 3 | Open detail → set current page **60** → Save | "▲ 40 pages today" feedback; app-bar today-total = **40**; book shows 60/300 | AC-05/08 |
| 4 | Add Book #2; log **+10** pages | app-bar today-total = **50** (40+10) | AC-07/08/09 |
| 5 | Correct Book #1 to page **55** | app-bar today-total = **45** (35+10, **no negative**); book shows 55/300 | AC-13 |
| 6 | Go to Stats, **Day** view | today total **45**; chart shows today's bar = 45 (+ zero bars for prior days); per-book breakdown **35 + 10** | AC-10/11 |
| 7 | Finish a book: set Book #2 page = its total | snackbar **"Marked finished — Undo"**; book moves to **Finished** section; **tap Undo** → returns to active, finishedAt cleared, still counted in stats history | AC-12 |
| 8 | **Backup round-trip:** Settings → **Export** (capture JSON/file) → **Import "replace"** with that file (after a wipe path) | after import, **books + today total + finished + streak identical** to pre-export; import recomputed deltas (currentPage/finishedAt invariants intact) | **AC-19** |
| 9 | **Kill & relaunch** app | all data **persisted** (books, entries, today total as of same injected clock) — Drift survived restart | AC-14 |

> Notes for implementers: expose `Key('today_total')`, `Key('book_form_title')`,
> `Key('book_form_total')`, `Key('book_form_start')`, `Key('progress_editor_field')`,
> `Key('progress_save')`, `Key('finish_undo')`, `Key('export_btn')`, `Key('import_btn')`,
> `Key('confirm_replace')`, `Key('tab_stats')`, `Key('period_day')`. The fixed clock must be the
> **same instant** before and after the relaunch so step 9's "today" matches.
> For step 8's "wipe then import," prefer driving the in-app replace-import (which wipes inside the
> import txn) so the test stays a real user flow rather than reaching into the DB.

---

## 8. QA Pass Plan (SP-08 deliverable)

> Run after the suite is green (Wave 6). Methodical, AC-by-AC, using the project taxonomy + rubric.
> Code-based + integration (no browser; this is a mobile app — exercise via widget/integration tests,
> emulator run, and static checks).

### 8.1 AC-by-AC QA checklist (pass/fail per AC)

For **each** AC-01..AC-20 + AC-NF1..NF6: mark `PASS` only if its mapped TC(s) (§2) are green **and** a
manual emulator sanity check confirms the user-visible behaviour. Record evidence (test name / screenshot).

Critical manual sanity checks (beyond automated):
- Light **and** dark theme visual scan (AC-NF1) — contrast, no clipped text, 48dp targets.
- `textScaleFactor 2.0` on the two screens — no overflow (AC-NF1; complements TC-WID-STAT-002).
- Today-total reads as intentional `0` on first run (AC-08).
- Offline: airplane mode → app fully functional (AC-15).

### 8.2 Issue taxonomy + severity (per `skills/testing/issue-taxonomy.md`)

Classify every finding by **Category** (Visual/UI · Functional · UX · Content · Performance ·
Console/Errors · Accessibility) and **Severity** (critical · high · medium · low). Document with the
standard format (Location / Category / Problem / Repro / Expected / Actual / Evidence).

Mobile-specific Console/Errors mapping: treat Flutter **red-screen / uncaught exceptions / `RenderFlex`
overflow / failed assertion / unhandled `Future` error** as the "Console" category.

### 8.3 Health score (per `skills/testing/health-score-rubric.md`)

Compute weighted score (Console 15 · Links 10 · Visual 10 · Functional 20 · UX 15 · Performance 10 ·
Content 5 · Accessibility 15). "Links" → for an offline app, repurpose as **navigation/deep-link
integrity** (routes resolve, no dead ends; TC-WID-ROUTE-*). Report:
`Health Score: XX/100` + category breakdown + Top-3-to-fix + SHIP / FIX FIRST / BLOCKED.

### 8.4 Self-regulation (WTF-likelihood)

Per rubric §Self-Regulation: re-evaluate every 5 issues; **stop & report if WTF > 20%**; hard cap 50.

### 8.5 Fix loop (max 3 attempts → escalate)

```
for each failing AC / issue (severity order: critical → high → medium → low):
    1. locate source (grep symbol / component)
    2. route to owning worker:
         engine/date/streak math      → flutter-developer (SP-04)
         DAO/repo/txn/DB-open          → flutter-developer (SP-03)
         cubit logic                   → flutter-developer (SP-05/06)
         widget/shell/router           → flutter-developer (SP-05/06/07)
         backup serialize/import       → flutter-developer (SP-10)
         theme/atom/a11y               → designer/flutter-developer (SP-02)
    3. apply minimal fix; re-run mapped TC(s) + `flutter analyze`
    4. if green → mark verified; if regression → revert immediately
    5. if still failing after 3 attempts → ESCALATE to Architector with diagnosis
```

### 8.6 QA report shape (final SP-08 output)

```
## QA Report — ReadLog MVP
Scope: full app | Tier: Standard | Health Score: XX/100
AC matrix: [AC-01 PASS … AC-NF6 PASS]   (any FAIL listed with issue refs)
Issues: critical/high/medium/low counts + documented list
Top 3 to fix · Recommendation: SHIP / FIX FIRST / BLOCKED
Coverage: core/progress XX% , core/utils XX% (gate ≥90%)
flutter analyze: 0 issues | flutter test: N passed | integration: green on emulator
grep clamp definitions: 1 (AC-NF5 ✔)
```

---

## 9. Edge-Case & Failure-Mode Registry (the 4 critical gaps + key extras)

| Ref | Failure mode | Why it bites | TC(s) | Verdict gate |
|---|---|---|---|---|
| **F1** | Non-atomic two-table write → entry written but book not (or vice-versa) on kill/error → desync | Wrong today-total / progress; silent corruption | **TC-REPO-040 (atomic happy), TC-REPO-041 (rollback on 2nd-write failure)** + TC-REPO-INV-001 | must be GREEN before ship |
| **F2** | `finishedAt` not **cleared** on downward correction → "stuck finished" book | Corrected book wrongly stays in Finished, drops from active | **TC-REPO-031 (un-finish)** + TC-BLOC-UPD-003 + TC-INT-001(step7 Undo) | must be GREEN |
| **F3** | Day rollover only on resume → app **foregrounded** across midnight shows yesterday's total | Headline metric wrong overnight | **TC-BLOC-TODAY-004 (foreground midnight Timer)** + -005 (no stacking) + -006 (arming) | must be GREEN |
| **F4** | Corrupt/unopenable DB on launch → uncaught crash | App won't start; looks like data-loss to user | **TC-DAO-OPEN-001 (`DatabaseOpenException`)** + TC-WID-SHELL-003 (recovery screen) | must be GREEN |
| GAP-5 | DST week → `daysIn` skips/dupes a day | Chart axis wrong twice a year | **TC-DATE-DST-001/002** | GREEN |
| GAP-6 | Multi-edit same day → duplicate (book,date) rows / double-count | Inflated stats | **TC-DAO-E-002 + TC-DAO-AGG-007 + TC-REPO-011** | GREEN |
| AC-19 | Backup not lossless / import trusts bad deltas | Restore corrupts history | **TC-BAK-001..004 + TC-INT-001(step8)** | GREEN |
| AC-20 | Streak miscount (esp. today-unlogged) | Misleading chip | **TC-STREAK-001..007** (note §3.8 semantic decision) | GREEN (after decision) |
| AC-NF5 | Duplicated clamp rule drifts | Two definitions disagree → subtle bugs | **TC-NF-005 (grep == 1)** | GREEN |

---

## 10. Backup specs detail (SP-10 / AC-19)

> File under test: `core/backup/backup_model.dart`, `features/backup/data/backup_service.dart`.

| TC ID | Given | When | Then | AC |
|---|---|---|---|---|
| **TC-BAK-001 (round-trip model)** | a `BackupModel` w/ 2 books + N entries | `toJson` then `fromJson` | deep-equal to original (lossless serialization) | AC-19 |
| TC-BAK-002 (envelope) | export | inspect JSON | has `{schemaVersion, exportedAt, books:[…], readingEntries:[…]}`; schemaVersion == 1 | AC-19 |
| **TC-BAK-003 (version reject)** | JSON w/ schemaVersion 999 | `importAll` | throws **`BackupVersionException`** (graceful), no DB mutation | AC-19/SP-10 AC4 |
| TC-BAK-004 (malformed) | corrupt/missing-field JSON | `importAll` | typed failure, no partial write | AC-19 |
| **TC-BAK-SVC-001 (recompute on import)** | import books w/ raw pages but **wrong/blank pagesRead deltas** | `importAll(replace)` | `pagesRead`, `currentPage`, `finishedAt` **recomputed via ProgressEngine** (not trusted from file); invariants hold | AC-19/SP-10 AC3 |
| **TC-BAK-SVC-002 (transactional replace)** | replace import; inject failure mid-insert | `importAll(replace)` | **rollback** — DB left in pre-import state (no partial wipe) | SP-10 AC5 |
| TC-BAK-SVC-003 (full round-trip w/ DB) | seed DB → export → wipe → import | compare | books + entries + today total + finished + streak **identical** | AC-19 |

---

## 11. Static / Non-functional & meta TCs

| TC ID | Check | How | AC |
|---|---|---|---|
| TC-NF-001 (offline) | no networking/auth deps in runtime | inspect `pubspec.yaml` deps = {flutter_bloc, equatable, get_it, go_router, drift, fl_chart, intl, share_plus, file_picker, path_provider…}; **no http/dio/firebase/auth**; integration runs offline | AC-15 |
| TC-NF-002 (DI) | get_it resolves `AppDatabase`, DAOs, repos as **singletons**; `TodayTotalCubit` lazy singleton | unit test on `configureDependencies()` then `getIt<…>()` identity | AC-NF2 / SP-03 AC5 |
| **TC-ENG-NF-003 (purity)** | `progress_engine.dart` + `date_range.dart` have **no** `package:flutter` / `package:drift` imports | static assertion test (read file / analyzer rule) | SP-04 AC3 |
| TC-NF-004 (analyze) | `flutter analyze` → **0 issues** | CI command in SP-08 | AC-NF5 |
| **TC-NF-005 (single clamp)** | exactly **ONE** definition of the day-delta `max(0, …)` clamp in `lib/` | `grep -rn "max(0," lib/` → 1 hit (in ProgressEngine) | AC-NF5 |
| TC-NF-006 (build) | `flutter build apk --debug` succeeds | SP-08 build step | AC-NF6 |
| TC-NF-EQ (states) | see TC-BLOC-EQ-001 | — | AC-NF3 |

---

## 12. Conflict Analysis (test-first → existing tests)

- **Existing tests affected:** project is greenfield. SP-01 adds **one** smoke test (`ReadLogApp` builds).
  These specs **supersede/expand** that smoke test (it survives as TC-equivalent under `app/`); no conflict.
- **Expected breakage:** none (no prior behaviour to break — tests are written test-first to define behaviour).
- **Unexpected breakage:** none.
- **Verdict: CLEAR.** No existing test collides; placement (§1.5) mirrors `lib/`, consistent with the
  flutter-testing skill's `test/feature/<feature>/{bloc,data,widget}` convention adapted to the project's
  feature-first tree.

### Open decisions surfaced for the Architector (do not block spec; confirm at implement)
1. **Streak when today unlogged** (§3.8 / TC-STREAK-003/006): spec = "count run ending yesterday." Flip to 0 if product disagrees.
2. **`progressPercent` return type** (§3.3): spec = int 0..100. If double fraction, contract (clamp + zero-guard) unchanged.
3. **`isFinished(0,0)`** (§3.4 TC-ENG-FIN-005): documented as `true`; 0-page books blocked at form (AC-01) so unreachable in practice.
4. **"Day" stats bucketing** (§3.6 TC-DATE-DAY-001): spec = last-7-days window with today=end (matches SP-06 "Day view → last 7 days"). Confirm vs. single-day.

---

## 13. Summary counts

| Suite | TCs (approx) |
|---|---|
| Unit — ProgressEngine | 8 |
| Unit — dailyTotal | 4 |
| Unit — progressPercent | 8 |
| Unit — isFinished | 5 |
| Unit — isValidPage | 9 |
| Unit — date_range | 11 |
| Unit — daysIn (incl. DST) | 6 |
| Unit — streak | 8 |
| DAO — BookDao | 6 |
| DAO — ReadingEntryDao | 5 |
| DAO — aggregation | 7 |
| DAO — cascade | 2 |
| DAO — reactivity | 3 |
| Repo — write path (incl. atomic/finish/unfinish) | 11 |
| DAO — DB-open + migration | 3 |
| Repo — statistics | 4 |
| Bloc — Books | 6 |
| Bloc — Form | 11 |
| Bloc — ProgressUpdate | 7 |
| Bloc — TodayTotal | 7 |
| Bloc — Statistics | 8 |
| Bloc — Equatable | 1 |
| Widget — atoms | 9 |
| Widget — books | 7 |
| Widget — statistics | 5 |
| Widget — shell/router | 6 |
| Backup | 7 |
| Static / NF / meta | 7 |
| Integration | 1 (9-step golden flow) |
| **Total** | **~190 TCs** across 1 integration flow + full unit/bloc/widget/dao coverage |

> Highest-leverage, must-be-GREEN-before-ship: **TC-ENG-001..006, TC-ENG-PCT-006 (zero-guard),
> TC-REPO-040/041 (F1 atomic), TC-REPO-031 (F2 un-finish), TC-BLOC-TODAY-004 (F3 midnight),
> TC-DAO-OPEN-001 (F4), TC-DATE-DST-001/002, TC-DAO-E-002/AGG-007 (idempotency), TC-BAK-SVC-001/002,
> TC-STREAK-001..003, TC-NF-005 (one clamp).**
