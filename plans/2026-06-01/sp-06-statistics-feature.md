---
name: sp-06-statistics-feature
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-06 — Statistics Feature (Charts + Today Total)

## Goal
Surface the headline **today's total** and the day/week/month statistics with bar charts and a
per-book breakdown. This feature owns the `TodayTotalCubit` consumed by the app bar (SP-07).

## What to read first
- [ ] Parent plan (AC-08..11, AC-13)
- [ ] SP-03 `StatisticsRepository`, SP-04 `date_range` + `ProgressEngine`, SP-02 `StatTile`
- [ ] Reference: `~/.claude/skills/flutter/flutter-bloc.md`; fl_chart docs

## What to create new
**Cubits:**
- `presentation/cubit/today_total_cubit.dart` — watches sum(pagesRead where date=today); re-derives on `resumed` (day rollover). Exposes `todayTotal:int`. **Used by app bar.**
- `presentation/cubit/statistics_cubit.dart` — holds selected `Period` (day/week/month); streams: total for period, per-day series (zero-filled via `daysIn`), per-book breakdown. Switch period → re-query.

**Page & widgets:**
- `pages/statistics_page.dart` — top: today `StatTile` (big) + period total; `PeriodSelector` (Day/Week/Month segmented); `PeriodBarChart`; `PerBookBreakdown` list.
- `widgets/period_selector.dart` — segmented control.
- `widgets/period_bar_chart.dart` — fl_chart `BarChart` wrapper (thin; isolates fl_chart API). X axis = days/weeks/months in range, Y = pages. Empty → friendly message.
- `widgets/per_book_breakdown.dart` — book title + pages in period + share bar.

## Key implementation notes
- **Period semantics:**
  - *Day* view → last 7 days as bars (today highlighted); total = today.
  - *Week* view → current week's days (Mon–Sun) as bars; total = week sum.
  - *Month* view → weeks of current month (or daily bars) as bars; total = month sum.
  - (Document exact bucketing; keep configurable via `date_range`.)
- Zero-fill missing days so the chart axis is continuous.
- All values from streams → live updates when a page is logged elsewhere.
- Chart styling pulls from theme (SP-02); no raw colors.
- Accessibility: semantic label announces today total and each bar's value.

## Inter-module impact
- `TodayTotalCubit` provided app-wide (DI/Bloc provider above the shell) so SP-07's app bar reads it.
- Reads the same ReadingEntries that SP-05 writes → no coupling beyond the repo.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Today's total computed = Σ pagesRead today across books (AC-08) |
| AC-2 | Today total updates live after a page update (AC-09) |
| AC-3 | Day/week/month bar charts render correct sums (AC-10) |
| AC-4 | Per-book breakdown correct for the period (AC-11) |
| AC-5 | Corrections never show negative bars/totals (AC-13) |
| AC-6 | Empty/zero states handled |
| AC-7 | Day rollover: total resets correctly on resume past midnight |

## Tests
- `bloc_test`: today total math; period switch; live update on new entry; rollover via injected clock.
- Widget tests: chart renders N bars incl. zero days; period selector switches; breakdown list; empty state.

## Agent
`flutter-feature-builder` → `flutter-developer`. `flutter-tester` authors cubit tests first.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Midnight rollover (AC-16):** `TodayTotalCubit` re-derives on `AppLifecycleState.resumed` **and** on a `Timer`
  armed to the next local midnight (then reschedules). Always `await _sub?.cancel()` before re-subscribing (no stacking).
- **Provisioning:** `TodayTotalCubit` = get_it **lazy singleton** exposed via a top-level `BlocProvider.value` (wired in
  SP-07); `StatisticsCubit` per-route via `BlocProvider(create:)`. Ensure all stats/series states are `Equatable`.
- **Accessibility:** wrap headline in `Semantics(label: "Today: N pages")`; add a **textual per-book summary** next to
  the chart (doubles as the screen-reader content and the chart's empty fallback).
- **Streak chip (AC-20, user-approved):** `StreakChip` fed by "current streak = consecutive days up to today with ≥1
  entry" (distinct entry dates). Pure derivation in `core`/repo; bloc-tested incl. broken-streak and
  today-not-yet-logged cases.
- **Tests:** foreground-midnight rollover via injected clock + Timer; streak edge cases.

---

## Implementation Result (2026-06-01 — flutter-developer)

**Status: DONE.** `flutter analyze` → 0 issues. `flutter test` → **240/240 pass** (35 in the new
statistics presentation suite). `dart format` idempotent.

### Files created
- `lib/features/statistics/presentation/cubit/today_total_cubit.dart` (+ `today_total_state.dart`)
- `lib/features/statistics/presentation/cubit/statistics_cubit.dart` (+ `statistics_state.dart`)
- `lib/features/statistics/presentation/pages/statistics_page.dart`
- `lib/features/statistics/presentation/widgets/period_selector.dart`
- `lib/features/statistics/presentation/widgets/period_bar_chart.dart`
- `lib/features/statistics/presentation/widgets/per_book_breakdown.dart`
- Tests: `today_total_cubit_test.dart`, `statistics_cubit_test.dart`, `period_bar_chart_test.dart`,
  `per_book_breakdown_test.dart`, `period_selector_test.dart`, `pages/statistics_page_test.dart`

### Files changed
- `lib/core/di/locator.dart` — `TodayTotalCubit` lazy singleton; `StatisticsCubit` factory.
- `lib/features/statistics/domain/statistics_repository.dart` — `DayPages`/`BookPages` made
  `Equatable` (so identical re-emits dedupe → no chart rebuild; required by the Equatable-state
  contract). No behavioural change to `StatisticsRepositoryImpl`.
- `test/helpers/mocks.dart` — added `MockStatisticsRepository` + `Period` fallback.
- **`pubspec.yaml` — fl_chart pin `^0.71.0` → `0.69.2` (see escalation below).**

### How the Review-Driven decisions were met
- **Midnight rollover (AC-16/F3):** `TodayTotalCubit` re-derives on `AppLifecycleState.resumed`
  (`WidgetsBindingObserver`) **and** on a `Timer` armed to the **next local midnight** (computed by
  calendar component, then re-armed). The timer is injected via a `MidnightScheduler`/`TimerHandle`
  seam so tests fire it deterministically. **Cancel-before-resubscribe** (`_sub?.cancel()` +
  `_midnightTimer?.cancel()`) on every rollover → no stacking. Verified by **TC-BLOC-TODAY-004**
  (foreground midnight via injected clock + fired timer), **-005** (rollover twice ⇒ exactly one live
  subscription, no duplicate emissions), **-006** (armed for next local midnight, asserted `!= now+24h`),
  plus -001/002/003/007 and a same-day-resume no-op.
- **Provisioning + Equatable:** lazy-singleton `TodayTotalCubit` / factory `StatisticsCubit` in DI;
  all states + `DayPages`/`BookPages` are `Equatable` (identical-re-query-does-not-re-emit covered).
- **Accessibility:** headline wrapped in `Semantics(label: "Today: N pages")` (TC-WID-CHART-003);
  `PerBookBreakdown` is the screen-reader text fallback (per-row `Semantics`) **and** the chart's
  empty fallback message. Verified at the page level.
- **Streak (AC-20):** `StreakChip` fed by `StatisticsCubit.streak` from the repo's reactive
  `watchCurrentStreak` (pure `ProgressEngine.currentStreak`); active/broken/today-unlogged covered by
  the existing core `streak_test.dart` + `statistics_repository_impl_test.dart`, and the bloc wiring by
  **TC-BLOC-STAT-006**.
- **Period semantics (Q4):** Day = rolling last 7 days (today = inclusive end, highlighted in the
  chart); Week = Mon–Sun; Month = month days — all via `DateRange.forPeriod`. `setPeriod` re-queries
  immediately (a view change won't re-emit the reactive stream) — this was a real bug the period-switch
  TCs (002/003) caught and that the immediate-query fix resolves.

### TCs satisfied (acceptance contract)
TC-BLOC-TODAY-001..007 · TC-BLOC-STAT-001..008 · TC-WID-CHART-001/002/003 · TC-WID-BRK-001 ·
TC-WID-SEL-001 · TC-WID-EMPTY-002 (stats copy).

### ⚠️ Escalation to Architector — fl_chart / Flutter SDK incompatibility (dependency decision)
SP-01 pinned **Flutter 3.24.2** and **`fl_chart: ^0.71.0`**, but **fl_chart ≥ 0.70.0 does not compile
on Flutter 3.24.2** — its painters use the Flutter 3.27+ Color API (`Color.withValues`, `Color.a`).
This is latent: SP-06 is the first consumer of fl_chart, so it surfaced only now. fl_chart's pubspec
*claims* `flutter: >=3.16.0`, which is inaccurate for the 0.70/0.71 line.

**In-scope fix applied:** repinned to **`fl_chart: 0.69.2`** — the latest line that still uses
`withOpacity` and builds on 3.24.2. The bar-chart API I use (`BarChart`/`BarChartData`/
`BarChartGroupData`/`BarChartRodData`/`FlTitlesData`) is identical across 0.69–0.71, so
`period_bar_chart.dart` is unchanged and the fl_chart surface stays isolated to that one file.

**Decision for the Architector:** either (a) keep `fl_chart: 0.69.2` (recommended — zero churn, builds
today), or (b) bump the Flutter SDK to ≥ 3.27 in SP-01 and restore `fl_chart: ^0.71.0` (then re-run
`pub get`; no code change needed in this feature). Flagging because the pin lives in SP-01's domain.
