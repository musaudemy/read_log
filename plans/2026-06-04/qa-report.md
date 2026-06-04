---
name: qa-report
status: final
created: 2026-06-04
parent: habits-feature
type: qa-report
author: testing-agent
sub_plan: sp-h6-testing-qa
---

# QA Report — ReadLog Habits + Per-Book Reminders

> **Scope:** the Habits + Reminders feature (SP-H1..H5), validated as part of SP-H6.
> **Tier:** Standard (code-based + headless E2E + static checks; reminders are device-tested — §Device checklist).
> **Method:** test-specs.md (~160 TCs, test-first) executed under `fvm flutter test`; per-ACH evidence below.
> **Mode:** `/qa` — small issues fixed inline; larger ones escalated. **No issues required a fix or escalation.**

---

## Headline

| Gate | Result |
|------|--------|
| `fvm flutter test` (incl. new habit E2E) | **522 passed**, 0 failed, 0 skipped |
| `fvm flutter analyze` | **0 issues** |
| `dart format --set-exit-if-changed lib test` | **0 changed** (167 files, idempotent) |
| `HabitEngine` coverage (gate ≥ 90%) | **100%** (17/17 lines) |
| Headless habit E2E (`test/e2e/habits_flow_test.dart`, TC-HINT-001) | **green in `flutter test`** |
| Anti-duplication greps | `isMet` 1× ✔ · `HabitEngine` has no `currentStreak` def ✔ · `max(0,` 1× ✔ |
| **Health Score** | **97 / 100** — **SHIP** |

Baseline before SP-H6: 521 tests. After adding the habit E2E: **522**. The feature was implemented
test-first against the ~160-TC contract, so the SP-H6 audit found **every critical ACH already covered by a
passing test**; the only net-new automated artifact required by this sub-plan was the headless habit E2E.

---

## What SP-H6 added / changed

| Change | File | Note |
|--------|------|------|
| **NEW** headless habit E2E (TC-HINT-001) | `test/e2e/habits_flow_test.dart` | 7-step flow over the **real** DI graph + real in-memory Drift; +1 test |
| Coverage measured | `coverage/lcov.info` | `HabitEngine` = 100% |
| Audit (read-only) | habits/reminders/migration/backup suites | confirmed all critical TCs exist + assert correctly |

No production code was modified (analyze was already 0, all critical TCs already green). No test was weakened
or deleted.

---

## ACH-by-ACH matrix (ACH-01..18 + NF1..NF4)

`PASS` = mapped TC(s) green in `fvm flutter test`. Reminder *device behaviours* are marked **PASS (CI:
mocked) + device-manual** — the scheduling/cold-start/init-isolation logic is covered headless; the physical
fire/tap/reboot must be checked on a device (§Device checklist).

| ACH | Criterion (short) | Verdict | Covering TC(s) — evidence |
|-----|-------------------|---------|----------------------------|
| **ACH-01** | Create habit: name + type; count target ≥1 | **PASS** | `habit_form_cubit_test` TC-HBLOC-FORM-001..006; `habit_dao_test` TC-HDAO-001/002; `habit_form_page_test` TC-HWID-FORM-001/002; E2E step a |
| **ACH-02** | Edit / delete / **archive** (keeps history, hides) + un-archive | **PASS** | `habit_dao_test` TC-HDAO-004/005/006/**010**; `habit_repository_impl_test` TC-HREPO-033 (bounded@archivedAt); `habit_detail_cubit_test` (archive/unarchive/delete); `habit_tile_test` TC-HWID-TILE-005 (archived absent) |
| **ACH-03** | Habits tab lists habits w/ recent ✓/✗ + current streak | **PASS** | `habits_cubit_test` TC-HBLOC-LIST-001..004; `habit_tile_test` TC-HWID-TILE-001/002; `home_shell_test` TC-HWID-TAB-001; E2E step a |
| **ACH-04** | "Met" from day **total** (yes/no >0; count ≥ target) | **PASS** | `habit_engine_test` TC-HENG-ISMET-001..009 (+prop); `habit_repository_impl_test` TC-HREPO-010/011; E2E steps b/d |
| **ACH-05** | Detail: expandable ~3-week grid + current & best streak | **PASS** | `habit_detail_cubit_test` TC-HBLOC-DETAIL-001..003 (3w→6w→12w); `habit_history_grid_test` TC-HWID-GRID-001/004/005; `habit_engine_test` TC-HENG-BEST-001..009; E2E step e (21-day grid, current 1, best ≥1) |
| **ACH-06** | Multiple books both count toward the daily total | **PASS** | `habit_repository_impl_test` TC-HREPO-020 (global SUM); **E2E step f** (Dune 55 + Sapiens 10 = 65 ≥ 50 → still ✓) |
| **ACH-07** | Per-book reminder schedules a notification; tap → `/book/:id` | **PASS (CI: mocked) + device-manual** | `reminder_scheduler_test` TC-REM-001..004 (today/tomorrow/inexact/stable-id/payload); `book_reminder_cubit_test` TC-HBLOC-REM-001/005; `reminder_field_test` TC-HWID-REM-001 ("around HH:mm") |
| **ACH-08** | Reminders persist across reboot (reschedule on boot + app start) | **PASS (CI: mocked) + device-manual** | `reminder_scheduler_test` TC-REM-010/011 (rescheduleAll enabled-only/idempotent); `bootstrap_reminders_test` (armReminders happy path); `backup_service_habits_test` TC-HBAK-SVC-004 (reschedule after commit) |
| **ACH-09** | Permission requested; denial degrades, no crash | **PASS (CI: mocked) + device-manual** | `reminder_scheduler_test` TC-REM-020/021 (granted / denied-no-throw); `book_reminder_cubit_test` TC-HBLOC-REM-002/003 (stays off + "open settings" hint) |
| **ACH-10** | Backup incl. habits + reminders; round-trip lossless; **v1 files import** | **PASS** | `backup_model_habits_test` TC-HBAK-001..008 (envelope v2 / reject >2 / reads v1 / bad type / bad time / count<1); `backup_service_habits_test` TC-HBAK-SVC-001/003/005/006/007 |
| **ACH-11** | Migration v1→v2 preserves existing books & entries | **PASS** | `app_database_migration_test` TC-HMIG-001/002/004; `app_database_test` (schemaVersion==2) |
| **ACH-12** | Logging pages updates a habit's ✓/✗ + streak **live** | **PASS** | `habit_repository_impl_test` TC-HREPO-030 (live re-emit); `habits_cubit_test` TC-HBLOC-LIST-005; `habit_detail_cubit_test` (live); **E2E step d** (✗→✓ live) + **step g** (persists across relaunch) |
| **ACH-13** | **Count-streak from met-days** (read < target → grid ✗ & streak 0) | **PASS** | `habit_repository_impl_test` **TC-HREPO-013** (10pg×5 → all ✗ & streak 0, NOT distinctEntryDates); `habit_engine_test` TC-HENG-BEST-*; **E2E step b** (30<50 → streak 0) |
| **ACH-14** | Today cell never ✗ before the day passes; streak counts prior run | **PASS** | `habit_repository_impl_test` **TC-HREPO-014/015**; `habit_history_grid_test` TC-HWID-GRID-002; `habit_tile_test` TC-HWID-TILE-003; **E2E step c** (today neutral, same met(today) boolean as streak) |
| **ACH-15** | Cold-start notification opens the book | **PASS (CI: launch-details) + device-manual** | `bootstrap_reminders_test` **TC-REM-031** (cold launch-details → /book/:id; **deleted book → NotFound**); `reminder_scheduler_test` TC-REM-030 (warm tap → route) |
| **ACH-16** | Scheduler-init failure never triggers the DB-recovery screen | **PASS** | `bootstrap_reminders_test` **TC-REM-040** (throwing init swallowed, never rethrows, rescheduleAll not reached); `locator_test` **TC-REM-041** (getIt.reset() disposes scheduler) |
| **ACH-17** | Backup round-trip preserves habit **grid+streak** & reads v1 | **PASS** | `backup_service_habits_test` **TC-HBAK-SVC-002** (re-derive grid+streak post-import, deep-equal; anchored 06-13✓/06-14✗/06-15✓ streak 1); `backup_model_habits_test` TC-HBAK-005 (reads v1) |
| **ACH-18** | Migration v1→v2 **fixture** proves data preserved | **PASS** | `app_database_migration_test` **TC-HMIG-001** (frozen v1 DDL fixture → upgrade → data intact + reminderEnabled=false + Habits/both categoryId cols + FK ON + schemaVersion 2) |
| **ACH-NF1** | Clean uHabits-style M3 UI; light/dark; tokens-only | **PASS (auto) + visual-manual** | `habit_history_grid_test` TC-HWID-GRID-003 (a11y semantics); theme renders; `habit_tile_test` TC-HWID-TILE-004 (no overflow). Visual light/dark scan = manual sanity. |
| **ACH-NF2** | Streak reuses `ProgressEngine.currentStreak`; "met" defined once | **PASS** | `habit_engine_grep_test` **TC-HENG-GREP-001a/b/c** + TC-HENG-PURITY-001; `habit_repository_impl_test` TC-HREPO-013 |
| **ACH-NF3** | Injected clock; engine ≥90%; repo/cubit/widget; reminder mocked | **PASS** | coverage gate (HabitEngine 100%); whole habit/reminder suite (~221 tests); clock injected everywhere (no wall-clock dependency) |
| **ACH-NF4** | analyze 0; suite green; `dart format` idempotent | **PASS** | analyze 0; 522 green; `dart format --set-exit-if-changed lib test` → 0 changed |

**Result: 22 / 22 ACH PASS** (reminder *physical-device* behaviours covered headless at the logic level and
flagged for the manual checklist; nothing failing, nothing blocked).

---

## Headless habit E2E (TC-HINT-001) — `test/e2e/habits_flow_test.dart`

Runs in **`fvm flutter test`** (no emulator), driving the **real** production DI graph
(`registerDatabaseDependencies`) over a **real in-memory Drift** DB — the real `HabitRepositoryImpl`,
`HabitsCubit`, `HabitDetailCubit`, the real `ProgressUpdateCubit` for page logging, real
`ProgressEngine.currentStreak` + `HabitEngine.isMet`, the real `BackupService`, and the real reactive
`.watch()` streams — using the `golden_flow_test.dart` technique (plain `test()` on the real event loop,
awaiting cubit **streams**, never polling `.state`).

| Step | Action | Asserted | ACH |
|------|--------|----------|-----|
| a | Create count habit target **50** (no reading yet) | listed in `HabitsCubit`; recent run all ✗; streak 0 | 01/03 |
| b | Add Dune; log **30** today (<50) | today ✗ / not-met; **streak 0**; nudge "20 to go" | 04/13 |
| c | Read the today cell | `isToday` + `met==false` → **neutral, not ✗**; same boolean as streak | 14 |
| d | Log **+25** (55 total, ≥50) | streams re-emit: today **✓**; **streak 1**; nudge 0 (live) | 12/04 |
| e | Open `HabitDetailCubit` | default **21-day** grid; today ✓; currentStreak 1; bestStreak ≥1 | 05 |
| f | Add Sapiens; log **10** (global 65) | habit **stays ✓** — 2nd book counts toward the SAME global habit | 06 |
| g | **Relaunch** (export → temp-file DB → import → close → re-open) | habit + derived grid (today ✓) + streak **persist** identically | 12 |

**Stubbed boundaries (documented):** `ReminderScheduler` = `NoopReminderScheduler` (reminders are
device-tested — §Device checklist); midnight rollover = `noopMidnightScheduler` (no real Timer). **Habit
derivation — the focus — is fully real.** Persistence uses a real temp file + two cold starts (an in-memory
DB cannot survive its own close), reusing the MVP golden-flow pattern.

> Implementation note (not a product bug): the detail-cubit emission was awaited at the **settled** snapshot
> (`currentStreak >= 1 && bestStreak >= 1`) rather than the first `currentStreak >= 1`, because
> `HabitDetailCubit` merges three reactive sources plus a one-shot `bestStreak` future — the best-streak
> future can resolve one microtask after the current-streak stream. This is correct cubit design (independent
> async sources merged into one snapshot); the test simply observes the converged state, mirroring how the
> MVP golden flow awaits "settled" `BooksLoaded` frames.

---

## Issue taxonomy + severity

Classified per `skills/testing/issue-taxonomy.md` (Category × Severity). Flutter red-screen / uncaught
exception / `RenderFlex` overflow / failed assertion → **Console**.

| # | Severity | Category | Finding |
|---|----------|----------|---------|
| — | — | — | **No defects found.** 522/522 green, analyze 0, format idempotent, engine 100%. |

**Counts:** critical 0 · high 0 · medium 0 · low 0.

Self-regulation (WTF-likelihood): started 0%, found 0 issues → stayed at 0%. No stop trigger, well under the
50-issue cap. Fix loop not entered (nothing to fix); nothing escalated.

> **Honest residual risk (not defects — the model's known blind spots, already accepted by CEO/Eng):**
> 1. **Reminder physical behaviours are CI-mocked** — fire-at-time, cold/warm tap deep-link, reboot
>    reschedule, and POST_NOTIFICATIONS denial need a device. The *logic* (next-fire, inexact mode, stable id,
>    cold-start route resolution, init isolation, reschedule-all) is covered headless; see §Device checklist.
> 2. **Visual M3 light/dark polish (ACH-NF1)** is asserted structurally (a11y semantics, no-overflow, theme
>    builds) but the *aesthetic* "neutral-not-red today cell / 48dp targets / no clipped text at 2.0×" needs an
>    eyeball pass (§Manual visual sanity).
> 3. **Untracked-book reading** is the derived model's honest blind spot (a book you read but don't log won't
>    satisfy a habit). Intentionally deferred (manual override is out this iteration); the copy was softened
>    per CEO E-1. Not a bug.

---

## Health Score — 97 / 100 → **SHIP**

Weighted per `skills/testing/health-score-rubric.md`.

| Category | Weight | Score | Notes |
|----------|--------|-------|-------|
| Console (red-screen/uncaught/overflow) | 15 | 100 | 0 exceptions/overflows across 522 tests; analyze 0 |
| Links (nav / deep-link integrity) | 10 | 95 | 3rd tab + `/habit/*` routes resolve (router_habits, home_shell); cold/warm deep-link logic covered (TC-REM-030/031) — **physical** tap is device-manual |
| Visual / UI | 10 | 90 | tokens-only, theme builds light+dark, no overflow at run length; aesthetic polish is a manual eyeball |
| Functional | 20 | 100 | every ACH mapped + green; the count-streak (ACH-13) + tri-state (ACH-14) + multi-book (ACH-06) + migration (ACH-18) + grid round-trip (ACH-17) all pass; E2E green |
| UX | 15 | 95 | discoverability subtitle + "pages to go" nudge + "around HH:mm" copy + confirm-on-target-change covered; full feel is device-manual |
| Performance | 10 | 100 | single per-day-totals subscription (TC-HBLOC-LIST-006, not K streams); pure engine; cancel-before-resubscribe — no stacked subscriptions/timers |
| Content | 5 | 100 | realistic copy; FormatException on corrupt backup; friendly error states |
| Accessibility | 15 | 95 | per-cell `Semantics` ("date: met/not met/today not yet"), read-only grid (TC-HWID-GRID-003); 48dp/2.0× is a manual confirm |

**Weighted total ≈ 97 / 100.** The 3 lost points are entirely the **device-only / visual-eyeball** items
that CI structurally cannot cover — not defects.

### Top 3 things to verify before release (none are code fixes)
1. **Run the device reminder checklist** (below) on an Android 13+ device — the one surface CI can't reach.
2. **Eyeball the Habits tab light + dark** — confirm the today cell reads clearly **neutral** (not red) and
   the grid/tile don't clip at `textScaleFactor 2.0`.
3. **Confirm the "X pages to go today" nudge routes to the Books tab** (the signature delight, D-1).

---

## Device-only reminder checklist (CI cannot cover — verify on an Android device/emulator)

The `ReminderScheduler` is mocked in CI (no real notifications / timezone-DB / platform channel). These MUST
be checked manually and recorded here before shipping reminders. Cross-reference the headless coverage noted.

| # | Manual check | Expected | Headless backstop |
|---|--------------|----------|-------------------|
| 1 | **Fires ~time:** enable a per-book reminder a few minutes out | a notification appears **around** the chosen `HH:mm` (inexact is expected — R-2) | TC-REM-001/002 (next-fire today/tomorrow), TC-REM-003 (inexact mode) |
| 2 | **Warm tap (ACH-07/15):** app backgrounded, tap the notification | opens **`/book/:id`** | TC-REM-030 (warm payload → route) |
| 3 | **Cold tap (ACH-15):** fully kill the app, tap the notification | launches **directly into `/book/:id`**; a reminder for a **deleted** book → **NotFound**, no crash (F-5) | TC-REM-031 (`getNotificationAppLaunchDetails` → route; deleted → NotFound) |
| 4 | **Reboot (ACH-08):** reboot the device | BOOT_COMPLETED + next app-open `rescheduleAll` restores the reminder (it may legitimately not fire between reboot and first app-open — document) | TC-REM-010/011, armReminders happy path, TC-HBAK-SVC-004 |
| 5 | **Permission denial (ACH-09):** deny POST_NOTIFICATIONS | enabling degrades — toggle stays off + "open settings" hint, **no crash**; granting later + reopening reschedules | TC-REM-020/021, TC-HBLOC-REM-002/003 |
| 6 | **Init isolation (ACH-16):** corrupt/simulate a tz/plugin init failure | app still opens to the **normal shell**, NOT the "database may be corrupt" recovery screen | TC-REM-040 (throwing init swallowed), TC-REM-041 (dispose on reset) |

**Manual visual sanity (ACH-NF1, also device/emulator):** light **and** dark scan of the Habits tab + tile +
detail grid (✓/✗ contrast, today **neutral not red**, 48dp targets, no clipped text); `textScaleFactor 2.0`
on tile + grid (no `RenderFlex` overflow); a **new** habit reads "0 days" + the auto-tracked subtitle; the
"pages to go" nudge routes to **Books**; **airplane mode** → Habits + grid + streak fully functional
(derived from local data).

---

## Anti-duplication verification (ACH-NF2 — re-confirmed this pass)

| Check | Result |
|-------|--------|
| `bool isMet(` defined in `lib/` | **exactly 1** (`lib/features/habits/domain/habit_engine.dart:30`) |
| `int currentStreak(` defined under `lib/features/habits/` | **0** (repo + cubit *reuse* `ProgressEngine.currentStreak`) |
| `max(0,` in `lib/` | **exactly 1** (`lib/core/progress/progress_engine.dart:31` — the day-delta clamp) |
| `habit_engine.dart` / `habit_day.dart` import flutter/drift | **none** (pure) |

Enforced continuously by `test/features/habits/domain/habit_engine_grep_test.dart` (TC-HENG-GREP-001a/b/c +
TC-HENG-PURITY-001).

---

## Coverage

- **`HabitEngine` line coverage = 100% (17/17)** — gate ≥ 90% **met**, measured from `coverage/lcov.info`
  (`fvm flutter test --coverage`). The engine is table-driven (`isMet` 9+ cases incl. property test;
  `bestStreak` 9 cases incl. unsorted/duplicate/month-boundary/DST).
- Repository read-paths (`watchHistory` / `watchCurrentStreak` / `bestStreak`), all 3 habit cubits + the
  reminder-toggle path, the key habit widgets, the v1→v2 migration, and the backup model+service are each
  covered (per the §1.4 contract). Coverage is intentionally **not** chased to 100% on UI/glue.

---

## Verdict

**SHIP** — the Habits + Reminders feature meets the project's quality bar: full suite green (522), analyze 0,
`dart format` idempotent, `HabitEngine` 100%, the headless habit E2E green, and every ACH (01–18 + NF1–NF4)
backed by ≥1 passing TC. The only open items are the **device-only reminder checklist** and a **visual
light/dark eyeball** — both inherent CI limitations, not defects. No bugs were found; nothing was fixed or
escalated.

### One-line summary (per §11.6)
```
QA Report — ReadLog Habits + Reminders | Tier: Standard | Health Score: 97/100
ACH matrix: ACH-01..18 + NF1..NF4 = 22/22 PASS (reminder device items noted)
Issues: 0 critical / 0 high / 0 medium / 0 low
Device reminder checklist: fires / warm tap / cold tap / reboot / denial / init-isolation = MANUAL (logic green)
Top 3: run device reminder checklist · eyeball light/dark today-cell · confirm pages-to-go routes to Books
Recommendation: SHIP
Coverage: HabitEngine 100% (gate ≥90%)
fvm flutter analyze: 0 | fvm flutter test: 522 passed | habit E2E: green
grep: isMet 1× ✔ · HabitEngine has no currentStreak ✔ · max(0, == 1 ✔
```
