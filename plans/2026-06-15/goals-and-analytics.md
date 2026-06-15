---
name: goals-and-analytics
status: done
created: 2026-06-15
owner: musa
supersedes: plans/2026-06-11/habits-simplification.md
---

# ReadLog — Reading Goals + Statistics Analytics Refactor

## Goal
Replace the auto-derived **Habits** feature with a single, simpler **reading Goal**
whose daily achievement is shown as marks on the statistics calendar, and refactor
the tracking/analytics screen so **Day = a full month calendar**, **Week = ~3 months
of weeks with weekly totals**, and **Month = 12 months with monthly totals**. Drop the
per-day bar chart. The headline "pages read today" and all reading data/math are
unchanged — this is a presentation + (small) data-model change, not new reading math.

> Why this is sound (both reviews agree): today's "habits" are already *auto-derived
> from reading* (no check-in), so a count-habit was just "a daily pages target drawn as
> a ✓/✗ grid." A single Goal surfaced on the existing stats calendar collapses a whole
> feature (nav tab, 3 cubits, detail/form pages, ~17 test files, the `Habits` table)
> while keeping every reading query + `ProgressEngine`. "Goal met on day D" is exactly
> the old `HabitEngine.isMet` count rule (`dayTotal ≥ target`).

## Q&A (owner decisions, 2026-06-15)
1. **Goal scope** → *Single daily goal only for now, but architect so it can later
   expand to weekly + monthly.* → Goals stored in a `Goals` table **keyed by `period`**
   (`'daily'` is the only row built now). **Honest scope note (CEO S1):** the `period`
   column makes the *storage* extensible (weekly/monthly = future rows, no migration),
   but the weekly/monthly *logic* — a period-aware `isMet`, week/month marking, a
   different "to-go" nudge — is **future work, not bought now**. Only daily setup ships.
2. **Months view** → **12 months** (rolling year ending the current month), each cell
   shows its total.
3. **Bar chart** → **Replace** `PeriodBarChart` with the new calendar/week/month views.
   Keep the per-book breakdown list.
4. **Habits** → **Full remove + DROP the `Habits` table** (v7→v8 destructive migration).
   Existing habit definitions discarded (reading-derived stats unaffected).

### Defaults chosen post-review (flagged for owner — object at approval if wrong)
- **D-FUTURE — navigation clamps at the present:** no paging into empty future
  months/windows; "next" is disabled once the window reaches the current period.
  (CEO G1 / Eng — keeps "rolling 12 months ending this month" honest.)
- **D-EMPTY — the calendar always renders:** with no reading yet, the Day view shows a
  real all-zero month (not the `EmptyState.stats()` placeholder). A calendar is
  meaningful at zero; a bar chart isn't — that's *why* we're switching. The per-view
  `isEmpty` short-circuit is revisited so only week/month views (or per-book) may show
  an empty hint. (CEO R3.)
- **D-NUDGE — the optional "X pages to go today" nudge** (if it ships, Stage 3,
  non-blocking) routes to the **Books** tab via a retained lightweight tab-switch
  callback. (CEO G3.)
- **D-GOAL-MET tri-state survives the lift:** the month-calendar must carry the
  **"today is never ✗"** tri-state rule AND the per-cell Semantics labels from the old
  `HabitHistoryGrid`, not just its weekday alignment. (CEO G4.)

### Working assumptions (stated; correct if wrong)
- Goal is **optional**: no goal set → calendar shows page counts with **no marks**.
- "Met" for day D = `dayTotal(D) ≥ dailyTarget` (the single `GoalEngine.isMet`).
- Day cells show the **page count AND** a tri-state mark (met ✓ / today-not-yet
  **neutral** / past-miss ✗).
- Goal setup lives in the **Tracking** tab (an edit sheet). Nav drops to **2 tabs**
  (Books · Tracking). The "Stats" tab is renamed **Tracking**.
- Headline "pages today" + its midnight rollover (`TodayTotalCubit`) are **untouched**.
- The app is **unpublished / single-user** (owner), so silently discarding any existing
  habit target on v7→v8 is acceptable — no habit→goal carry-over step (CEO G5).

## Architecture decisions
- **Goals live inside the `statistics` feature** (`features/statistics/{domain,data,
  presentation}`), NOT a new top-level feature — folding in avoids a cross-feature
  import (the calendar widget needs goal-met flags; "no cross-feature imports" is a hard
  rule). Confirmed by both reviews (Eng A2). `statistics/domain` is already covered by
  the Drift-free purity grep gate, so `goal.dart`/`goal_engine.dart` stay framework-free
  automatically.
- **Goal persistence via `GoalDao` in `core/database`** (DAOs are core).
- **Goal methods fold into the EXISTING `StatisticsRepository`** — `watchDailyGoal()`,
  `setDailyGoal(int)`, `clearDailyGoal()`, and the per-day **goal-met** derivation —
  rather than a separate `GoalRepository` interface (resolves CEO S2 "fewer interfaces"
  with Eng A2 "derivation belongs in a repository": one repository satisfies both).
- **`GoalEngine.isMet(int targetPages, int dayTotal) => dayTotal >= targetPages`** is the
  **single** definition of "met" (replaces the deleted `HabitEngine.isMet`). Kept as a
  named static even though trivial — grep-gated to exactly one definition; inlining a
  bare `>=` in the repo would defeat AC-G3 (Eng A1). The grep gate **relocates** to
  `test/features/statistics/...` and path-asserts `goal_engine.dart`.
- **Reuse, don't rebuild:** per-day totals from `ReadingEntryDao.sumByDateInRange` /
  `watchSumByDateInRange`; zero-fill via `zeroFillByDate`; streak via
  `ProgressEngine.currentStreak`; date stepping via `DateRange.daysIn` (DST-safe).
- **Week/month totals are folded from the per-day series in pure helpers** (`weeksIn`/
  `monthsIn` + a fold) — one query path, no new SQL GROUP BY, DST-safe; consistent with
  conventions (folding a per-day series is not a "business rule") and trivial in size
  (≤365 day-rows). Both reviews endorse this (Eng D1).
- **Period semantics change** (the core of the refactor): `Period.day` anchors a
  **calendar month**, `week` a **3-month window of weeks**, `month` a **12-month
  window**. `StatisticsCubit`/state gain a **user-navigable `anchor`** alongside
  `period` → **two reactive axes**; the existing `_generation` stale-guard must bump on
  **both** `setPeriod` and `prev`/`next` (Eng A3/D2). `TodayTotalCubit` stays untouched.
- **Backup v3 stays generic** → `Goals` flows through with no backup-code change; the
  coverage guard self-updates from the live schema. **Dropping `Habits` needs NO import
  fix** — `backup_service.dart:283` iterates live tables, so an old backup's `habits`
  rows are silently dropped already (Eng S3 / CEO). AC-G9 is therefore a **regression
  test**, not code.

## Schema — v7 → v8
| Change | Detail |
|--------|--------|
| **DROP** `Habits` | `m.deleteTable('habits')` in `if (from < 8)` (drift emits `DROP TABLE IF EXISTS`; FK-safe, idempotent). Emit a debug log on the drop so a field report is explainable (Eng #7). Remove `Habits` from `tables.dart` + `habit_dao` import/getter/`@DriftDatabase` in `app_database.dart` **in Stage 0** (else `build_runner` fails). |
| **CREATE** `Goals` | `id` (PK), `period` **TEXT NOT NULL UNIQUE** via `uniqueKeys` (`'daily'` now; `'weekly'`/`'monthly'` later — stable token, not enum index), `targetPages` INT, `createdAt`/`updatedAt` `DateTime`. One row per active period; **no row = no goal**; clearing deletes the row. `targetPages ≥ 1` is a **repo/form validation rule** (mirror `Habit.isValidShape`), NOT a DB CHECK (Eng S5). |
| Migration tests | (a) NEW `test/helpers/v7_schema.dart` seeded **with** habit rows → migrate → `habits` gone (assert via `sqlite_master` absence), `goals` present+empty, all other tables byte-intact (TC-G-MIG-001). (b) **REWRITE existing v1→v7 groups**: bump every `expect(db.schemaVersion, 7)` → `8` and flip every post-upgrade *habits-survives* assertion to *habits-dropped*; delete `HabitsCompanion` round-trips (~10 sites / 6 groups — Eng S2/T1, **the dominant hidden cost**). |
| Bump | `schemaVersion` 7 → 8; keep all prior `if (from < N)` steps; regen `*.g.dart`. |

## Acceptance Criteria
| ID | Criterion | Test |
|----|-----------|------|
| AC-G1 | Habits feature fully removed: no `features/habits/**`, no `/habit/*` routes, no Habits nav tab, no habit refs in `test/helpers/*`; analyze 0. `Habits` table DROPPED in v7→v8 (fixture test); ALL existing migration groups updated to assert habits-dropped at v8. | TC-G-MIG-001, TC-G-NAV-001 |
| AC-G2 | A single **daily** goal can be set / edited / cleared; persisted in `Goals(period='daily')`; `targetPages ≥ 1` validated in repo/form. Storage extensible to weekly/monthly rows with NO schema change (logic is future work). | TC-G-GOAL-001..003 |
| AC-G3 | "Goal met" defined **exactly once** — `GoalEngine.isMet` (named static, pure, no `DateTime.now()`); grep-gated single definition, path-asserted to `statistics/domain/goal_engine.dart`. | TC-G-ENGINE-001, TC-G-GREP-001 |
| AC-G4 | **Day = full month calendar**: weekday-aligned (Mon–Sun), each day cell shows pages read; with a goal set, past/today cells show tri-state mark (✓ / today-**neutral** / ✗) with correct Semantics; header = month + month total; **always renders (real zeros at first run)**; **next clamped at current month**. | TC-G-CAL-001..005 |
| AC-G5 | **Week = ~3 months of weeks**: each week row shows its date span + total pages; navigable in 3-month windows; **next clamped at present**; per-window query (never loads full history). | TC-G-WEEK-001..002 |
| AC-G6 | **Month = 12 months**: each month shows its total; rolling 12 months ending the current month; **next clamped**. | TC-G-MONTH-001..002 |
| AC-G7 | `PeriodBarChart` removed from the stats screen; per-book breakdown retained. | TC-G-CHART-001 |
| AC-G8 | Headline "pages today" + midnight rollover unchanged; goal marks/streak re-anchor at midnight via the shared `MidnightScheduler` (no new Timer). | TC-G-ROLL-001 |
| AC-G9 | Backup v3 generic snapshot round-trips a `Goals` row; importing an OLD backup that contains a populated `habits` table succeeds with no throw (rows silently dropped) — **regression test, no code change**; `snapshot_test` `seedEverything` updated habits→goals. | TC-G-BACKUP-001..002 |
| AC-NF | analyze 0 · `dart format` idempotent · full suite green **at the end of each stage** · single-source invariants intact (one `isMet`, one `max(0,…)` clamp, one `recomputeBook`, one offset mapping — `ac_nf5_grep_test` needs no edit) · no cross-feature imports · tokens-only styling · DST-safe date stepping · injected clock everywhere. | TC-G-GREP-001, suite |

## Tasks (staged — each stage ends GREEN)

> **Implementation status (2026-06-15): ALL stages 0–4 DONE + green.** `fvm flutter
> analyze` → 0 issues · `fvm flutter test` → **1037 tests pass** (incl. the new
> `goals_flow` e2e) · `fvm dart format` idempotent. Stages 0/A/B/2a/2b/3 landed the
> schema-v8 + Goals data layer + `GoalEngine`, the Habits removal, the two-axis
> `StatisticsCubit` + the calendar/week/month views (bar chart removed), and the goal
> setup sheet + tri-state calendar marks. Stage 4 (this step) added the headless
> `test/e2e/goals_flow_test.dart` (TC-G-E2E-001) and the docs sync (CLAUDE.md / docs /
> TODOS). The top-level `status:` is left for the Architect to flip after the
> pre-landing review.

### Stage 0 — Schema v8 + Goals data layer + GoalEngine + ALL DB-layer habit removal  `[x] DONE`
**Agent:** flutter-developer (+ flutter-tester for fixtures/migration tests)
**Files:** `core/database/tables.dart` (drop `Habits`, add `Goals`), `app_database.dart`(+`.g`) (remove `habit_dao` import/`HabitDao` getter/`Habits` from `@DriftDatabase`; add `GoalDao`; schemaVersion→8 + migration + debug log), delete `daos/habit_dao.dart`, add `daos/goal_dao.dart`(+`.g`); `features/statistics/domain/{goal.dart,goal_engine.dart}`; extend `features/statistics/domain/statistics_repository.dart` + `data/statistics_repository_impl.dart` with goal methods + per-day met derivation; `core/backup/*` unchanged (verify guard self-updates); `test/helpers/v7_schema.dart`; **rewrite** `app_database_migration_test.dart` (schemaVersion→8 + habits-dropped) and `snapshot_test.dart` (`seedEverything` habits→goals) + backup regression test.
- **Gate:** `build_runner` compiles, analyze 0, full suite green.

### Stage 1 — Remove Habits feature shell + test helpers + nav  `[x] DONE`
**Agent:** flutter-developer
**Files:** delete `lib/features/habits/**`; `app/router.dart` (habit routes); `app/home_shell.dart` (3→2 tabs, rename Stats→Tracking, retain a lightweight tab-switch callback for the future nudge); `locator.dart` (habit DAO/repo/cubits). Delete `test/features/habits/**`, `test/app/router_habits_test.dart`, `test/e2e/habits_flow_test.dart`, `test/helpers/habit_fixtures.dart`; **prune habit refs from** `test/helpers/mock_di.dart`, `test/helpers/mocks.dart`, `test/helpers/db_harness.dart` (Eng #4); update `test/app/home_shell_test.dart` (3→2 tabs, `tab_habits`→Tracking — Eng T7). Relocate the `isMet` grep gate to `test/features/statistics/...`.
- **Gate:** analyze 0, full suite green.

### Stage 2a — New Period/anchor model + pure fold helpers + their NEW tests (old chart still present)  `[x] DONE`
**Agent:** flutter-developer
**Files:** `core/utils/date_range.dart` (+ `monthGridDays(anchor)`, `weeksIn(span)`, `monthsIn(span)`, pure fold helpers; redefine `forPeriod` semantics); `statistics_cubit.dart`+`state` (add navigable `anchor` axis + bump `_generation` on period AND prev/next; produce month-grid/week-rows/month-rows alongside the still-rendered chart). NEW tests: `date_range` fold tests (DST spring/fall, year boundary, month-starts-Sunday, leap-Feb — Eng T3), cubit rapid-nav + live-update-of-non-current-month tests (Eng T4). Update `date_range_test`/`zero_fill_test` for the new semantics (Eng #6).
- **Gate:** suite green (old chart still on screen).

### Stage 2b — Swap the page to the 3 new views; delete the old chart + old stats tests  `[x] DONE`
**Agent:** designer (layout spec) → flutter-developer
**Files:** new widgets `month_calendar_view.dart`, `weekly_totals_view.dart`, `monthly_totals_view.dart`, `period_navigator.dart` (prev/next + label, next clamped); remove `period_bar_chart.dart` from the page (keep `per_book_breakdown.dart`); revisit per-view `isEmpty` (D-EMPTY). Delete/replace the old `statistics_page`/chart tests in one commit.
- **Gate:** suite green.

### Stage 3 — Goal setup UI + calendar marks (+ optional non-blocking extras)  `[x] DONE`
**Agent:** designer → flutter-developer
**Files:** `goal_cubit.dart`(+state) (watch daily goal), `widgets/goal_edit_sheet.dart`, goal entry point on the Tracking tab; wire goal-met (target + per-day totals) into `month_calendar_view` day cells (tri-state + Semantics lifted from old grid — D-GOAL-MET). **Optional / cut-first (non-AC-blocking):** goal-streak chip (reuse `ProgressEngine.currentStreak` over met-days) + "X pages to go today" nudge (→ Books tab, D-NUDGE).
- **Gate:** suite green.
- **Result:** the goal setup sheet (`GoalCubit` + `goal_edit_sheet.dart`) + the tri-state
  calendar marks shipped (Semantics + today-never-✗ lifted from the old grid). The
  optional **goal-streak chip + "X pages to go" nudge were CUT** (non-AC-blocking); the
  tab-switch callback seam for the nudge is retained in `home_shell.dart` (now TODO-G2/G3).

### Stage 4 — e2e + docs  `[x] DONE`
**Agent:** flutter-tester
**Files:** replace `habits_flow` e2e with a goals/tracking flow (set goal → read → calendar mark appears → clear → marks gone — Eng T8); update `CLAUDE.md`, `docs/`, `TODOS.md`.
- **Result:** added `test/e2e/goals_flow_test.dart` (TC-G-E2E-001) — drives the real DI
  graph (in-memory Drift + real `StatisticsRepository`/`StatisticsCubit`/`GoalCubit`/
  `TodayTotalCubit` + real import + real `BackupService`) with an injected fixed clock +
  noop schedulers: import a book + seed chronological past reading → set a daily goal →
  assert the month-calendar tri-state marks (past ✓ / past ✗ / today-neutral) appear
  live, today flips to ✓ when the target is reached, the headline "pages today" is
  unaffected by the goal throughout, Day/Week/Month nav renders + `next` is clamped at
  the present, and a backup export→import round-trips the `Goals` row + recomputed
  marks. Docs synced: `CLAUDE.md`, `docs/INDEX.md`, `docs/architecture.md` (superseded
  banners on the Habits/bar-chart sections), `docs/agents/CONTEXT-MAP.md`, `README.md`,
  `TODOS.md`. **No production code changed in Stage 4** (tests + docs only).

## Risks
- **R1 (destructive migration):** dropping `Habits` is irreversible. Mitigate: v7 fixture test + debug log; backup of old `habits` already handled by design.
- **R2 (StatisticsCubit two-axis reshape — LARGEST item):** period→{month/3mo/12mo} semantic change + navigable anchor rewrites the cubit/state and ~7 test files. Mitigate: Stage 2a/2b split (new model+tests behind the still-present chart, then swap); preserve the `_generation` guard, extend it to the anchor axis; `TodayTotalCubit` untouched.
- **R3 (migration-test churn — dominant hidden cost):** ~10 assertion sites / 6 groups flip from habits-survives→habits-dropped. Mitigate: do it the moment `schemaVersion` bumps (Stage 0 gate, Eng T1).
- **R4 (week/month boundary correctness):** DST + ISO-week edges. Mitigate: reuse `DateRange` calendar stepping; dedicated fold tests (Eng T3).
- **R5 (cross-feature creep):** keep goals INSIDE statistics; goal methods on the existing repo.

## Out of scope
Weekly/monthly goal **logic + UI** (storage is ready; the period-aware `isMet`/marking/
nudge are a future additive change) · goal reminders/notifications · per-book goals ·
goal history/versioning · backdated goal editing · habit→goal carry-over (app
unpublished) · any change to reading math (`ProgressEngine`/`SyntheticPages`) · the
pre-existing `breakdownForPeriod` per-book `getById` loop (out of scope; do not touch).

## CEO Review (verdict: APPROVE-WITH-CHANGES)
Direction is right and *strengthens* the north-star; "one daily goal on a calendar" is
the correct altitude for a solo user. Folded in:
- **S1 (premature `period` generality):** owner explicitly wants extensibility → KEPT
  the period-keyed table, but added the honest scope note (column makes *storage*
  extensible only; weekly logic is future work).
- **S2 (fewer interfaces):** goal methods folded into the existing `StatisticsRepository`
  (no separate `GoalRepository`).
- **S3/cut #4 (backup):** AC-G9 import-half reframed as a regression test (already free).
- **S3/S4 (extras):** goal-streak chip + nudge marked optional / cut-first (Stage 3).
- **R2 (cubit framing):** Stage 2 split into 2a/2b.
- **Open questions resolved as defaults** (D-FUTURE clamp, D-EMPTY always-render,
  D-NUDGE→Books, D-GOAL-MET tri-state lift) + G5 (unpublished → no carry-over).

## Eng Review (verdict: APPROVE-WITH-CHANGES)
Architecture + reuse story sound. Folded in:
- **S2/T1 (CRITICAL):** rewrite existing v1→v7 migration groups (schemaVersion→8,
  habits-dropped) + new v7 fixture — added to Stage 0 + R3.
- **S3 (CRITICAL — wrong premise):** import already ignores legacy `habits`
  (`backup_service.dart:283`); AC-G9 is a test, not code — corrected.
- **#5 (stage ordering):** ALL DB-layer habit removal merged into Stage 0 so
  `build_runner` compiles; Stage 1 = feature shell/UI/locator/test-helpers.
- **A1:** `GoalEngine.isMet` kept as a named grep-gated static; gate relocated +
  path-asserted. **A3/D2:** two-axis cubit + generation guard on both axes.
- **S5:** `period` NOT NULL UNIQUE via `uniqueKeys`; `targetPages ≥ 1` in repo/form, not
  a DB CHECK. **#4:** prune `test/helpers/*` habit refs. **#6:** update
  `date_range_test`/`zero_fill_test`. **#7:** debug log on the drop migration.
- **T1–T8:** fold tests (DST/boundary), rapid-nav cubit test, backup regression,
  `snapshot_test` seed swap, `home_shell_test` 3→2, goals e2e — distributed into stages.

## Test Specs
Full test-first contract: **`plans/2026-06-15/test-specs-goals-and-analytics.md`**
(`parent: goals-and-analytics`). Organized by stage 0→4; every AC-G1..G9 + AC-NF and
every TC-G-* id in the AC table is covered, with a traceability matrix (AC → TC → file).
Mirrors repo patterns: frozen `vN_schema.dart` fixtures, `bloc_test`+`mocktail`+injected
clock/`MidnightScheduler`, in-memory Drift, `_dartFilesIn` grep gates, the
`HabitHistoryGrid` tri-state+Semantics widget style. Notable: enumerates the exact
existing-migration-group rewrite (every `schemaVersion 7→8` site + habits-survives→
habits-dropped flips); pins `GoalEngine.isMet` as a trivial `>=` with `targetPages ≥ 1`
routed to the repo/form layer; marks the streak-chip/nudge tests NON-blocking.

> **Implemented (2026-06-15):** every AC-G1..G9 + AC-NF test landed and is green; the
> Stage 4 §4.1 goals golden flow shipped as `test/e2e/goals_flow_test.dart`
> (TC-G-E2E-001). The optional/non-blocking §3.5 streak-chip + nudge tests were **omitted
> with no AC impact** (the extras were cut). Full suite: **1037 tests pass**, analyze 0.
