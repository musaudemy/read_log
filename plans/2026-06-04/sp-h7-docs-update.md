---
name: sp-h7-docs-update
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H7 — Docs Update (Habits + Reminders)

## Goal
Update the living docs so the new feature, schema v2, notifications, and backup v2 are accurately
recorded.

## What to read first
- Final habits code; `CLAUDE.md`, `docs/INDEX.md`, `docs/architecture.md`, `docs/agents/CONTEXT-MAP.md`

## What to update
- `CLAUDE.md`:
  - Architecture tree → add `features/habits/**` + `core/notifications/reminder_scheduler.dart` + `Habits` table / Books reminder columns.
  - Stack table → add `flutter_local_notifications` / `timezone` / `flutter_timezone` (resolved versions).
  - "How a habit is evaluated" summary (met rule + streak reuse); note **schemaVersion is now 2** (update the migration section example).
  - Backup format → envelope **v2** (habits + reminders; reads v1).
  - Move "reminders/notifications" out of **Out of scope**; record categories/manual-override/reminder-flexibility as the new deferred TODOs (per CEO/Eng outcome).
- `docs/architecture.md` — habits layer + data model + the met/streak derivation (ASCII), the reminder/notification flow (schedule → fire → tap → `/book/:id`, boot reschedule), backup v2.
- `docs/agents/CONTEXT-MAP.md` — add the habits feature ownership + reminder infra.
- `README.md` — add Habits + reminders to the feature list; note notification permission on first reminder.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | `CLAUDE.md` reflects habits, schema v2, notifications deps, backup v2 |
| AC-2 | `docs/` explains the habit derivation + reminder flow + migration/backup changes |
| AC-3 | Deferred items (categories etc.) recorded per the review outcome |

## Agent
`context-collector` / docs.

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **Create `TODOS.md`** at repo root (it does not exist; both CEO & Eng flagged — the project currently files TODOs inline). Seed it with: **category-scoped habits** (hook columns landed → additive later), **manual habit-day override** (deferred; only if untracked-reading proves common), **count-target versioning** (interim = confirm dialog), **reminder flexibility** (per-weekday / multiple), **habit grid polish** (perfect-week accent, range completion %, resist heatmap clutter). Migrate the existing inline TODO-1/2/3 into it too.
- **Document the non-obvious decisions** so future maintainers don't "fix" them: the **category hook** (columns present, feature deferred), **retroactive count-target change** is intended, **inexact-alarm** timing is intended, the **today-cell tri-state** rule, and that the habit grid **reuses** the midnight-rollover mechanism.
- **CLAUDE.md:** bump schema to **v2**; add notification deps (`flutter_local_notifications`/`timezone`/`flutter_timezone`); backup envelope **v2 (reads v1)**; **move "reminders/notifications" out of Out-of-Scope**; note the nullable `categoryId` hook.

---

## Implementation Result (2026-06-04 — context-collector / docs)

**Status: DONE.** Markdown-only; no code/test/build touched (read-only inspection of
`lib/features/habits/**`, `lib/core/notifications/**`, `tables.dart`,
`app_database.dart`, `main.dart`, `router.dart` to verify every documented fact
against source). All three ACs met.

### Files created
- **`TODOS.md`** (repo root, new) — dated `[ ]/[~]/[x]` format. Habits/Reminders
  deferrals **TODO-H1..H5** (category-scoped habits + the landed hook; manual
  habit-day override; count-target versioning w/ confirm-dialog interim; reminder
  flexibility; grid polish w/ the "resist heatmap clutter" guardrail) + **migrated
  the MVP inline TODO-1/2/3** (backdated logging, pages-left/ETA, personal-best +
  quick-add) and "merge import". Plus a **"do not fix" design-notes** section
  (inexact alarms, fully-derived habits / met-days streak / tri-state today,
  retroactive target change, minimal app bar, the `categoryId` dead-weight columns,
  the grep-enforced single-definition seams) and the **device-only reminder
  checklist**.

### Files updated
- **`CLAUDE.md`** — overview now mentions habits + reminders; **Stack** table gains
  the 3 notification deps (resolved versions) + backup "v2 (reads v1)"; architecture
  tree adds `core/notifications/**`, `features/habits/**`, `core/utils/{zero_fill,hhmm}`,
  the 3rd tab, `main.dart` cold-start/init-isolation note + a **schema-v2 tables**
  sub-table; new **"How a reading habit is evaluated"** section (met rule + met-days
  streak + tri-state today + midnight reuse, ASCII) and a **"Reminders"** section
  (inexact, warm+cold tap, reschedule, init isolation, permission); **"Adding a Drift
  migration"** rewritten for **v1→v2 already done** (next step `2→3`); **Backup
  format → envelope v2 (reads v1)**; **reminders/notifications removed from
  Out-of-Scope** + `categoryId` hook note + pointer to `TODOS.md`; **Status** line →
  522 / analyze 0 / `HabitEngine` 100% / QA 97/100, schema v2 / backup v2;
  `habit_dao.g.dart` added to the generated-files list.
- **`README.md`** — feature list gains **Reading habits** + **Per-book reminders**;
  backup line notes habits/reminders + old-file import; offline line notes local-only
  notifications; new **reminder permission / "around HH:mm"** callout; test count
  301→**522** + QA 96→**97**; docs links add the habits plan + `TODOS.md`.
- **`docs/architecture.md`** — §1 nav table → `Books｜Habits｜Stats` + `/habit/*` +
  `/not-found` + nudge-to-Books; DI bullet adds `HabitDao`/`HabitRepository`/
  `ReminderScheduler` (+dispose, optional seam); §2 data model → **3 tables, schema
  v2** (Books reminder/category cols + the new `Habits` table); **new §3a habit
  derivation** (full ASCII + the 4 invariants + UI surface); **new §5a reminders**
  (schedule→fire→tap→`/book/:id`, cold-start, reschedule, init isolation, ASCII);
  §6 backup → **v2 envelope** (habits[] + reminder/category fields, reads v1, raw
  habit insert, post-commit reschedule, grid+streak round-trip); §7 → **v1→v2 done**
  + fixture + next `2→3` + the `categoryId`-hook callout; §8 testing topology adds
  `HabitEngine`, the migration fixture, `ReminderScheduler` mocking, and the habits
  e2e.
- **`docs/INDEX.md`** — intro + "read in this order" (incl. `TODOS.md` as #5) + the
  two-plan source-of-truth + fast facts (habit engine, derived/met-days, tri-state,
  schema/backup v2, status 522 / 97) all updated.
- **`docs/agents/CONTEXT-MAP.md`** — new **SP-H1..H7** ownership sub-table; "I need
  to change X" gains habit engine / grid-derivation / habit UI / reminders /
  manifest / `hhmm` / `zero_fill` rows and updates the migration + backup rows to v2;
  shared-`core/` table adds `HabitEngine`, `zeroFillByDate`, `isValidHhmm`,
  `ReminderScheduler` + a habits cross-feature-reuse note.

### Acceptance Criteria
- **AC-1** — `CLAUDE.md` reflects habits, schema v2, notification deps, backup v2. ✔
- **AC-2** — `docs/` explains the habit derivation + reminder flow + migration/backup
  changes (with ASCII). ✔
- **AC-3** — Deferred items recorded per the review outcome (`TODOS.md` + the "do not
  fix" notes; inline TODO-1/2/3 migrated). ✔

### Notes for the Architector
- Constraint honoured: **markdown only**; `lib/`, `test/`, `android/`, `pubspec.yaml`
  untouched; no build/test run; no Task tool use.
- Facts verified against source — notably: `schemaVersion == 2` &
  `onUpgrade if (from < 2)` (`app_database.dart`); resolved deps
  `flutter_local_notifications 20.1.0` / `timezone 0.10.1` / `flutter_timezone 5.1.0`
  (SP-H4 result); the met-days streak input, tri-state `HabitDay`, and `idForBook`/
  inexact mode (`habit_repository_impl.dart`, `reminder_scheduler.dart`); cold-start
  `resolveInitialLocation` + isolated `armReminders` (`main.dart`).
- The MVP architecture note about 3 deferred **inline-source** ASCII diagrams (in
  `lib/` doc-comments) is unchanged — still a `lib/` edit, out of this sub-plan's
  markdown-only scope.
- Remaining `301` / `96/100` mentions are intentional, explicitly-labelled MVP
  baselines.
