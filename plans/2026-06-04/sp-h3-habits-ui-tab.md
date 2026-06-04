---
name: sp-h3-habits-ui-tab
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H3 — Habits Feature UI + Habits Tab

## Goal
The Habits tab (list with ✓/✗ + streak), habit detail with the **expandable 3-week grid**,
add/edit/archive form, cubits — uHabits-style, clean and minimal.

## What to read first
- Parent plan (ACH-01..05, NF1); the screenshot reference (uHabits row + day columns + streak ring)
- `lib/app/home_shell.dart` + `lib/app/router.dart` (tab + route patterns)
- `lib/features/statistics/presentation/**` + `lib/features/books/presentation/**` (cubit/page/widget patterns)
- `lib/core/widgets/**` (StatTile, EmptyState, StreakChip, confirmDestructive, AppTextField), `core/theme`

## What to create
**Cubits (Equatable; inject repo + clock):**
- `presentation/cubit/habits_cubit.dart` — watch active habits + each one's recent grid/streak for the list row.
- `presentation/cubit/habit_form_cubit.dart` — add/edit; validation (name required; count → target ≥ 1; type switch clears/sets target); submit → repo.
- `presentation/cubit/habit_detail_cubit.dart` — watch the selected habit's history (default 3 weeks / 21 days) + current & best streak; expandable range.
**Pages:**
- `pages/habits_page.dart` — list of `HabitTile`s, FAB → `/habit/new`, `EmptyState` ("Add your first reading habit"). (Becomes the Habits tab.)
- `pages/habit_detail_page.dart` — header (name, type/target), **`HabitHistoryGrid` defaulting to 3 weeks** with a control to expand (e.g. 3w/6w/12w), current + best streak (`StatTile`/`StreakChip`), edit/delete/archive.
- `pages/habit_form_page.dart` — name, type segmented (Yes/No · Count), target field (count only), save.
**Widgets:**
- `widgets/habit_tile.dart` — name + recent ✓/✗ day cells (auto-fit width, newest→oldest like the screenshot) + streak ring/chip.
- `widgets/habit_history_grid.dart` — calendar-style ✓/✗ grid (weekday columns), a11y labels; reused by tile (compact) + detail (expanded).
**Shell/routes:**
- `app/home_shell.dart` — add a **3rd tab**: `Books | Habits | Stats` (NavigationDestination, key `tab_habits`, icon e.g. `Icons.check_circle_outline`/`task_alt`).
- `app/router.dart` — `/habit/new`, `/habit/:id`, `/habit/:id/edit` (+ `Routes` entries; unknown id → NotFound).
- DI: register the 3 habit cubits (factories / factoryParam).

## Key notes
- Tokens-only styling; ✓ in primary/success, ✗ muted (match the dark, minimal screenshot). No business math in widgets — read from cubit/`HabitEngine`.
- Grid is **read-only** (auto-derived) — no tap-to-toggle (note for users: completion comes from logging pages).
- Reactive: logging pages elsewhere updates tiles/detail live.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Create/edit/delete/archive habit with validation (ACH-01/02) |
| AC-2 | Habits tab lists habits w/ recent ✓/✗ + streak; empty state (ACH-03) |
| AC-3 | Detail shows expandable **3-week** ✓/✗ grid + current & best streak (ACH-05) |
| AC-4 | New 3rd tab navigates; habit routes resolve | 
| AC-5 | Live update on page logging (ACH-12) |

## Tests
- `bloc_test` for the 3 cubits (incl. invalid form, type-switch target rule, range expand).
- Widget: tile renders ✓/✗ + streak; grid renders N weeks incl. not-met cells + a11y; form validation; tab switches to Habits; detail expand control.

## Agent
`flutter-feature-builder` → `flutter-developer`; `flutter-tester` authors cubit tests first.

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **Discoverability = the signature delight (CEO P-1 / D-1):** the grid is read-only (completion comes from logging pages). Add an **"Auto-tracked from your reading"** subtitle (tile/empty-state) and, when today is unmet, an **"X pages to go today"** nudge (yes/no: "Read anything today") that routes to the **Books** tab. Resolves the top UX risk.
- **Reuse existing atoms (CEO P-3 / Eng):** use the existing `StreakChip` (do **not** build a new streak ring); show **best streak** via `StatTile` in *detail only* (D-2). On detail, `StreakChip(hideWhenZero: false)` so a new habit reads "0 days" intentionally.
- **Today-cell rendering (Eng A-2):** met=✓, today-not-yet=**neutral** (never red ✗), past-miss=✗ (muted, not alarming). Same `met(today)` boolean as the streak.
- **Grid layout (CEO P-4):** **flat newest→oldest run** on the tile (matches the screenshot); **weekday-aligned calendar** on detail, expandable 3w/6w/12w (default 3 weeks).
- **Midnight rollover (CEO E-3):** habit cubits re-anchor "today" on `AppLifecycleState.resumed` **and** the next-midnight seam — **reuse** the existing mechanism (don't duplicate the `Timer`); an open app must roll the grid/streak at midnight.
- **Target-change confirm (Dec 4B):** editing a count target shows a `confirmDestructive(...)` ("this re-evaluates your whole history"); add UI note "history reflects your current goal."
- **Archived habits (Eng A-3.2 / E-4):** excluded from the active list; detail still renders history **bounded at `archivedAt`**; provide an **un-archive** action.
- **Single subscription (Eng P-1):** `HabitsCubit` subscribes **once** to the per-day-totals stream for the list window and applies each habit's `isMet` in-memory — not one DAO stream per tile.
- **Errors (Eng Q-3):** `HabitFormCubit` returns `Result<T>` + the existing `ValidationFailure` (no bespoke strings).
- **Home app-bar:** **no** habit-status indicator — headline stays "pages today" only (user pick).

---

## Implementation Result (2026-06-04 — flutter-feature-builder)

**Status: DONE.** All acceptance criteria met; `fvm flutter analyze` 0 issues; `fvm dart format` idempotent
(`--set-exit-if-changed` passes); full suite **443 tests green** (387 baseline + **56 new** habit tests,
0 regressions).

### Files created (`lib/features/habits/presentation/`)
- `cubit/habits_cubit.dart` (+ `habits_state.dart`) — Habits-tab list. **One** subscription to the shared
  per-day-totals stream (`ReadingEntryDao.watchSumByDateInRange`) for a 60-day window; applies each habit's
  `HabitEngine.isMet` **in-memory** (no per-tile DAO stream, P-1). Re-anchors on `resumed` + the shared
  next-midnight `MidnightScheduler` seam `TodayTotalCubit` uses (no duplicated Timer). Each row carries the
  recent run, current streak (`ProgressEngine.currentStreak` over met-days), today-met flag, and pages-to-go.
- `cubit/habit_form_cubit.dart` (+ state) — add/edit; reuses `Habit.isValidShape`; type→yes/no clears target,
  →count requires one; returns `Result<T>` + the existing `ValidationFailure` (Q-3).
- `cubit/habit_detail_cubit.dart` (+ state) — watches habit + `watchHistory` (default 3w/21d, expandable
  3w/6w/12w, capped) + `watchCurrentStreak` + `bestStreak`; re-anchors on resume + midnight; archive /
  un-archive / delete actions; deletion → `Gone`.
- `widgets/habit_day_cell.dart` — single tri-state cell (met ✓ / today-not-yet **neutral** / past-miss ✗
  muted) with `Semantics` labels; reused by tile **and** grid so they can't diverge.
- `widgets/habit_tile.dart` — name + "Auto-tracked from your reading" subtitle + flat newest→oldest run
  (auto-fit, today first) + existing `StreakChip` + the "N pages to go today" / "Read anything today" nudge
  that fires `onNudge` (Books-tab switch).
- `widgets/habit_history_grid.dart` — weekday-aligned (Mon-first) calendar, read-only, a11y.
- `pages/habits_page.dart`, `pages/habit_detail_page.dart`, `pages/habit_form_page.dart`.

### Files edited
- `lib/app/home_shell.dart` — **3rd tab** `Books | Habits | Stats` (key `tab_habits`, `Icons.task_alt`); the
  Habits tab is handed `onOpenBooksTab` → switches to the Books tab (not a route). **No** app-bar change.
- `lib/app/router.dart` — `/habit/new`, `/habit/:id`, `/habit/:id/edit` (+ `Routes` entries; unknown id →
  `NotFoundPage`; `_HabitEditLoader` mirrors `_BookEditLoader`).
- `lib/core/di/locator.dart` — registered the 3 habit cubits (`HabitsCubit` factory + `ReadingEntryDao`;
  `HabitFormCubit`/`HabitDetailCubit` factoryParam) on the app-wide clock + scheduler seam.
- Test infra: `test/helpers/{mocks,mock_di,habit_fixtures}.dart` extended (MockHabitRepository,
  MockReadingEntryDao, DateRange/Habit fallbacks, habit cubits in the shell DI); existing `test/app/*`
  re-seeded for the new tab.

### Tests added (56)
- Cubits (`bloc_test`/`mocktail`): **TC-HBLOC-FORM-001..012** (incl. invalid form, type-switch clears
  target, repo failure), **TC-HBLOC-LIST-001..006** (incl. live met-flip + the **single-subscription** spy
  asserting ≤1 active totals listener for 5 habits), **TC-HBLOC-DETAIL-001..005** (default 3w, expand
  3w→6w→12w with 12w cap, live, deleted→Gone, archived).
- Widgets: **TC-HWID-TILE-001..005** (✓/✗ run, nudge→Books, today-neutral, auto-fit, archived absent),
  **TC-HWID-GRID-001..005** (21 cells, today-never-✗, a11y labels, read-only, expand control, best-streak
  StatTile + current `StreakChip(hideWhenZero:false)`), **TC-HWID-FORM-001..003** (inline error,
  segmented reveal/hide+clear, target-change `confirmDestructive`), **TC-HWID-TAB-001/002** +
  **TC-HWID-ROUTE-001/002**, light+dark builds, archive/un-archive.

### Confirmations
Single subscription ✔ · today never ✗ ✔ · nudge → Books tab (switch, not push) ✔ · no app-bar habit
status ✔ · midnight rollover reuses the shared scheduler seam ✔ · grid read-only / no business math in
widgets ✔ · reactive (logging updates tiles + detail live) ✔.
