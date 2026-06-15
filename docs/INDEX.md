# ReadLog Documentation — Index

Start here. ReadLog is an offline-only, Android-first Flutter app for **reading FB2
e-books** and tracking daily reading progress + statistics (Drift/SQLite,
flutter_bloc Cubits, go_router; pure-Dart FB2 parse in an isolate), plus a single
**daily reading goal** (set from the **Tracking** tab) painted as tri-state marks on
the statistics **month calendar**, and optional **per-book reminders** (local
notifications). The headline metric is **pages read today** — now driven by reading
in the in-app reader (manual page entry was removed). The auto-derived **Habits**
feature was **replaced by the Goal** (2026-06-15 — schema v8); the stats screen's
per-day bar chart was **replaced** by Day = month-calendar / Week = 3-month-of-weeks /
Month = 12-months views.

## Read in this order

| # | Doc | What it covers |
|---|-----|----------------|
| 1 | [`../CLAUDE.md`](../CLAUDE.md) | **Project memory & conventions.** FVM toolchain + commands, stack, folder map (incl. `features/reader` + `features/books` + `features/statistics` + `core/fb2`), conventions, the core algorithm + **the FB2 reader/library + dwell/bookmark/confirmed model** + **how a reading goal is evaluated** + the **reminder lifecycle** (summaries), invariants, schema **v8** migrations, **backup v3 (zip)**, ADRs (incl. the goals/analytics ADR-G1..G8), out-of-scope, Android build notes. **Read first.** |
| 2 | [`../README.md`](../README.md) | User-facing intro: features (incl. the daily goal + reminders), setup/run, build APK, platform note, the reminder permission note. |
| 3 | [`architecture.md`](architecture.md) | **Deep dive.** Layers + dependency direction, Drift data model, the progress algorithm + the **goal met/streak derivation** (with ASCII), the **reminder/notification lifecycle**, reactivity, the midnight-rollover state machine, backup + import-recompute, and **how to add a Drift migration**. (NOTE: sections written for the old Habits feature + the bar chart are superseded by the Goal + the calendar/week/month Tracking views — see CLAUDE.md "How a reading goal is evaluated" + `plans/2026-06-15/`.) |
| 4 | [`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md) | Per-agent / per-feature ownership map: which sub-plan & agent built which area, and the key file paths to touch for a given kind of change. |
| 5 | [`../TODOS.md`](../TODOS.md) | Open / deferred work (categories, weekly/monthly goal logic, the "X pages to go" nudge, reminder flexibility, MVP carry-overs). |

## Source of truth for the plans

The MVP plan (AC-01..20 + NF1..6) lives in `plans/2026-06-01/`; **Habits + Reminders**
(ACH-01..18 — Habits now superseded by the Goal) in `plans/2026-06-04/`; the **FB2
Reader + Library** epic (AC-R1..R19 + the perf/robustness/import-intent/content-legible/
migrate-compat/crash-safe gates) in `plans/2026-06-05/`; the **Reading Goals + Analytics
refactor** (AC-G1..G9 — Habits → Goal, schema v8, the calendar/week/month views) in
`plans/2026-06-15/`:

- `plans/2026-06-01/readlog-mvp.md` — MVP parent plan (goal, decisions, Core
  Algorithm, architecture, AC matrix, sub-plans, risks, out-of-scope).
- `plans/2026-06-04/habits-feature.md` — Habits + Reminders parent plan (Habits
  **superseded** by `plans/2026-06-15/`; reminders still ship).
- `plans/2026-06-05/fb2-reader-feature.md` — FB2 Reader + Library parent (Q&A,
  ADR-1..9, RESOLVED decisions, AC matrix, sp-r1..r9) + its `test-specs.md`
  (~150 TCs) and `qa-report.md`.
- `plans/2026-06-15/goals-and-analytics.md` — Reading Goals + Analytics refactor
  parent (Q&A, ADR-G1..G8, AC-G1..G9, the staged plan) + its
  `test-specs-goals-and-analytics.md`.
- `sp-*.md` / `impl-*.md` (all folders) — each sub-plan, with an **Implementation
  Result** describing what shipped.
- `qa-report.md` (each folder) — AC-by-AC verdict, issue taxonomy, health score:
  MVP **96/100**, Habits **97/100**, FB2 Reader **97/100** → SHIP.
- `test-specs.md` — Given/When/Then test contracts traced to ACs.

## Fast facts

- **Toolchain:** FVM-pinned **Flutter 3.35.7 / Dart 3.9.2** — run `fvm flutter …`.
- **Architecture:** feature-first + light clean layers; shared framework-free
  primitives (`ProgressEngine`, `GoalEngine`, `DateRange`/`Period` + the
  month-grid/week/month fold helpers, `ReadingEntry`, `civilDate`, `zeroFillByDate`,
  `isValidHhmm`) in `lib/core/` + `features/*/domain`.
- **One clamp, one recompute, one "met" rule, one page mapping:** `max(0, …)` +
  `recomputeBook` live only in `progress_engine.dart`; `GoalEngine.isMet`
  (`features/statistics/domain/goal_engine.dart`) is the single "met" rule;
  `SyntheticPages` is the only offset↔page mapping — all grep-enforced
  (`ac_nf5_grep_test.dart` / `goal_engine_grep_test.dart`).
- **Reading is FB2-driven + monotonic:** import an `.fb2` → read in a continuous-scroll
  reader (isolate parse, lazy image decode) → **confirmed** progress (dwell-floor +
  contiguous scroll) commits on exit through the unchanged `updateCurrentPage`; the
  **bookmark** (peeks/jumps included) is decoupled. "Finished" = confirmed offset
  reaches `totalChars`. Manual page entry was removed.
- **The daily Goal is derived** — no per-day check-in table; a day's ✓/✗ comes from the
  global per-day total via `GoalEngine.isMet` (`dayTotal >= target`); today is tri-state
  (met ✓ / today-not-yet neutral / past-miss ✗, never ✗ for today); the streak reuses
  `ProgressEngine.currentStreak` over **met-days**. Marks paint on the stats month
  calendar; the Goal is set/cleared from the Tracking tab (no row = no goal = no marks).
- **Dates:** reading-entry `date` = ISO `yyyy-MM-dd` **TEXT** (DST-proof); "today" is
  always an **injected clock**. Reading positions are **char offsets** (device-independent).
- **Non-obvious invariants:** the atomic transactional write path; the midnight-timer
  rollover; the today-cell tri-state; **inexact** reminders behind one
  `ReminderScheduler`; client **UUID** ids + the id-generator seam in `AppDatabase`'s
  constructor (the backend seam).
- **Schema/backup:** Drift at **v8** (migrations v1→…→v8, fixture-verified; v7→v8 DROPs
  `Habits` + CREATEs `Goals`); backup **v3** = a generic snapshot + the `.fb2` files in a
  **zip** (no legacy JSON compat). `Goals` rows round-trip generically; an old backup's
  `habits` rows are silently dropped on import.
- **Status:** **1037 tests green**, analyze 0, the pure cores (`ProgressEngine`,
  `SyntheticPages`, `ReadingTracker`, `Fb2Parser`, `Fb2Metadata`, `GoalEngine`) at 100%
  coverage. The headless goals golden flow (`goals_flow_test.dart`) exercises set-goal →
  read → calendar marks → clear → marks-gone, end-to-end. The device AC-PERF p95-frame
  gate is emulator-only.
