---
name: sp-04-domain-progress-engine
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-04 — Domain & Progress Engine

## Goal
Implement the **pure, framework-free** progress calculation logic (the heart of the app) and
its aggregation/period helpers, fully unit-tested **before** any feature UI is built.

## What to read first
- [ ] Parent plan → "Core Algorithm" section (this is the spec)
- [ ] SP-03 domain models (`Book`, `ReadingEntry`, `Period`)
- [ ] Reference: `~/.claude/skills/principles/clean-code.md`

## What to create new
- `features/statistics/domain/progress_engine.dart` — pure functions, no Flutter/Drift imports:
  - `int pagesReadForDay({required int baseline, required int endPage})` → `max(0, endPage - baseline)`
  - `int dailyTotal(Iterable<int> perBookPagesRead)` → sum
  - `int progressPercent(int currentPage, int totalPages)` → clamp 0..100
  - `bool isFinished(int currentPage, int totalPages)`
- `core/utils/date_range.dart` — boundaries (local time):
  - `startOfDay/endOfDay`, `startOfWeek` (configurable first day; default Monday), `startOfMonth`
  - `DateRange forPeriod(Period, {DateTime anchor})` → returns inclusive range
  - `List<DateTime> daysIn(DateRange)` (for filling chart gaps with zeros)
- `core/utils/result.dart` (optional) — typed success/failure for form validation.

## Key implementation notes
- **Zero dependencies on Flutter/Drift** so it's trivially unit-testable and reusable.
- All "today" decisions take an injected `DateTime now` (no hidden `DateTime.now()`), so tests are deterministic.
- Chart series must include **zero-days** (days with no reading) so the bar chart shows gaps — `daysIn()` provides the axis.
- Week boundary default Monday; expose a constant so it's a one-line change.

## Edge cases to cover (these become unit tests)
1. Start page baseline not counted: baseline=50, endPage=50 → 0; endPage=80 → 30.
2. Downward correction same day: baseline=50, endPage=90 → 40 (never negative).
3. endPage < baseline (data fix) → 0, not negative.
4. Finished detection at exactly totalPages and beyond.
5. progressPercent clamps (currentPage>totalPages → 100; negative → 0; totalPages=0 guarded).
6. Week/month range math across month/year boundaries; DST-safe day list.

## Inter-module impact
- SP-03 repo uses `pagesReadForDay` on the write path.
- SP-06 statistics cubit uses period ranges + `daysIn` for chart series.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | `pagesReadForDay` matches spec for all edge cases |
| AC-2 | Date-range helpers correct across week/month/year boundaries |
| AC-3 | Engine has **no** Flutter/Drift imports |
| AC-4 | Coverage ≥ 90% for `progress_engine.dart` + `date_range.dart` |

## Tests
- Exhaustive unit tests for every bullet in "Edge cases" (table-driven).
- Property-style checks: result never negative; percent ∈ [0,100].

## Agent
`flutter-developer` (pure Dart) with `flutter-tester` writing the spec tests first (TDD).

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Location → `core/`:** `ProgressEngine` lives in `lib/core/progress/`; `ReadingEntry` in `core/progress`;
  `DateRange` + `Period` in `core/utils`. They are shared, framework-free primitives used by **both** features
  (removes the `books/data → statistics/domain` cross-import).
- **Build order:** SP-04 is built in **Wave 2, before SP-03's repository layer**, so SP-03 imports the real
  `pagesReadForDay` (no stub). **AC: `grep` shows exactly ONE definition of the `max(0, …)` clamp** (AC-NF5).
- **Add shared predicate** `isValidPage(int page, {required int startPage, required int totalPages})` — used by
  both `BookFormCubit` and `ProgressUpdateCubit` (single source for "legal page").
- **DST test:** add explicit `daysIn(range)` tests across a spring-forward and a fall-back week (exactly 7 days,
  none duplicated/skipped). Keep `max(0,…)` ONLY here.
