# ReadLog — TODOs / Deferred Work

Open and deliberately-deferred work. Each item says **why** it was deferred and
**what's already in place**, so a future session can pick it up without re-deriving
the context. Nothing here is a bug — the shipped product is green (522 tests,
analyze 0, QA 97/100).

**Format:** `[ ]` open · `[~]` partially in place (hook/interim landed) · `[x]` done.
Newest section first. See `CLAUDE.md` and `docs/architecture.md` for the surrounding
design; see the plans under `plans/` for full reviews.

---

## Pre-landing review polish (2026-06-04 — habits SHIP, 0 Critical/High)

Non-blocking code-polish from the pre-landing review. Pick up any time.

### TODO-R1 — `deleteBook` shouldn't fail on a reminder-cancel throw  `[ ]`
- `book_repository_impl.dart`: the row delete + `cancelBookReminder` share one try/catch, so a (rare) cancel throw returns `Result.failure` for a delete that already happened. Swallow the cancel in its own try/catch after the delete (mirror `BackupService`'s post-commit reschedule).

### TODO-R2 — `bestStreak` recompute from the in-hand grid  `[ ]`
- `habit_detail_cubit.dart`: best-streak re-queries the DAO each history tick; recompute from the already-emitted grid's met-days via `HabitEngine.bestStreak` (no second round-trip).

### TODO-R3 — one home for `currentPage = max(start, latest)`  `[ ]`
- `backup_service.dart` reimplements the rule inline vs `book_repository_impl.dart`; extract `ProgressEngine.currentPageFrom(startPage, latestEndPage)` (also helps when backdated logging / TODO-1 lands).

### TODO-R4 (nit) — clear `BookReminderState.errorMessage` on success  `[ ]`
- Harmless lingering field (never re-displayed); add a `clearError` flag for an honest state.

---

## From Habits + Reminders (2026-06-04 — `plans/2026-06-04/habits-feature.md`)

These came out of the CEO/Eng reviews of the habits feature. The first is a
forward-compatible **hook that already shipped**; the rest are clean follow-ups.

### TODO-H1 — Category-scoped habits  `[~]`
- **What:** book **categories** + habits scoped to a category (e.g. "read ≥20 pages
  of *Fiction* daily") instead of only the global per-day total.
- **Why deferred:** CEO deferred the *feature* to keep the first habits release
  focused; the user (CEO call over Eng) chose to **pre-add the cheap forward hook**
  so it lands later as a pure additive change.
- **Already in place (do NOT remove):**
  - nullable `Books.categoryId` + `Habits.categoryId` columns (schema v2),
  - nullable `categoryId` in the backup envelope (`BackupBook`/`BackupHabit`, always
    `null`),
  - an inert `int? categoryId` param on `HabitRepository.watchHistory` /
    `watchCurrentStreak` / `bestStreak` (null ⇒ global `SUM`, `HabitEngine.isMet`
    untouched).
- **To finish:** add a `Categories` table (migration `v2→v3`), a category picker on
  the book + habit forms, and make the habit read-path filter `ReadingEntries →
  Books.categoryId` when `categoryId != null`. **No schema/backup version bump beyond
  the new table** — that's the whole point of the hook.

### TODO-H2 — Manual habit-day override  `[ ]`
- **What:** let the user mark a habit met/unmet for a day **independent of logged
  reading** (e.g. they read an untracked paper book).
- **Why deferred:** the derived model's honest blind spot — a book you read but
  don't log won't satisfy a habit. CEO chose to **defer the override but soften the
  copy** (it never says "you failed"; the today cell is neutral, not ✗). Only build
  this if untracked-book reading proves common in practice.
- **Design impact:** would introduce the first *stored* per-day habit state, breaking
  the "fully derived, nothing to store" invariant — needs a `habit_day_overrides`
  table and a merge rule layered over `HabitEngine.isMet`. Weigh carefully against
  the simplicity that makes habits un-cheatable + instantly retroactive today.

### TODO-H3 — Count-target versioning  `[~]`
- **What:** editing a `count` habit's daily target should **not** retroactively
  re-grade history; old days should keep the target that was active then.
- **Why deferred:** versioning needs an effective-dated target history. Both CEO and
  Eng accepted the **interim**: a retroactive re-evaluation guarded by a
  `confirmDestructive(...)` dialog ("this re-evaluates your whole history") + the
  note "history reflects your current goal."
- **Already in place:** the confirm dialog + copy; the retroactive recompute (the
  grid derives from current target).
- **To finish:** store `(target, effectiveFrom)` rows and have `isMet` pick the
  target effective on day `D`. Touches `Habits` schema, `HabitEngine.isMet`'s
  signature, and the backup DTO.

### TODO-H4 — Reminder flexibility  `[ ]`
- **What:** per-weekday schedules and/or **multiple** reminders per book (uHabits
  style), instead of the single daily `HH:mm`.
- **Why deferred:** the single daily time covers the core "nudge me to read" need;
  multiplicity adds scheduling + UI complexity.
- **Already in place:** the whole notification seam (`ReminderScheduler`) is
  per-book/single-time but built around a **stable id derived from `bookId`** — going
  multi-reminder means deriving ids from `(bookId, slot)` and storing a small
  schedule list instead of one `reminderTime`. Keep it **inexact** (no exact-alarm
  permission) — see the design note below.

### TODO-H5 — Habit grid polish / insights  `[ ]`
- **What:** richer history visuals — a **perfect-week accent**, a **range completion
  %** (e.g. "18/21 days"), and possibly a deeper heatmap.
- **Why deferred:** the read-only weekday-aligned ✓/✗ grid (3/6/12 weeks) + current
  & best streak shipped; extra chrome was scoped out to keep the first release clean.
- **Guardrail (CEO):** **resist heatmap clutter** — ReadLog's identity is minimal.
  Add only what earns its pixels; reuse `StatTile`/`StreakChip` rather than new
  bespoke widgets.

---

## Carried over from the MVP (2026-06-01 — `plans/2026-06-01/readlog-mvp.md`)

Migrated here from the old inline `CLAUDE.md` "Filed TODOs" list (TODO-1/2/3) and the
out-of-scope notes. Still open.

### TODO-1 — Backdated logging UI  `[ ]`
- **What:** log/edit reading for a **past** date, not just today.
- **Why deferred:** today-only logging guarantees "today" is always the max date, so
  a write never invalidates a later entry's `pagesRead`. A backdated write **would** —
  it needs a **forward recompute** of the *next* entry's delta (its baseline changes).
- **Already in place:** storage (`UNIQUE(bookId, date)`, `INDEX(date)`), all
  aggregation, and the import recompute. The unbuilt piece is the cross-day forward
  recompute hook in `BookRepositoryImpl`.
- **Habit interaction:** because habits derive from `ReadingEntries`, a backdated
  write would (correctly) re-grade those days' habit ✓/✗ — desirable, but factor it
  into the recompute/test plan.

### TODO-2 — "Pages left · ETA at current pace"  `[ ]`
- **What:** on a book, show pages remaining and an estimated finish date from the
  recent reading pace.
- **Why deferred:** a pure presentation/derivation add; not needed for MVP.
- **Where:** a derived getter (likely `ProgressEngine` + a pace helper) surfaced on
  the book detail; no schema change.

### TODO-3 — Personal-best day + long-press quick-add  `[ ]`
- **What:** a "personal best" day stat, and a long-press quick-add sheet for fast
  page logging.
- **Why deferred:** nice-to-have UX polish beyond the MVP headline flow.
- **Where:** a statistics derivation (best single-day `pagesRead`) + a books
  presentation affordance.

### "Merge" import  `[ ]`
- Only **"replace"** import ships. A non-destructive **merge** (reconcile imported
  vs existing rows) is unbuilt. The strict reader + transactional replace are the
  foundation to build on (`backup_service.dart`).

---

## Design notes — intentional decisions (do **not** "fix" these)

These look like omissions but are deliberate; documented so a future maintainer
doesn't "correct" them. Full rationale in `CLAUDE.md` + `docs/architecture.md`.

- **Inexact reminders.** `AndroidScheduleMode.inexactAllowWhileIdle` is intentional —
  it avoids the scary Android 12+ `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`
  permission. The UI says **"around HH:mm."** Do not switch to exact alarms.
- **Habits are fully derived.** No per-day check-in table; ✓/✗ comes from
  `HabitEngine.isMet` over the global per-day total. Streaks are fed **met-days**
  (`grid.where((d)=>d.met)`), never raw entry-dates. The today cell is **tri-state**
  and never renders ✗ before the day passes.
- **Retroactive count-target change is intended** (until TODO-H3) — guarded by a
  confirm dialog.
- **Home app bar stays minimal** — no habit-status indicator (explicit user choice);
  the headline is "pages today" only.
- **The `categoryId` columns are intentional dead weight** (see TODO-H1) — keep them.
- **Single-definition seams** are grep-enforced: one `max(0,…)` clamp
  (`ProgressEngine`), one `isMet` (`HabitEngine`), one `HH:mm` validator
  (`core/utils/hhmm.dart`), one `HabitType` mapping. Don't add second copies.

---

## Verification before shipping reminders (device-only — not code)

CI mocks `ReminderScheduler`, so these are **manual** on an Android 13+ device
(full checklist + headless backstops in `plans/2026-06-04/qa-report.md`):

- [ ] reminder **fires** around `HH:mm` (inexact expected);
- [ ] **warm** tap opens `/book/:id`;
- [ ] **cold** tap (app killed) opens `/book/:id`; a deleted book → not-found, no crash;
- [ ] survives **reboot** (BOOT_COMPLETED + next app-open `rescheduleAll`);
- [ ] **permission denial** degrades (toggle stays off + "open settings"), no crash;
- [ ] **init isolation** — a simulated tz/plugin init failure still opens the normal
      shell, NOT the DB-recovery screen;
- [ ] **visual** light + dark eyeball of the Habits tab (today cell reads *neutral*,
      no clipping at `textScaleFactor 2.0`); "pages to go" nudge routes to **Books**.
