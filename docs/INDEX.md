# ReadLog Documentation — Index

Start here. ReadLog is an offline-only, Android-first Flutter app for **reading FB2
e-books** and tracking daily reading progress + statistics (Drift/SQLite,
flutter_bloc Cubits, go_router, fl_chart; pure-Dart FB2 parse in an isolate), plus
**auto-derived reading habits** and optional **per-book reminders** (local
notifications). The headline metric is **pages read today** — now driven by reading
in the in-app reader (manual page entry was removed).

## Read in this order

| # | Doc | What it covers |
|---|-----|----------------|
| 1 | [`../CLAUDE.md`](../CLAUDE.md) | **Project memory & conventions.** FVM toolchain + commands, stack, folder map (incl. `features/reader` + `features/books` + `core/fb2` + `core/reader`), conventions, the core algorithm + **the FB2 reader/library + dwell/bookmark/confirmed model** + **how a habit is evaluated** + the **reminder lifecycle** (summaries), invariants, schema **v3** migrations, **backup v3 (zip)**, ADRs, out-of-scope, Android build notes. **Read first.** |
| 2 | [`../README.md`](../README.md) | User-facing intro: features (incl. habits + reminders), setup/run, build APK, platform note, the reminder permission note. |
| 3 | [`architecture.md`](architecture.md) | **Deep dive.** Layers + dependency direction, Drift data model (schema v2, 3 tables), the progress algorithm + the **habit met/streak derivation** (both with ASCII), the **reminder/notification lifecycle**, reactivity, the midnight-rollover state machine, backup v2 + import-recompute, and **how to add a Drift migration**. |
| 4 | [`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md) | Per-agent / per-feature ownership map: which sub-plan & agent built which area, and the key file paths to touch for a given kind of change. |
| 5 | [`../TODOS.md`](../TODOS.md) | Open / deferred work (categories, manual override, count-target versioning, reminder flexibility, grid polish, MVP carry-overs). |

## Source of truth for the plans

The MVP plan (AC-01..20 + NF1..6) lives in `plans/2026-06-01/`; **Habits + Reminders**
(ACH-01..18) in `plans/2026-06-04/`; the **FB2 Reader + Library** epic (AC-R1..R19 +
the perf/robustness/import-intent/content-legible/migrate-compat/crash-safe gates) in
`plans/2026-06-05/`:

- `plans/2026-06-01/readlog-mvp.md` — MVP parent plan (goal, decisions, Core
  Algorithm, architecture, AC matrix, sub-plans, risks, out-of-scope).
- `plans/2026-06-04/habits-feature.md` — Habits + Reminders parent plan.
- `plans/2026-06-05/fb2-reader-feature.md` — FB2 Reader + Library parent (Q&A,
  ADR-1..9, RESOLVED decisions, AC matrix, sp-r1..r9) + its `test-specs.md`
  (~150 TCs) and `qa-report.md`.
- `sp-*.md` / `impl-*.md` (all folders) — each sub-plan, with an **Implementation
  Result** describing what shipped.
- `qa-report.md` (each folder) — AC-by-AC verdict, issue taxonomy, health score:
  MVP **96/100**, Habits **97/100**, FB2 Reader **97/100** → SHIP.
- `test-specs.md` — Given/When/Then test contracts traced to ACs.

## Fast facts

- **Toolchain:** FVM-pinned **Flutter 3.35.7 / Dart 3.9.2** — run `fvm flutter …`.
- **Architecture:** feature-first + light clean layers; shared framework-free
  primitives (`ProgressEngine`, `HabitEngine`, `DateRange`/`Period`, `ReadingEntry`,
  `civilDate`, `zeroFillByDate`, `isValidHhmm`) in `lib/core/` + `features/*/domain`.
- **One clamp, one recompute, one "met" rule, one page mapping:** `max(0, …)` +
  `recomputeBook` live only in `progress_engine.dart`; `HabitEngine.isMet` is the
  single "met" rule; `SyntheticPages` is the only offset↔page mapping — all
  grep-enforced (`ac_nf5_grep_test.dart` / `habit_engine_grep_test.dart`).
- **Reading is FB2-driven + monotonic:** import an `.fb2` → read in a continuous-scroll
  reader (isolate parse, lazy image decode) → **confirmed** progress (dwell-floor +
  contiguous scroll) commits on exit through the unchanged `updateCurrentPage`; the
  **bookmark** (peeks/jumps included) is decoupled. "Finished" = confirmed offset
  reaches `totalChars`. Manual page entry was removed.
- **Habits are derived** — no per-day check-in table; ✓/✗ comes from the global
  per-day total via `HabitEngine.isMet`; the streak reuses `ProgressEngine.currentStreak`
  over **met-days**.
- **Dates:** reading-entry `date` = ISO `yyyy-MM-dd` **TEXT** (DST-proof); "today" is
  always an **injected clock**. Reading positions are **char offsets** (device-independent).
- **Non-obvious invariants:** the atomic transactional write path; the midnight-timer
  rollover; the today-cell tri-state; **inexact** reminders behind one
  `ReminderScheduler`; client **UUID** ids + the id-generator seam in `AppDatabase`'s
  constructor (the backend seam).
- **Schema/backup:** Drift at **v3** (migrations v1→v2→v3, fixture-verified); backup
  **v3** = a generic snapshot + the `.fb2` files in a **zip** (no legacy JSON compat).
- **Status:** **709 tests green**, analyze 0, the pure cores (`ProgressEngine`,
  `SyntheticPages`, `ReadingTracker`, `Fb2Parser`, `Fb2Metadata`) at 100% coverage,
  QA **97/100 → SHIP**. The device AC-PERF p95-frame gate is emulator-only.
