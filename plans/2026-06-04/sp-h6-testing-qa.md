---
name: sp-h6-testing-qa
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H6 — Testing & QA (Habits + Reminders)

## Goal
Bring the feature to the project's quality bar: full suite green, habit engine ≥90%, reminder
scheduling covered (mocked), an end-to-end habit flow, and a QA pass against the ACH matrix.

## What to read first
- Parent plan ACH matrix; each SP-H* test section
- `plans/2026-06-01/test-specs.md` (style) + `~/.claude/skills/testing/{issue-taxonomy,health-score-rubric}.md`, `flutter-testing.md`
- Existing `test/e2e/golden_flow_test.dart` (the `tester.runAsync()` + in-memory Drift technique that avoids the FakeAsync hang)

## Scope
- **Unit:** `HabitEngine.isMet`/`bestStreak` ≥90% (table-driven); confirm streak reuses `ProgressEngine.currentStreak` (grep: one `isMet`).
- **Migration:** v1→v2 preserves data (ACH-11) — open a seeded v1 DB as v2.
- **DAO/repo (in-memory Drift):** habit CRUD/archive; `watchHistory` zero-fill + live update after a page write; streak/best.
- **Bloc:** HabitsCubit / HabitFormCubit (validation, type-switch target) / HabitDetailCubit (range expand); reminder toggle path (mocked `ReminderScheduler`).
- **Widget:** HabitTile, HabitHistoryGrid (3-week, not-met cells, a11y), form, Habits tab nav, reminder switch+time.
- **Reminders:** `ReminderScheduler` over a mocked plugin (schedule next HH:mm, stable id, payload, cancel, rescheduleAll, denial path).
- **Backup:** v2 round-trip + v1 read (from SP-H5) integrated in the suite.
- **E2E (headless, `runAsync` + real in-memory DB):** create count habit (target 50) → log 30 pages today → habit shows ✗/streak 0 → log 25 more (55 total) → habit ✓, streak 1 → relaunch persists; verify a 2nd book's pages also count toward the same habit (ACH-06).

## QA
- AC-by-AC (ACH-01..12 + NF) pass/fail with covering TC ids; issue taxonomy + severity; health score.
- Device manual checklist for reminders (fires at time, tap → book, survives reboot, permission denial) — documented (can't fully automate in CI).
- Fix loop (max 3) → escalate.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Every ACH-* has ≥1 passing test (reminder device-only items noted) |
| AC-2 | HabitEngine coverage ≥90%; single `isMet` (ACH-NF2/NF3) |
| AC-3 | Headless habit E2E passes in `fvm flutter test` |
| AC-4 | `fvm flutter analyze` 0; full suite green; `dart format` idempotent (ACH-NF4) |
| AC-5 | QA report written with health score |

## Tests
This IS the test sub-plan — deliverable = green suite + habit E2E + `plans/2026-06-04/qa-report.md`.

## Agent
`testing` + `flutter-tester`; `flutter-debugger` for failures.

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
**Promote to named ACs (the project's invariant style):**
- **Count-streak from met-days** (Eng A-1 / ACH-13): count target 50, read 10/day ×5 → grid all ✗ **and streak 0**.
- **v1→v2 migration fixture** (Eng A-4 / ACH-18): seed a real v1 DB → upgrade → assert data intact + old book `reminderEnabled==false` + `Habits`/both `categoryId` columns present + FK ON.
- **Anti-duplication grep** (Eng Q-1): `isMet` defined once; `HabitEngine` doesn't redefine `currentStreak`; `max(0,` still single.
- **Backup grid round-trip** (Eng A-8 / ACH-17): habit grid + streak identical post-import; **v1 file imports** (habits=[], reminders off); version>2 rejected.

**Add tests:**
- Today-cell tri-state + streak consistency (Eng A-2 / ACH-14): today-not-yet-met → neutral cell (not ✗), streak counts prior run.
- Mid-history count-target change → past days re-evaluate; confirm dialog shown (Dec 4B / F-2).
- Archived habit: excluded from list; detail renders history **bounded at `archivedAt`**; un-archive (E-4).
- `ReminderScheduler` (mocked plugin): `inexactAllowWhileIdle` mode asserted, stable id, payload, cancel, rescheduleAll-enabled-only (A-5.1).
- Scheduler-init failure does NOT trigger the DB-recovery screen (Eng A-6 / ACH-16) — isolated try/catch.
- `HabitsCubit` issues a **single** per-day-totals subscription (not one per tile) (Eng P-1).

**Device-only manual checklist (CI can't cover):** reminder fires ~HH:mm; tap deep-links **cold + warm** (ACH-15); survives reboot; permission denial degrades. Document explicitly.

---

## Implementation Result (2026-06-04 — testing agent)

**Status: DONE.** All Acceptance Criteria met. The feature was built test-first against `test-specs.md`
(~160 TCs), so SP-H6's audit found every critical ACH already covered by a passing test; the one net-new
automated deliverable required here was the headless habit E2E.

### Verification (pasted outputs)
- `fvm flutter test` → **522 passed**, 0 failed, 0 skipped (baseline 521 + 1 new habit E2E).
- `fvm flutter analyze` → **No issues found! (0)**.
- `fvm flutter test --coverage` → **`HabitEngine` = 100% (17/17 lines)** — gate ≥90% **met**.
- `fvm dart format --output=none --set-exit-if-changed lib test` → **167 files, 0 changed** (idempotent, ACH-NF4).
- Anti-duplication greps: `bool isMet(` defined **1×** (`habit_engine.dart:30`); **0** `currentStreak`
  definitions under `lib/features/habits/` (repo+cubit reuse `ProgressEngine.currentStreak`); `max(0,` **1×**
  (`progress_engine.dart:31`).

### AC check
- **AC-1** ✅ Every ACH-01..18 + NF1..NF4 has ≥1 passing TC (22/22 PASS; reminder device-physical items
  covered headless at the logic level + flagged for the manual checklist). See QA report matrix.
- **AC-2** ✅ HabitEngine 100% (≥90%); single `isMet`, no duplicate `currentStreak` (ACH-NF2/NF3).
- **AC-3** ✅ Headless habit E2E (`test/e2e/habits_flow_test.dart`, TC-HINT-001) passes in `fvm flutter test`.
- **AC-4** ✅ analyze 0; full suite green; `dart format` idempotent (ACH-NF4).
- **AC-5** ✅ QA report written: `plans/2026-06-04/qa-report.md` — **Health Score 97/100 → SHIP**.

### Deliverables
- **NEW:** `test/e2e/habits_flow_test.dart` — 7-step headless habit golden flow (TC-HINT-001), covering
  ACH-01/03/04/05/06/12/13/14, over the **real** DI graph + real in-memory Drift + real `BackupService`,
  using the `golden_flow_test.dart` `runAsync`-style technique. Stubbed boundary (documented in-file): noop
  `ReminderScheduler` + noop midnight scheduler; habit derivation is fully real; relaunch uses a real
  temp-file DB with two cold starts.
- **NEW:** `plans/2026-06-04/qa-report.md` — ACH-by-ACH matrix, issue taxonomy (0/0/0/0), health score 97/100,
  the explicit **device-only reminder manual checklist**, anti-duplication + coverage confirmation.

### Critical-AC audit (all pre-existing, confirmed green this pass)
ACH-13 count-streak-from-met-days `TC-HREPO-013`; ACH-14 today-never-✗ `TC-HREPO-014/015` + `TC-HWID-GRID-002`;
ACH-18 v1→v2 migration fixture `TC-HMIG-001`; ACH-17 backup grid+streak round-trip `TC-HBAK-SVC-002` + v1 read
`TC-HBAK-005`; reminders inexact-mode `TC-REM-003`, init-isolation `TC-REM-040`, dispose-on-reset
`TC-REM-041`, cold-start `TC-REM-031`, cancel-on-delete `TC-REM-005b`; single-subscription
`TC-HBLOC-LIST-006`; mid-history target-change re-eval `TC-HREPO-032` + confirm dialog `TC-HWID-FORM-003`;
archived bounded@archivedAt `TC-HREPO-033` + un-archive `TC-HDAO-010`.

### Bugs found / fixed / escalated
- **Found: 0. Fixed: 0. Escalated: 0.** No production code was modified. No TC was weakened or deleted.
- The only iteration was on the new E2E itself: awaited the detail cubit's **settled** emission
  (`currentStreak >= 1 && bestStreak >= 1`) instead of the first `currentStreak >= 1`, because the cubit
  merges three reactive sources plus a one-shot `bestStreak` future (the future can land one microtask later).
  Correct cubit design; the test observes the converged snapshot (mirrors the MVP golden flow). Not a product bug.

### Not done (out of scope per brief)
- APK build — explicitly **not attempted** (no Android toolchain target here).
- Physical-device reminder behaviours — **cannot** run in CI (no emulator / device-only notification surface);
  documented as the manual checklist in the QA report (logic is covered headless).
