# ReadLog Documentation — Index

Start here. ReadLog is an offline-only, Android-first Flutter app for tracking
daily book-reading progress and statistics (Drift/SQLite, flutter_bloc Cubits,
go_router, fl_chart), plus **auto-derived reading habits** and optional **per-book
reminders** (local notifications). The headline metric is **pages read today**.

## Read in this order

| # | Doc | What it covers |
|---|-----|----------------|
| 1 | [`../CLAUDE.md`](../CLAUDE.md) | **Project memory & conventions.** FVM toolchain + commands, stack, folder map (incl. `features/habits` + `core/notifications`), conventions, the core algorithm + **how a habit is evaluated** + the **reminder lifecycle** (summaries), invariants, schema v2 migrations, backup v2, out-of-scope, Android build notes. **Read first.** |
| 2 | [`../README.md`](../README.md) | User-facing intro: features (incl. habits + reminders), setup/run, build APK, platform note, the reminder permission note. |
| 3 | [`architecture.md`](architecture.md) | **Deep dive.** Layers + dependency direction, Drift data model (schema v2, 3 tables), the progress algorithm + the **habit met/streak derivation** (both with ASCII), the **reminder/notification lifecycle**, reactivity, the midnight-rollover state machine, backup v2 + import-recompute, and **how to add a Drift migration**. |
| 4 | [`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md) | Per-agent / per-feature ownership map: which sub-plan & agent built which area, and the key file paths to touch for a given kind of change. |
| 5 | [`../TODOS.md`](../TODOS.md) | Open / deferred work (categories, manual override, count-target versioning, reminder flexibility, grid polish, MVP carry-overs). |

## Source of truth for the plans

The MVP plan + acceptance matrix (AC-01..20 + NF1..6) live in `plans/2026-06-01/`;
the **Habits + Reminders** feature (ACH-01..18 + NF1..4) in `plans/2026-06-04/`:

- `plans/2026-06-01/readlog-mvp.md` — MVP parent plan (goal, decisions, Core
  Algorithm, architecture, AC matrix, sub-plans, risks, out-of-scope).
- `plans/2026-06-04/habits-feature.md` — Habits + Reminders parent plan (derivation
  logic, data model v2, CEO/Eng reviews, ACH matrix, SP-H1..H7).
- `sp-*.md` (both folders) — each sub-plan, with an **Implementation Result**
  section describing what actually shipped.
- `qa-report.md` (each folder) — AC-by-AC verdict, issue taxonomy, health score:
  MVP **96/100**, Habits **97/100** → SHIP.
- `test-specs.md` — Given/When/Then test contracts traced to ACs (MVP ~190; habits
  ~160).

## Fast facts

- **Toolchain:** FVM-pinned **Flutter 3.35.7 / Dart 3.9.2** — run `fvm flutter …`.
- **Architecture:** feature-first + light clean layers; shared framework-free
  primitives (`ProgressEngine`, `HabitEngine`, `DateRange`/`Period`, `ReadingEntry`,
  `civilDate`, `zeroFillByDate`, `isValidHhmm`) in `lib/core/` + `features/*/domain`.
- **One clamp, one "met" rule:** the `max(0, …)` day-delta is defined exactly once
  (`progress_engine.dart`) and `HabitEngine.isMet` is the single habit "met" rule —
  both grep-enforced.
- **Habits are derived** — no per-day check-in table; a habit's ✓/✗ comes from the
  global per-day total via `HabitEngine.isMet`, and its streak reuses
  `ProgressEngine.currentStreak` over **met-days** (never raw entry-days).
- **Dates:** reading-entry `date` = ISO `yyyy-MM-dd` **TEXT** (DST/timezone-proof);
  "today" is always an **injected clock**.
- **Non-obvious invariants:** the atomic transactional write path (`currentPage`
  invariant + `finishedAt` set/clear); the midnight-timer today-total rollover
  (reused by habit cubits); the today-cell **tri-state** (never ✗); **inexact**
  reminders behind one `ReminderScheduler` seam, init-isolated from DB recovery.
- **Schema/backup:** Drift at **v2** (migration v1→v2 fixture-verified); backup
  envelope **v2**, still reads v1.
- **Status:** **522 tests green**, analyze 0, `ProgressEngine`/`DateRange`/
  `HabitEngine` coverage 100%, QA **97/100 → SHIP**.
