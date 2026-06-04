# ReadLog Documentation — Index

Start here. ReadLog is an offline-only, Android-first Flutter app for tracking
daily book-reading progress and statistics (Drift/SQLite, flutter_bloc Cubits,
go_router, fl_chart). The headline metric is **pages read today**.

## Read in this order

| # | Doc | What it covers |
|---|-----|----------------|
| 1 | [`../CLAUDE.md`](../CLAUDE.md) | **Project memory & conventions.** FVM toolchain + commands, stack, folder map, conventions, the core algorithm (summary), invariants, migrations, backup format, out-of-scope, Android build notes. **Read first.** |
| 2 | [`../README.md`](../README.md) | User-facing intro: features, setup/run, build APK, platform note. |
| 3 | [`architecture.md`](architecture.md) | **Deep dive.** Layers + dependency direction, Drift data model, the progress algorithm (with ASCII flow), reactivity (`.watch()` → Cubit → UI), the midnight-rollover state machine, the backup format + import-recompute, and **how to add a Drift migration**. |
| 4 | [`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md) | Per-agent / per-feature ownership map: which sub-plan & agent built which area, and the key file paths to touch for a given kind of change. |

## Source of truth for the plan

The full plan, acceptance-criteria matrix (AC-01..AC-20 + AC-NF1..6), reviews, and
results live in `plans/2026-06-01/`:

- `readlog-mvp.md` — parent plan (goal, decisions, Core Algorithm, architecture,
  AC matrix, sub-plan index, risks, out-of-scope).
- `sp-01-project-setup.md` … `sp-10-export-import.md` — each sub-plan, with an
  **Implementation Result** section describing what actually shipped.
- `qa-report.md` — AC-by-AC verdict, issue taxonomy, **health score 96/100 →
  SHIP**.
- `test-specs.md` — ~190 test contracts (Given/When/Then) traced to ACs.

## Fast facts

- **Toolchain:** FVM-pinned **Flutter 3.35.7 / Dart 3.9.2** — run `fvm flutter …`.
- **Architecture:** feature-first + light clean layers; shared framework-free
  primitives (`ProgressEngine`, `DateRange`/`Period`, `ReadingEntry`, `civilDate`)
  in `lib/core/`.
- **One clamp:** the `max(0, …)` day-delta rule is defined exactly once, in
  `lib/core/progress/progress_engine.dart`.
- **Dates:** reading-entry `date` = ISO `yyyy-MM-dd` **TEXT** (DST/timezone-proof);
  "today" is always an **injected clock**.
- **Two non-obvious invariants:** the atomic transactional write path
  (`currentPage` invariant + `finishedAt` set/clear) and the midnight-timer
  today-total rollover.
- **Status:** 301 tests green, analyze 0, engine/date coverage 100%.
