---
name: sp-h2-habit-engine
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H2 — Habit Domain Engine (met + streak/grid)

## Goal
The pure, framework-free habit evaluation logic + the repo read-paths that turn daily page
totals into a habit's ✓/✗ grid and streaks — TDD, single source of truth.

## What to read first
- Parent plan → "How a habit is evaluated"
- `lib/core/progress/progress_engine.dart` (REUSE `currentStreak`) + `lib/core/utils/date_range.dart` (`daysIn`, `Period`)
- `lib/core/database/daos/reading_entry_dao.dart` (`sumByDateInRange`)

## What to create
- `features/habits/domain/habit_engine.dart` — PURE (no Flutter/Drift):
  - `bool isMet(HabitType type, int? targetPages, int dayTotalPages)` → yes/no: `dayTotalPages > 0`; count: `dayTotalPages >= targetPages` (target guaranteed ≥1 by validation). **The single definition of "met".**
  - `int bestStreak(Iterable<DateTime> metDates)` → longest consecutive-day run (pure).
  - (Current streak is **not** redefined here — callers use `ProgressEngine.currentStreak(metDates, today)`.)
- `features/habits/domain/habit_day.dart` — `HabitDay(date, met)` value object (Equatable) for the grid.
- `features/habits/data/habit_repository_impl.dart` (extend SP-H1) read-paths:
  - `Stream<List<HabitDay>> watchHistory(habit, DateRange)` — `sumByDateInRange` → `daysIn` zero-fill → `isMet` per day.
  - `Stream<int> watchCurrentStreak(habit)` & `bestStreak(habit)` — derive metDates, reuse `ProgressEngine.currentStreak` / `HabitEngine.bestStreak`.
  - Anchored on the injected **clock** (today's civil date).

## Edge cases → tests
- yes/no met at exactly 1 page; not met at 0.
- count met at exactly target; not met at target−1; target=1 behaves like "read today".
- streak: today-not-yet-met does **not** break it (run ends yesterday); broken run; empty history → 0.
- best streak across gaps; single day; all-met range.
- range spans month/year + a DST week (reuse `daysIn` DST-safety) → correct day count.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | `isMet` matches spec for both types incl. boundaries (ACH-04) |
| AC-2 | Streak reuses `ProgressEngine.currentStreak`; `bestStreak` correct; **no second "met"/clamp definition** (ACH-NF2) |
| AC-3 | `watchHistory` zero-fills + reacts to page logging (ACH-12) |
| AC-4 | Engine has no Flutter/Drift imports; ≥90% coverage |

## Tests
- Unit (table-driven) for `isMet`/`bestStreak`; repo tests (in-memory Drift) for `watchHistory`/streak incl. live update after a page write; grep test: one `isMet` definition.

## Agent
`flutter-developer` (pure Dart) + `flutter-tester` (spec tests first / TDD).

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **CRITICAL — streak input set (Eng A-1):** current streak = `ProgressEngine.currentStreak(metDates, today)` where **`metDates = [day for (day, met) in history if met]`** — NEVER `distinctEntryDates` (that would count under-target days). **Required test:** count habit target 50, read 10 pages/day ×5 → grid all ✗ **and streak == 0**. (Do NOT copy `StatisticsRepositoryImpl.watchCurrentStreak`'s entry-dates input.)
- **Today-cell tri-state (Eng A-2 / ACH-14):** the grid distinguishes **met (✓)**, **today-not-yet-met (neutral, never ✗)**, and **past-miss (✗)**. `HabitDay` carries `met` + an `isToday`/`isFuture` flag (or build the grid only up to today with a tri-state today cell). The today cell and the streak both derive from the **same `met(today)` boolean** so they can't disagree. Define this rule once here.
- **Shared clock (Eng E-5):** read-paths use the **same injected `clock`** registered in `locator.dart` (the one `TodayTotalCubit` uses) — no `DateTime.now()`.
- **Category hook seam:** add an **optional `int? categoryId` (always null this iteration)** to `watchHistory`/`watchCurrentStreak`/`bestStreak`. With null, `dayTotal` stays the global `SUM`; `HabitEngine.isMet` is unchanged. (Future categories filter `ReadingEntries → Books.categoryId`.)
- **Anti-duplication grep AC (Eng Q-1):** `isMet` defined exactly once; `HabitEngine` does **not** redefine `currentStreak` (it only adds `bestStreak`).
- **DRY zero-fill (Eng Q-2):** extract the `sumByDateInRange → byDate map → daysIn zero-fill` skeleton (shared with `StatisticsRepositoryImpl.seriesForPeriod`) into a small `core/utils` helper reused by both repos.

---

## Implementation Result (2026-06-04 — flutter-developer, TDD)

**Status: DONE.** All ACs met; tests written first, then implementation to green.

### Files created
- `lib/features/habits/domain/habit_engine.dart` — PURE. `isMet(type, target, dayTotal)` (the **single** "met" rule: yes/no `>0`, count `>= target`; throws on a null target for a count habit rather than silently passing) + `bestStreak(metDates)` (longest consecutive civil-day run, DST-safe via a proleptic day-number; duplicates collapse). **Does NOT** redefine `currentStreak` and contains no `max(0,` clamp.
- `lib/features/habits/domain/habit_day.dart` — `HabitDay(date, {met, isToday})` Equatable; the `isToday` flag carries the tri-state (✓ / today-neutral / past-✗).
- `lib/core/utils/zero_fill.dart` — shared `zeroFillByDate(rows, range) → List<DatePoint>` (the `sparse rows → byDate → daysIn` skeleton, Eng Q-2).

### Files extended / refactored
- `lib/features/habits/domain/habit_repository.dart` (+impl) — added `watchHistory(habit, range, {categoryId})`, `watchCurrentStreak(habit, {categoryId})`, `bestStreak(habit, {categoryId})`. The impl constructor gained `ReadingEntryDao` + injected `clock`. **Current streak uses met-dates** (`grid.where((d) => d.met)`) fed to `ProgressEngine.currentStreak(metDates, today: civilDate(clock()))` — never `distinctEntryDates`. `_gridFrom` builds the grid once so the today-cell and the streak share the same `met(today)`. Archived habits are bounded at `archivedAt`. `categoryId` threaded but inert (null ⇒ global SUM).
- `lib/core/database/daos/reading_entry_dao.dart` — added `watchSumByDateInRange` (reactive twin of `sumByDateInRange`) so the grid/streak ride Drift `.watch()` and update live.
- `lib/features/statistics/data/statistics_repository_impl.dart` — `seriesForPeriod` **refactored to reuse `zeroFillByDate`** (Q-2); all existing statistics tests stay green.
- `lib/core/di/locator.dart` — `HabitRepositoryImpl` now wired with `ReadingEntryDao` + the shared `nowFn` clock.

### Verification (pasted outputs)
- `fvm flutter analyze` → **No issues found!** (0)
- `fvm flutter test` → **All tests passed!** — **387** (baseline 336 + 51 new), incl. the unchanged statistics suite after the Q-2 refactor.
- **TC-HREPO-013 (CRITICAL)** — count target 50, 10 pages/day ×5 → grid all ✗ **AND `watchCurrentStreak == 0`** (proves met-dates input, not entry-dates). **PASS.**
- TC-HREPO-014 — today under target → today cell `met=false, isToday=true` (neutral, not ✗) + streak == 2 (prior run). **PASS.**
- TC-HREPO-030 — live re-emit after a page write (✗→✓, streak 0→1). **PASS.**
- Anti-dup greps: `bool isMet(` ×1, `int currentStreak(` ×1 (ProgressEngine only — habits only *call* it), `max(0,` ×1. **PASS** (TC-HENG-GREP-001).
- `HabitEngine` coverage **100%** (17/17 lines) ≥ 90% gate (`habit_day` 100%, `zero_fill` 100%, `habit_repository_impl` 95%).
- `fvm dart format --set-exit-if-changed` → 0 changed (idempotent).

### New tests
`test/features/habits/domain/habit_engine_test.dart` (TC-HENG-ISMET-*/BEST-* + properties), `…/habit_engine_grep_test.dart` (anti-dup + purity), `…/habit_day_test.dart`, `test/features/habits/data/habit_repository_impl_test.dart` (+SP-H2 group TC-HREPO-010..034), `test/core/utils/zero_fill_test.dart`.
