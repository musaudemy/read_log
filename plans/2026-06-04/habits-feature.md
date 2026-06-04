---
name: habits-feature
status: done
created: 2026-06-04
parent: null
type: parent-plan
project: read_log
---

# ReadLog — Reading Habits + Per-Book Reminders

> Add a **Habits** bottom tab: user-defined **reading goals** (yes/no or count) that
> **auto-derive** from the existing daily pages-read data, shown uHabits-style as a
> per-day ✓/✗ grid (expandable to 3 weeks) with streaks. Plus **per-book daily
> reminders** to nudge the user to log progress. Offline, Android-first — extends
> ReadLog v1.0.0.

---

## Goal

1. A new **Habits** tab where the user creates reading goals and sees streak progress.
2. Two habit types: **yes/no** ("read today") and **count** ("read ≥ N pages/day").
3. Habits **auto-evaluate** from the app's existing per-day total pages — no manual
   logging. Multiple simultaneous books all count toward the global daily total.
4. Clean, minimal uHabits-style ✓/✗ history grid, **expandable to a 3-week view**, + streak.
5. **Per-book reminders**: optional daily local notification → opens that book to log.

---

## Q&A (Phase 2 — answered 2026-06-04)

| # | Question | Answer |
|---|----------|--------|
| 1 | Generic habits vs reading-linked? | **Reading-only, auto-linked** to page data |
| 2 | Quick-entry from notifications? | **Not needed** — habits auto-derive. Notifications become **per-book "update progress" reminders** instead |
| 3 | Habit granularity: global vs per-book? | **Global** (total pages across all books). *Future idea:* book **categories** + category-scoped habits → **deferred** ("check what CEO & Eng think") |
| 4 | Reminders this iteration? | **Yes — per-book reminder time** (optional, opens the book) |

---

## Decisions (defaults — confirm at approval gate)

| Area | Decision | Rationale |
|------|----------|-----------|
| Habit = | a **goal definition** (name, type, target). **No check-in table** | The daily ✓/✗ is *derived* from `ReadingEntries`; nothing to store per day |
| "Met" rule | yes/no → `dayTotalPages > 0`; count → `dayTotalPages ≥ targetPages` | One pure rule in `HabitEngine` (single source) |
| Day total | Σ `pagesRead` for the day across **all** books (existing aggregation) | Matches the app's "today's total"; 2 books both count |
| Streak | **reuse `ProgressEngine.currentStreak`** over the habit's *met-days* | Single source; today-unlogged doesn't break it until the day passes |
| History grid | list row shows recent days that fit; **detail shows an expandable ~3-week (21-day) grid** | The screenshot's row is too small (user ask) |
| Reminders | one optional daily reminder **per book** (`HH:mm` local) → notification → opens `/book/:id` | `flutter_local_notifications` + `timezone`; no action buttons |
| Storage | new `Habits` table; reminder columns on `Books` — Drift **migration v1→v2** | Documented migration process (CLAUDE.md) |
| Backup | extend JSON envelope (habits[] + book reminder fields); **bump backup schemaVersion 1→2**, still **read v1** files | Keep the safety net complete + backward-compatible |
| Manual override | **out** for now (fully derived) — flagged for CEO expansion | User chose auto-link knowing this |
| Notifications deps | `flutter_local_notifications` + `timezone` (+ `flutter_timezone` for local zone) | Standard; pin for Flutter 3.35.7 / Dart 3.9.2 |

---

## How a habit is evaluated (the core logic)

```
For habit H (type, targetPages) and day D:
    dayTotal(D) = Σ pagesRead where date = D            // existing ReadingEntryDao.sumByDateInRange
    met(H, D)   = H.type == yesno ? dayTotal(D) > 0
                                  : dayTotal(D) >= H.targetPages     // HabitEngine.isMet (one definition)

Grid over [start..today]  = [ (D, met(H, D)) for D in daysIn(range) ]   // zero-filled, DST-safe daysIn()
Current streak            = ProgressEngine.currentStreak(metDates, today)   // REUSE core; today-unmet ≠ broken
Best streak               = longest run of consecutive met days (HabitEngine, pure)
```

- **Retroactive:** a newly-created habit immediately shows past performance (its grid is
  derived from historical reading data). No backfill needed.
- **No new "today" semantics:** reuses the existing injected-clock civil-date "today".
- **Reactivity:** the grid/streak ride the same Drift `.watch()` streams as Stats, so logging
  pages updates a habit's ✓/✗ live.

---

## Architecture (extends the existing feature-first layout)

```
lib/
  core/
    database/
      tables.dart            # + Habits table; + Books.reminderEnabled / Books.reminderTime
      app_database.dart      # schemaVersion 1 → 2 + onUpgrade step; regenerate *.g.dart
      daos/habit_dao.dart    # CRUD + watch; reuses ReadingEntryDao.sumByDateInRange for grids
    notifications/           # NEW shared infra
      reminder_scheduler.dart   # wraps flutter_local_notifications + timezone (init, perm, schedule, cancel, reschedule-all)
    backup/backup_model.dart # envelope v2: + habits[] + book reminder fields; reads v1 too
  features/
    habits/
      domain/                # Habit entity, HabitType, HabitGoal, HabitEngine (PURE: isMet, bestStreak), HabitRepository (iface)
      data/                  # HabitRepositoryImpl (HabitDao + ReadingEntryDao + ProgressEngine.currentStreak)
      presentation/
        cubit/               # HabitsCubit (list), HabitFormCubit, HabitDetailCubit (grid+streak)
        pages/               # HabitsPage (tab), HabitDetailPage (3-week grid), HabitFormPage
        widgets/             # HabitTile (name + recent ✓/✗ + streak ring), HabitHistoryGrid, day cells
    books/                   # reminder UI hook: BookForm/BookDetail get a "Daily reminder" toggle + time
      presentation/cubit/    # reminder set/clear → ReminderScheduler (+ persist on Book)
  app/
    home_shell.dart          # add 3rd tab: Books | Habits | Stats
    router.dart              # + /habit/new, /habit/:id, /habit/:id/edit
  main.dart                  # init ReminderScheduler (tz + reschedule-all from DB) after DI
```

**Data model (Drift migration v2):**
```
Habits  (new)
  id          INTEGER PK AUTOINCREMENT
  name        TEXT NOT NULL
  type        TEXT NOT NULL            -- 'yesno' | 'count'
  targetPages INTEGER NULL            -- required (≥1) for 'count'; null for 'yesno'
  createdAt   DATETIME NOT NULL
  archivedAt  DATETIME NULL           -- soft archive (keep history)
  sortOrder   INTEGER NOT NULL DEFAULT 0

Books   (add columns)
  reminderEnabled INTEGER NOT NULL DEFAULT 0   -- 0/1
  reminderTime    TEXT NULL                     -- 'HH:mm' local; null when disabled
```
No habit check-in table — the ✓/✗ grid is derived from `ReadingEntries`.

---

## Acceptance Criteria

| ID | Criterion | Sub-plan |
|----|-----------|----------|
| ACH-01 | Create a reading habit: name + type (yes/no \| count); count requires target ≥ 1 | SP-H3 |
| ACH-02 | Edit, delete, and archive a habit (archive keeps history, hides from active list) | SP-H3 |
| ACH-03 | Habits tab lists habits with recent ✓/✗ days + current streak | SP-H3 |
| ACH-04 | "Met" auto-derived from the day's **total** pages (yes/no: >0; count: ≥ target) | SP-H2 |
| ACH-05 | Habit detail shows an **expandable ~3-week ✓/✗ grid** + current & best streak | SP-H3 |
| ACH-06 | Multiple simultaneous books both count toward the daily total a habit sees | SP-H2 |
| ACH-07 | Per-book optional daily reminder schedules a local notification; tap opens `/book/:id` | SP-H4 |
| ACH-08 | Reminders persist across reboot (reschedule on boot + app start from DB) | SP-H4 |
| ACH-09 | Notification permission requested gracefully (Android 13+); denial degrades, no crash | SP-H4 |
| ACH-10 | Backup includes habits + reminders; round-trip lossless; reminders rescheduled on import; **v1 files still import** | SP-H5 |
| ACH-11 | Drift migration v1→v2 preserves all existing books & reading entries | SP-H1 |
| ACH-12 | Logging pages updates a habit's ✓/✗ and streak **live** (reactive) | SP-H2/H3 |
| ACH-NF1 | Clean, minimal uHabits-style UI; M3 light/dark; tokens-only | SP-H3 |
| ACH-NF2 | Streak reuses `ProgressEngine.currentStreak`; "met" rule defined **once** (`HabitEngine`) | SP-H2 |
| ACH-NF3 | Injected clock; engine ≥90% unit-tested; repo/cubit/widget tests; reminder scheduling tested (mocked) | SP-H6 |
| ACH-NF4 | `fvm flutter analyze` 0 issues; full suite green; `dart format` idempotent | SP-H6 |

---

## Sub-Plan Index & Waves

| Sub-plan | Title | Owner agent | Depends on |
|----------|-------|-------------|------------|
| **SP-H1** | Habit data layer + migration v2 | flutter-developer | — |
| **SP-H2** | Habit domain engine (met + streak/grid, pure, TDD) | flutter-developer + flutter-tester | — |
| **SP-H3** | Habits feature UI + Habits tab/routes | flutter-feature-builder → flutter-developer | H1, H2 |
| **SP-H4** | Reminders & notifications (per-book) | flutter-developer (+ devops for Android manifest) | H1 |
| **SP-H5** | Backup extension (habits + reminders, v2, reads v1) | flutter-developer | H1 |
| **SP-H6** | Testing & QA | testing + flutter-tester | H1–H5 |
| **SP-H7** | Docs update (CLAUDE.md, docs/, migration + backup notes) | context-collector / docs | H1–H6 |

```
Wave 1: SP-H2 (pure engine) ∥ SP-H1 (data + migration)
Wave 2: SP-H3 (UI/tab) ∥ SP-H4 (reminders)
Wave 3: SP-H5 (backup)
Wave 4: SP-H6 (test & QA)
Wave 5: SP-H7 (docs)
```

---

## Deferred — for CEO (expansion) + Eng to evaluate

1. **Book categories + category-scoped habits** — **RESOLVED (2026-06-04):** the *feature* is
   **deferred**, but the user chose (CEO's call over Eng's) to **pre-add the forward-compatible hook now**:
   nullable `Books.categoryId` + `Habits.categoryId` in the v2 migration, null backup fields, and an
   always-null `categoryId` param on the habit repo read-path. So the future category feature is a pure
   additive change (no schema/backup bump). No `Categories` table yet; `HabitEngine.isMet` untouched.
2. **Manual override** of a habit day (mark done without app reading data) — needed if the
   user reads an untracked book. Currently out (fully derived). Worth it?
3. **Reminder flexibility** — per-weekday schedules / multiple reminders per book (uHabits-style)
   vs the single daily time in this plan.
4. **Records/insights** — best-streak history, completion %, a habit heatmap/chart depth.

## Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Notifications = new platform surface (perm, exact-alarm on Android 12+, tz, boot reschedule) | High | `flutter_local_notifications` best practices; request POST_NOTIFICATIONS; inexact alarms acceptable for reminders; graceful degradation if denied; reschedule-all on boot + app start |
| Drift migration v1→v2 data loss | High | Stepwise `onUpgrade`; migration test opening a real v1 DB (ACH-11) |
| Backup format bump breaks old files | Med | Envelope v2 but import **reads v1 too** (habits=[], reminders off) |
| Streak/met logic duplicating existing math | Med | `isMet` once in `HabitEngine`; streak reuses `ProgressEngine.currentStreak` (ACH-NF2) |
| Timezone correctness for scheduled reminders | Med | `timezone` + `flutter_timezone`; schedule in local tz; test boundary |
| New deps vs pinned SDK | Low | Pin `flutter_local_notifications`/`timezone` versions resolvable on Dart 3.9.2; verify `pub get` |

## Out of scope (this iteration)

Generic (non-reading) habits · manual habit logging / habit-action notifications · categories
(deferred) · per-weekday/multiple reminders · habit reordering drag-drop (sortOrder stored, simple
controls only) · iOS notification specifics (Android-first; code kept portable).

---

## CEO Review (SCOPE-EXPANSION) — 2026-06-04
**Verdict:** strong, on-identity; the derived (no check-in table) model is the right bet (less work, can't be cheated, instant retroactive history). EXPANSION within the offline/clean identity (no backend/social/clutter).
- **Categories:** defer the *feature*; user chose to pre-add the cheap nullable hook now → future categories is additive.
- **Top UX risk (P-1):** grid is read-only but uHabits trains "tap to check" → add an **"Auto-tracked from your reading"** subtitle + an **"X pages to go today"** nudge (→ Books) = the signature delight (D-1).
- Edge cases: untracked-book reading is the model's honest blind spot → **defer manual override but fix "you failed" copy** (E-1); count-**target change rewrites history** → confirm dialog now, versioning = TODO (E-2); **habit grid must reuse the midnight-rollover** mechanism (E-3).
- Reminders: cold-start deep-link (R-1), "around HH:mm" inexact copy (R-2), "open settings" on permanent denial (R-3), cancel on book delete (R-4).
- Delights kept: D-1 (pages-to-go), D-2 (best-streak `StatTile` + reuse `StreakChip`). **App-bar habit status (D-3): user declined — headline stays minimal.** Create `TODOS.md`.
*(Full report in session transcript.)*

## Eng Review (BIG CHANGE) — 2026-06-04
**Verdict:** architecturally sound; every reuse claim verified against source. **2 CRITICAL gaps (cheap fixes):**
- **A-1:** count-habit streak must be fed **met-dates** (grid days where met), NOT `distinctEntryDates` — else a "≥N pages" habit shows a wrong streak. + test (read < target daily → streak 0).
- **A-4:** no v1 schema fixture exists → "preserves data" is unverifiable. Add a hand-rolled v1-DB fixture migration test (seed v1 → upgrade → assert intact + `reminderEnabled` default false + Habits/categoryId present + FK ON).
**High/Med (folded in):** A-2 today-cell tri-state (neutral until met, consistent with streak); A-5 pin `AndroidScheduleMode.inexactAllowWhileIdle` + `getNotificationAppLaunchDetails()` cold-start route; A-6 isolate scheduler init from the DB-recovery try/catch (own catch, post-`runApp`); A-7 scheduler `dispose` on `getIt.reset()`; A-8 backup round-trip asserts habit **grid+streak**, not just rows; Q-1 anti-duplication grep AC; Q-3 `Result<T>`+`ValidationFailure` + single `HH:mm` validator; Q-4 single `HabitType` mapping; P-1 HabitsCubit single per-day-totals subscription (not K queries).
**Eng counter-call on categories:** recommended adding NOTHING (additive later is cheap) — *user overrode → pre-add the hook.* Recommends accept retroactive target-change with a confirm dialog (matches CEO).
*(Full report + test diagram in session transcript.)*

## Resolved Decisions & Folded Fixes (Architector, 2026-06-04)
- **Categories:** feature deferred; **pre-add nullable `Books.categoryId` + `Habits.categoryId`** + null backup + always-null repo param (user pick; CEO over Eng) → SP-H1/H2/H5.
- **Home app-bar:** **no** habit-status indicator — headline stays minimal (user pick) → SP-H3.
- **Auto-applied** (both-agree / clearly-correct): A-1 met-dates streak · A-2 today-cell tri-state · A-4 v1 migration fixture · A-5 inexact+cold-start+init-isolation · A-6 · A-7 · A-8 grid round-trip · Q-1..Q-4 · P-1 single subscription · D-1 discoverability nudge · D-2 best-streak · defer manual-override (fix copy) · accept target-change + confirm dialog · reminders land **last** behind the seam.
- **New ACs:** **ACH-13** count-streak from met-days · **ACH-14** today cell never ✗ before the day passes · **ACH-15** cold-start notification opens the book · **ACH-16** scheduler-init failure never triggers the DB-recovery screen · **ACH-17** backup round-trip preserves habit grid+streak & reads v1 · **ACH-18** migration v1→v2 fixture proves data preserved (real fixture, strengthening ACH-11).

## Review & Sign-off Tracking
- [x] CEO Review (EXPANSION) · [x] Eng Review (BIG) · [x] Conflicts resolved (categories → user; app-bar → user)
- [x] **User approval (STOP gate)** — approved 2026-06-04 (category hook in; headline minimal)
- [x] Test specs generated (Phase 4) — see `test-specs.md` (~160 TCs) · [x] status → `ready`
- [x] **Implemented** (H1–H7) — 522 tests green · analyze 0 · QA **97/100**
- [x] **Pre-landing review: SHIP** (0 Critical / 0 High) · [x] status → **`done`**

## Pre-landing Review — 2026-06-04
**Verdict: SHIP** — 0 Critical / 0 High. Verified in code: met-days streak (not entry-dates), tri-state-today↔streak consistency, single-source invariants (isMet / HabitType / isValidHhmm / zeroFillByDate each once), migration v1→v2 additivity + non-empty-table backfill, backup v2 atomic recompute + version-reject-before-mutate, reminder id/next-fire/cancel + init isolation, clean security surface (anchored payload regex, no string SQL, no PII logs).
**Follow-ups (non-blocking → `TODOS.md`):** M1 commit hygiene (feature uncommitted; gitignore the stray screenshot) · L1 `deleteBook` should swallow a `cancelBookReminder` throw after a successful delete · L2 `bestStreak` recompute from the in-hand grid · L3 extract a `currentPage = max(start, latest)` helper · N1 `BookReminderState.copyWith` clear `errorMessage` on success.

## Test Specs
Full contracts in **`test-specs.md`** (~160 TCs, test-first). Every ACH traced; critical cases pinned:
count-streak from **met-days** (TC-HREPO-013), v1→v2 **migration fixture** (TC-HMIG-001),
today-cell-never-✗ (TC-HWID), backup **grid+streak** round-trip + v1 read (TC-HBAK-SVC-002),
`ReminderScheduler` inexact/stable-id/cold-start/init-isolation (TC-REM-*), headless E2E (TC-HINT-001).
Verdict **CLEAR** — only 3 intentional `schemaVersion 1→2` assertion bumps in existing tests.

### Resolved spec questions (Architector, 2026-06-04)
1. **Reminder time format:** canonical zero-padded 24-hour `HH:mm` (e.g. `08:05`, `21:00`); one shared validator.
2. **Grid expansion cap:** 3 weeks (default) / 6 / **12 weeks max** (84 days).
3. **Today-unlogged streak:** already handled by `ProgressEngine.currentStreak` (run ends yesterday) — no change.
4. **Disabled-book reminder in backup:** `reminderTime = null` whenever `reminderEnabled = false` (export & import).
