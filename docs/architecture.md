# ReadLog — Architecture

Deep dive into how ReadLog is built. For conventions and commands see
[`../CLAUDE.md`](../CLAUDE.md); for ownership see
[`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md).

> ⚠️ **Partially superseded (read CLAUDE.md first).** This deep-dive was written for
> the **Habits + Reminders** baseline (schema **v2**, backup **v2**, a 3-tab shell, a
> per-day bar chart). Since then the schema advanced to **v8** and two features
> reshaped it:
> - **FB2 Reader + Library** (2026-06-05, schema v3 / **backup v3** zip) — see CLAUDE.md.
> - **Reading Goals + Analytics** (2026-06-15, schema **v8**) — the auto-derived
>   **Habits** feature was **REPLACED by a single daily Goal**: the `Habits` table was
>   DROPPED and a period-keyed **`Goals`** table added; `HabitEngine` → **`GoalEngine`**
>   (the single `isMet` = `dayTotal >= target`); the 3-tab shell dropped to **2 tabs**
>   (Books · **Tracking**); and the per-day **bar chart was replaced** by Day =
>   month-calendar (with the goal's tri-state marks) / Week = 3-month-of-weeks / Month =
>   12-months views. See `plans/2026-06-15/goals-and-analytics.md` + the **"How a reading
>   goal is evaluated"** + schema/backup sections of [`../CLAUDE.md`](../CLAUDE.md) for the
>   current model. The sections below tagged *(superseded)* are kept for history; treat
>   any **Habits** / **bar chart** / **schema v2** detail as historical, not current.

ReadLog is an **offline-only, Android-first** Flutter app. Data lives in a single
local SQLite database (Drift). Presentation is **flutter_bloc Cubits** driven by
**reactive Drift streams**.

---

## 1. Layers & dependency direction

Feature-first, with light clean-architecture layers per feature and a shared,
framework-free `core/`.

```
        presentation  (Cubits, pages, widgets)   ── flutter_bloc, Flutter
              │  depends on
              ▼
           domain     (entities, repository interfaces)   ── pure Dart, NO Flutter/Drift
              ▲  implemented by
              │
            data      (repository impls; map rows → domain)   ── Drift
              │  depends on
              ▼
           core/      (database + DAOs, ProgressEngine, DateRange, theme, widgets, di)
```

**Rules that keep the graph clean:**

- The **`domain` layer imports nothing from Flutter or Drift** — it is plain Dart
  (entities + repository interfaces). This is what makes the engine and repos
  unit-testable.
- **Shared primitives live in `core/`, not in a feature.** `ProgressEngine`,
  `ReadingEntry` (`core/progress/`), and `DateRange`/`Period` + `civilDate`
  (`core/utils/`) are used by *both* `books` and `statistics`, so they sit in
  `core/` — there is no `books → statistics` cross-import.
- **The `max(0, …)` clamp and `isValidPage` exist exactly once**, in
  `core/progress/progress_engine.dart` (AC-NF5, enforced by a grep test).
- **Repos wrap DAOs.** `data/*_repository_impl.dart` calls `core/database` DAOs and
  maps `BookRow`/`ReadingEntryRow` → domain models. SQL aggregation (`SUM`,
  `GROUP BY`) stays in DAOs; orchestration/business rules stay in repos.
- **DI** is `get_it` (`core/di/locator.dart`): `AppDatabase` + DAOs (incl.
  `HabitDao`) + all repos (incl. `HabitRepository`) + `BackupService` +
  `ReminderScheduler` as singletons; cubits as factories, except `TodayTotalCubit`
  which is a **lazy singleton** (one app-wide headline). `ReminderScheduler` is
  registered **with a `dispose`** so a `getIt.reset()` (the DB-recovery retry) drops
  its tap callback. The scheduler is an **optional seam** on
  `configureDependencies`/`registerDatabaseDependencies` (defaults to the real impl;
  tests inject `NoopReminderScheduler`), mirroring the clock/`todayTotalScheduler`
  seams.
- **Injected clock everywhere "today" matters.** No logic calls `DateTime.now()`
  directly; a `DateTime Function() clock` is threaded through the DI graph
  (`ProgressUpdateCubit`, `StatisticsCubit`, `TodayTotalCubit`, `BackupService`) so
  tests are deterministic. Production defaults the seam to `DateTime.now`.

### App shell & navigation

`app/app.dart` is `MaterialApp.router` (light/dark themes, `ThemeMode.system`).
`app/router.dart` (go_router 15.x) defines:

| Route | Screen |
|-------|--------|
| `/` | `HomeShell` — `NavigationBar` (**Books ｜ Habits ｜ Stats**) over an `IndexedStack`; the prominent today-total app bar lives on the Books tab |
| `/book/new`, `/book/:id`, `/book/:id/edit` | Books feature pages (`:id/edit` resolves the `Book` via `repo.getBook`; missing id → 404) |
| `/habit/new`, `/habit/:id`, `/habit/:id/edit` | Habits feature pages (`:id/edit` resolves the `Habit` via `repo.getHabit`; missing id → 404) |
| `/settings` | Backup (export/import) |
| `/not-found` | explicit not-found target — the cold-start fallback for a reminder deep-linking a since-deleted book ([§5a](#5a-reminders--per-book-local-notifications)) |
| _fallback_ | `not_found_page.dart` (404 with "Go home") |

If the database can't be opened, `main.dart` renders `db_recovery_screen.dart`
instead of the shell (AC-18) — no crash. The Habits tab's "X pages to go today"
nudge switches the `IndexedStack` to the **Books** tab (not a route push).

---

## 2. Data model (Drift)

Three tables (`core/database/tables.dart`). Schema is at **`schemaVersion 2`** (the
MVP shipped at v1; the additive v1→v2 migration added the `Habits` table and the
`Books` reminder/category columns — see [§7](#7-extending-the-schema--migrations--backdating)).

### `Books` → `BookRow`

| Column | Type | Notes |
|--------|------|-------|
| `id` | INTEGER PK AUTOINCREMENT | |
| `title` | TEXT | required (non-empty enforced at form layer) |
| `author` | TEXT, default `''` | |
| `totalPages` | INTEGER | `> 0` enforced at form layer |
| `startPage` | INTEGER, default 0 | **baseline — never counted as read** |
| `currentPage` | INTEGER, default 0 | **INVARIANT:** `max(startPage, latest entry endPage)` |
| `createdAt` | DATETIME | |
| `finishedAt` | DATETIME NULL | set when `currentPage >= totalPages`; **cleared** on a downward correction (AC-17 / F2) |
| `categoryId` *(v2)* | INTEGER NULL | **inert forward hook** — always null; no `Categories` table yet |
| `reminderEnabled` *(v2)* | BOOL, default `false` | whether a daily reminder is scheduled. The column default backfills existing rows on the `ALTER TABLE` (Eng A-4.2) |
| `reminderTime` *(v2)* | TEXT NULL | reminder fire time, canonical `HH:mm` local; `null` whenever `reminderEnabled` is false |

### `Habits` → `HabitRow` *(v2 — SUPERSEDED: DROPPED at v8)*

> **Superseded.** The `Habits` table was **DROPPED in the v7→v8 migration** and replaced
> by a single period-keyed **`Goals`** table (`id`, `period` TEXT UNIQUE, `targetPages`,
> `createdAt`/`updatedAt`). See CLAUDE.md "Drift tables (schema v8)" + "How a reading goal
> is evaluated". The text below describes the removed table for history only.

One row per user-defined reading **goal**. There is **no per-day check-in table** —
a habit's daily ✓/✗ is *derived* from `ReadingEntries` via `HabitEngine.isMet`
([§3a](#3a-the-habit-derivation-met--streaks)). `type` is stored as TEXT (not an
enum index) so the enum is rename-safe.

| Column | Type | Notes |
|--------|------|-------|
| `id` | INTEGER PK AUTOINCREMENT | |
| `name` | TEXT | required (non-empty enforced at form layer) |
| `type` | TEXT | `'yesno'` (read anything) ｜ `'count'` (read ≥ target). Mapped via the single `HabitType.fromStorage`/`toStorage` |
| `targetPages` | INTEGER NULL | required (≥1) for `count`; `null` for `yesno` |
| `createdAt` | DATETIME | |
| `archivedAt` | DATETIME NULL | soft-archive instant; null while active. Archiving keeps history but hides from the active list (ACH-02) |
| `sortOrder` | INTEGER, default 0 | stable list ordering (lower first) |
| `categoryId` | INTEGER NULL | **inert forward hook** — always null this iteration |

### `ReadingEntries` → `ReadingEntryRow` (one row per book per day)

| Column | Type | Notes |
|--------|------|-------|
| `id` | INTEGER PK AUTOINCREMENT | |
| `bookId` | INTEGER | FK → `Books.id` **ON DELETE CASCADE** |
| `date` | TEXT | **ISO `yyyy-MM-dd` local civil date** (timezone/DST-proof, decision #8) |
| `endPage` | INTEGER | current page as of that day's latest update |
| `pagesRead` | INTEGER | `ProgressEngine.pagesReadForDay(baseline, endPage)`, stored pre-aggregated for fast `SUM` |
| `updatedAt` | DATETIME | |

Constraints: **`UNIQUE(bookId, date)`** (same-day updates are an upsert → no double
counting, GAP-6) and **`INDEX(date)`** (`idx_reading_entries_date`, keeps range
SUMs fast). Cascade requires `PRAGMA foreign_keys = ON`, set in
`MigrationStrategy.beforeOpen` and asserted on open.

**Why ISO-TEXT dates and pre-aggregated `pagesRead`?** Storing the civil date as
text makes "which day is this" independent of timezone/DST. Storing the daily delta
means every statistic is a plain SQL `SUM`/`GROUP BY` over an indexed column —
ample for personal scale, no per-read recomputation.

---

## 3. The progress algorithm

Each book has a baseline (`startPage`) and one **reading entry per day** holding the
*end page* reached. Pages read are **derived deltas, clamped ≥ 0**. The pure rule is
`ProgressEngine.pagesReadForDay` — the single definition of the clamp.

```
pagesReadForDay(baseline, endPage) = max(0, endPage − baseline)

where baseline = endPage of the latest reading_entry with date < today,
                 or book.startPage if there is no prior entry
```

### Write path — `BookRepositoryImpl.updateCurrentPage(bookId, newPage, now)`

All five steps run inside **one `db.transaction`** so the entry row and the book row
can never desync, even if the app is killed mid-write (AC-17 / F1). On any failure
the whole transaction rolls back and a typed `DatabaseFailure` is returned (no raw
Drift reaches the UI).

```
updateCurrentPage(bookId, P, now):

  ┌─ db.transaction ──────────────────────────────────────────────┐
  │ 1. book = bookDao.getById(bookId)        (must exist)          │
  │                                                                │
  │ 2. isoToday = civilDate(now)                                   │
  │    prior    = entryDao.latestEntryBefore(bookId, isoToday)     │
  │    baseline = prior?.endPage ?? book.startPage                 │
  │                                                                │
  │ 3. delta = ProgressEngine.pagesReadForDay(baseline, P)         │
  │          = max(0, P − baseline)                                │
  │                                                                │
  │ 4. entryDao.upsertForDay(bookId, isoToday,                     │
  │            endPage: P, pagesRead: delta, updatedAt: now)       │
  │            └─ UNIQUE(bookId,date) ⇒ one row per book/day       │
  │                                                                │
  │ 5. bookDao.updateById(bookId,                                  │
  │       currentPage = max(book.startPage, P),    ← invariant     │
  │       finishedAt  = (P >= book.totalPages)                     │
  │                     ? (book.finishedAt ?? now)  ← SET (idempotent)
  │                     : null)                     ← CLEAR (un-finish)
  └────────────────────────────────────────────────────────────────┘
  return delta            // "▲ N pages today"
```

**Why this is correct**

- **Multiple edits same day** — upsert by `(bookId, date)`; `pagesRead` is always
  recomputed from the *pre-today* baseline, so only net daily progress counts.
- **Downward correction** (e.g. 50 → 100, then fix to 90) — `max(0, 90 − baseline)`
  is never negative; and `finishedAt` is **cleared** if the corrected page drops
  below `totalPages`, fixing the "stuck finished" bug.
- **Start page** — first entry's `pagesRead = max(0, P − startPage)`, so the initial
  position is never counted.
- **Today-only** — `today` is always the max date, so no later row needs
  recomputation. (Backdating would require a forward recompute of the next entry's
  delta — schema is ready; see [§7](#7-extending-the-schema--backdating).)

### Read / aggregation side (`StatisticsRepositoryImpl`)

DAOs do the SQL; the repo maps ISO dates ↔ civil dates and zero-fills.

| Value | How |
|-------|-----|
| Today's total (headline) | `watchSumPagesInRange(today, today)` (reactive) |
| Period total | `sumPagesInRange(range.start, range.end)` where `range = DateRange.forPeriod(period, anchor: today)` |
| Per-day series (chart) | `sumByDateInRange` → indexed by ISO date → **zero-filled** over `DateRange.daysIn(range)` so the chart axis is continuous |
| Per-book breakdown | `sumByBookInRange` joined to titles via `bookDao.getById` |
| Current streak | `ProgressEngine.currentStreak(distinctEntryDates, today: now)` |

**Period semantics** (`DateRange.forPeriod`, week starts Monday via
`kFirstDayOfWeek`):
- **Day** → rolling **last 7 days** ending today (today highlighted in the chart).
- **Week** → Monday … Sunday of the current week.
- **Month** → first … last day of the current month.

**Streak semantics** (`ProgressEngine.currentStreak`) — consecutive days with ≥1
entry, anchored at **today if logged, else yesterday**. So not having read *yet*
today doesn't drop the streak to 0; it breaks only after a full empty day. Day
adjacency is computed via a UTC "day number" so it's exact across DST.

**DST-safe day stepping** — `DateRange.daysIn` and all boundary helpers step by
**calendar component** (`DateTime(y, m, d + i)`), never `Duration(days: 1)`. A
spring-forward day is 23h and a fall-back day 25h, so 24-hour arithmetic would skip
or duplicate a civil date; calendar stepping yields exactly the inclusive day count
with each date once (TC-DATE-DST-001/002).

> The 3 detailed **inline-code ASCII diagrams** that live as doc-comments inside the
> source (`updateCurrentPage` txn flow, `progress_engine` clamp/baseline, and the
> `today_total_cubit` resume + midnight-Timer state machine) are **deferred** —
> embedding them requires editing files under `lib/`, which was blocked by a release
> build running at the time this doc was written. The prose + the ASCII above capture
> the same logic; the Architector will add the inline versions.

---

## 3a. The habit derivation (met + streaks) *(SUPERSEDED by the daily Goal — v8)*

> **Superseded.** Habits were **replaced by a single daily Goal** (2026-06-15, schema
> v8). The derivation below is conceptually intact — a day's ✓/✗ still comes from the
> global per-day total via the **count rule** — but it now lives in `features/statistics`
> as **`GoalEngine.isMet(target, dayTotal) => dayTotal >= target`** (the `yesno` type +
> the `bestStreak`/`HabitDay`/`HabitsCubit` surface are gone), the marks paint on the
> stats **month calendar** (Day view), and the grep gate moved to
> `goal_engine_grep_test.dart`. The four non-obvious rules (one `isMet`; streak fed
> MET-days; today tri-state never-✗; midnight-rollover reuse) **carry over verbatim** —
> see CLAUDE.md "How a reading goal is evaluated". Read the rest of this section as the
> historical Habits design.

Habits are **reading-only and auto-derived**: a `Habit` is just a goal definition
(name, type, target), and its daily ✓/✗ comes from the **global per-day total
pages** — `Σ pagesRead across all books` (two simultaneous books both count). There
is nothing to check off; logging pages updates a habit live.

The whole feature reuses existing pieces and adds exactly **one** new rule
(`HabitEngine.isMet`) plus `bestStreak`. The pure engine
(`features/habits/domain/habit_engine.dart`) has no Flutter/Drift import and no
hidden `DateTime.now()`, exactly like `ProgressEngine`.

```
For habit H (type, targetPages) and civil day D:

  dayTotal(D) = Σ pagesRead WHERE date = D          ← ReadingEntryDao.watchSumByDateInRange
                                                       (the SAME aggregation Stats uses)

  met(H, D)   = H.type == yesno ? dayTotal(D) > 0
                                : dayTotal(D) >= H.targetPages   ← HabitEngine.isMet  ⟵ THE one rule

  grid[start..today] = [ HabitDay(D, met(H,D), isToday: D==today)        ← zeroFillByDate (shared)
                         for D in daysIn(range) ]                          DST-safe, gaps ⇒ ✗

  metDates      = [ d.date for d in grid if d.met ]      ← the ✓ cells (NOT raw entry dates!)
  currentStreak = ProgressEngine.currentStreak(metDates, today)   ← REUSE (no redefinition)
  bestStreak    = HabitEngine.bestStreak(metDates)               ← longest consecutive civil-day run
```

`HabitRepositoryImpl` builds the grid **once** (`_gridFrom`) and feeds both the cells
and the streak from it, so they can never disagree.

### Four invariants a maintainer must not "fix"

1. **"Met" is defined exactly once** — `HabitEngine.isMet`. A `count` habit reaching
   it with a null target *throws* (programming error) rather than silently counting
   as met — so a bug surfaces instead of turning every cell ✓. A grep test enforces
   a single `isMet` and that `HabitEngine` does **not** redefine `currentStreak`
   (ACH-NF2 / `habit_engine_grep_test.dart`).

2. **The streak is fed MET-days, not entry-days.** `currentStreak`/`bestStreak` take
   `grid.where((d) => d.met)`. Feeding raw `distinctEntryDates` (as `Statistics`
   does for the *reading* streak) would over-count a `count` habit — reading 10
   pages/day under a 50/day target must be a ✗ with **streak 0**. This is the single
   most important habit correctness rule (ACH-13 / TC-HREPO-013).

3. **Today is tri-state — never ✗** (`HabitDay.isToday`):

   ```
   met == true                  → ✓
   met == false && isToday      → neutral   (the day hasn't passed yet — NOT a failure)
   met == false && !isToday     → ✗         (a real past miss, rendered muted)
   ```

   The today cell and the current streak read the **same `met(today)` boolean**, so
   a not-yet-met today never breaks the streak (ProgressEngine anchors the run at
   *yesterday* when today is unmet) and never shows red (ACH-14).

4. **Habit grids reuse the midnight-rollover seam.** `HabitsCubit` /
   `HabitDetailCubit` re-anchor "today" on `AppLifecycleState.resumed` **and** the
   shared `MidnightScheduler` timer that `TodayTotalCubit` uses ([§5](#5-midnight-rollover-state-machine-todaytotalcubit))
   — they do **not** arm their own `Timer`. An app left open across midnight rolls
   the grid/streak to the new day.

### Other derivation facts

- **Retroactive** — a brand-new habit immediately shows past performance; its grid
  is derived from historical reading, no backfill.
- **Reactive** — the grid/streak ride `ReadingEntryDao.watchSumByDateInRange` (the
  reactive twin added for habits), so logging a page flips a cell ✗→✓ and bumps the
  streak live, with no manual refresh.
- **Single subscription** — `HabitsCubit` subscribes **once** to the per-day-totals
  stream for the list window and applies each habit's `isMet` in-memory (not one DAO
  stream per tile — Eng P-1).
- **Archived habits** — excluded from the active list; the detail still renders
  history bounded at `archivedAt` (`_boundedRange`); there's an un-archive action.
- **Retroactive target change is intended** — editing a `count` target re-evaluates
  the *whole* history (the grid re-derives). A `confirmDestructive(...)` warns the
  user ("history reflects your current goal"); per-period target *versioning* is a
  TODO (the interim is the confirm dialog).
- **Zero-fill is shared** — the `sparse SUM rows → byDate map → daysIn` skeleton is
  `core/utils/zero_fill.dart`, reused by both `HabitRepositoryImpl` and
  `StatisticsRepositoryImpl.seriesForPeriod` (Eng Q-2).
- **`categoryId` is an inert seam** — `watchHistory`/`watchCurrentStreak`/
  `bestStreak` take an optional `int? categoryId` that is always `null` this
  iteration (⇒ global `SUM`, `isMet` untouched). Future categories filter
  `ReadingEntries → Books.categoryId` with no engine change.

### UI surface

A 3rd bottom tab `Books | Habits | Stats` (`home_shell.dart`; the headline app bar
stays on Books only — no habit indicator, a deliberate "keep it minimal" choice).
The tile shows a flat newest→oldest ✓/✗ run + the existing `StreakChip` + an
"Auto-tracked from your reading" subtitle; when today is unmet it shows an **"X pages
to go today"** nudge that switches to the **Books** tab (the signature
discoverability delight, D-1). The detail page (`/habit/:id`) shows a weekday-aligned
calendar grid expandable **3 / 6 / 12 weeks** (default 3; 12 = 84-day cap) + current
`StreakChip` + a best-streak `StatTile`. The single tri-state `HabitDayCell` is
reused by both tile and grid so they cannot diverge.

---

## 4. Reactivity — `.watch()` → Cubit → UI

Read paths use Drift `.watch()` streams, so a single write refreshes every
dependent surface with no manual refresh:

```
ReadingEntries / Books tables
        │  Drift .watch()  (emits on any matching write)
        ▼
DAO stream  ──►  Repository stream (maps rows → domain)
        │
        ▼
Cubit (subscribes; emits an Equatable state)
        │
        ▼
BlocBuilder / BlocSelector → widget rebuilds
```

- States are **`Equatable`** (incl. `DayPages`/`BookPages`), so an identical
  re-emit does not rebuild the chart.
- Logging a page (one `updateCurrentPage` write) re-emits the active/finished
  lists, the book detail header + recent entries, the **today-total headline**, and
  any visible statistics — all from the same tables.
- `BooksCubit` merges two streams (`watchActiveBooks` + `watchFinishedBooks`).
  Known low/cosmetic: when a book crosses the finished boundary the two streams can
  land a frame apart, so it briefly appears in both lists before settling (documented
  in the QA report; settled state always correct).
- Period **view switches** are not stream events, so `StatisticsCubit.setPeriod`
  re-queries immediately.

---

## 5. Midnight-rollover state machine (`TodayTotalCubit`)

The headline must show *today's* total even if the app stays open across midnight.
`TodayTotalCubit` (app-wide lazy singleton) re-derives "today" on **two triggers**:

```
                ┌──────────────────────────────────────────────┐
   constructor  │  _resubscribe():                             │
   / rollover ─►│    today = civilDate(clock())                │
                │    _sub?.cancel()                 ← no stacking
                │    _sub = repo.watchTodayTotal(now).listen(   │
                │             emit loaded(total))               │
                │    _armMidnightTimer(today):                  │
                │       _midnightTimer?.cancel()                │
                │       at DateTime(y, m, d+1) → _onMidnight    │ ← next LOCAL midnight
                └───────────────┬──────────────────────────────┘
                                │
        ┌───────────────────────┴───────────────────────┐
        ▼                                                ▼
  AppLifecycleState.resumed                       midnight Timer fires
  → _maybeRollOver():                             → _onMidnight()
      today = civilDate(clock())                      → _resubscribe()
      if today != _subscribedDay → _resubscribe       (re-arms next midnight)
      else: no-op (same-day resume never blanks)
```

Key properties:

- **Foreground midnight (F3):** the timer is armed to the **next local midnight**
  (computed by calendar component, not `now + 24h`, so DST never shifts it), then
  re-armed each rollover — the headline rolls to the new day with no resume.
- **Backgrounded across midnight:** `resumed` re-derives; a same-day resume is a
  **no-op** (won't blank the headline).
- **No stacking:** the subscription **and** timer are cancelled before every
  re-subscribe → exactly one live subscription (TC-BLOC-TODAY-005). `close()` tears
  both down + removes the lifecycle observer.
- The timer is injected via a `MidnightScheduler`/`TimerHandle` seam so tests fire
  it deterministically (TC-BLOC-TODAY-004/006).

> The inline-source version of this diagram is part of the deferred set noted in §3.

---

## 5a. Reminders — per-book local notifications

Each book may have **one optional daily reminder** (`Books.reminderEnabled` /
`reminderTime` as `HH:mm` local) that nudges the user to log progress and deep-links
to that book. Every `flutter_local_notifications` + `timezone` call lives behind a
single seam, **`ReminderScheduler`** (`core/notifications/reminder_scheduler.dart`)
— mirroring the `MidnightScheduler` pattern so cubits/tests depend on the contract,
never the plugin.

| Implementation | Role |
|----------------|------|
| `LocalNotificationsReminderScheduler` | the real wrapper (plugin + `tz`); injectable plugin/clock/timezone for unit tests |
| `NoopReminderScheduler` | does nothing — used in tests **and** as the silent-degrade fallback when init fails |

`init(onSelectRoute)` initializes the timezone DB + device zone, the plugin, the
Android channel ("Reading reminders"), and wires the warm-tap handler.
`scheduleBookReminder` / `cancelBookReminder` / `rescheduleAll` / `dispose` round it
out. `ReminderScheduler.idForBook(bookId)` is a deterministic 31-bit id and
`payloadForBook(bookId)` is `/book/:id`.

### Lifecycle: schedule → fire → tap → `/book/:id`

```
ENABLE (BookDetail "Daily reminder" switch → BookReminderCubit)
  requestPermission() ──denied──► toggle stays OFF + "open settings" hint (no crash)   [ACH-09]
        │ granted
        ▼
  persist Books.reminderEnabled/reminderTime  ──►  scheduleBookReminder(id, title, HH:mm)
        │                                              zonedSchedule:
        │                                                fireAt = computeNextFire(now, HH:mm)  (today or tomorrow)
        │                                                AndroidScheduleMode.inexactAllowWhileIdle   ← INEXACT (no exact-alarm perm)
        │                                                matchDateTimeComponents: time              ← repeats daily
        │                                                id = idForBook(id)  payload = /book/:id     ← stable id ⇒ overwrite, no dupes
        ▼
  FIRES around HH:mm (inexact — UI copy says "around")                                  [ACH-07]
        │ user taps
        ├─ WARM (app alive): plugin → onSelectRoute(payload) → router.go('/book/:id')   [ACH-07]
        └─ COLD (app killed): main.dart getNotificationAppLaunchDetails()
                              → resolveInitialLocation(payload)
                                  book exists ? '/book/:id' : '/not-found'  (deleted ⇒ no crash) [ACH-15]
```

### Reschedule & isolation

```
APP START (main._bootstrap, AFTER runApp, OWN try/catch — armReminders)        ← source of truth
   scheduler.init(onSelectRoute: router.go)
   rescheduleAll( books where reminderEnabled )      enabled-only, by stable id (idempotent)   [ACH-08]
        ▲
        │  ── isolation (ACH-16) ──
        │  armReminders runs post-runApp, fire-and-forget, in its OWN try/catch.
        │  A tz/plugin failure is swallowed (reminders just stay off) and is NEVER
        │  routed through the DatabaseOpenException recovery path. Only a real DB
        │  open failure shows the "database may be corrupt" screen.
        │
   BOOT_COMPLETED receiver (AndroidManifest)  ── best-effort ──► may re-arm after reboot
        (a reminder may legitimately not fire between reboot and first app-open)

DELETE a book  → BookRepositoryImpl.deleteBook → scheduler.cancelBookReminder(id)   (R-4, idempotent)
IMPORT backup  → after the transaction commits → scheduler.rescheduleAll(restored)  ([§6](#6-backup-format-json-export--import))
getIt.reset()  → scheduler.dispose() drops the tap callback (DB-recovery retry, Eng A-7)
```

Why **inexact** is intended: exact alarms require the scary Android 12+
`SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM` permission; a "log your reading" nudge does
not need second-precision, so the app pins `inexactAllowWhileIdle` and tells the user
it fires *"around"* the time. Do not "upgrade" this to exact.

The Android manifest carries `POST_NOTIFICATIONS` + `RECEIVE_BOOT_COMPLETED` and the
plugin's `ScheduledNotificationReceiver` / `ScheduledNotificationBootReceiver` (no
exact-alarm permissions). Reminder *device behaviours* are verified via the manual
checklist in `plans/2026-06-04/qa-report.md` (CI covers the logic with a mocked
plugin: next-fire, inexact mode, stable id, cold-start route resolution, init
isolation, reschedule-all).

---

## 6. Backup format (JSON export / import)

Manual backup safety net (no cloud). Model: `core/backup/backup_model.dart`;
service: `features/backup/data/backup_service.dart`; UI: `/settings`.

**Versioned envelope** (`kBackupSchemaVersion = 2`), pretty-printed. v2 adds a
`habits[]` array and per-book reminder + `categoryId` fields:

```jsonc
{
  "schemaVersion": 2,
  "exportedAt": "2026-06-04T12:00:00.000",
  "books": [
    { "id": 1, "title": "...", "author": "...", "totalPages": 300,
      "startPage": 20, "currentPage": 90, "createdAt": "...", "finishedAt": null,
      "reminderEnabled": true, "reminderTime": "21:00", "categoryId": null }   // v2 fields
  ],
  "readingEntries": [
    { "id": 1, "bookId": 1, "date": "2026-06-04",
      "endPage": 60, "pagesRead": 40, "updatedAt": "..." }
  ],
  "habits": [                                                                   // v2 array
    { "id": 1, "name": "Read 30 pages", "type": "count", "targetPages": 30,
      "createdAt": "...", "archivedAt": null, "sortOrder": 0, "categoryId": null }
  ]
}
```

- **Export** writes every row, including the *derived* `currentPage`/`finishedAt`/
  `pagesRead`, plus each book's reminder fields (`reminderTime` is `null` when
  disabled) and the full habit definitions, so the file is human-readable and a
  round-trip is lossless.
- **Import recomputes books — it never trusts the file's derived values.**
  `importReplace` validates `schemaVersion` **first** (only `> 2` →
  `BackupVersionException`, *no* DB mutation), then inside **one transaction**:
  wipes all tables, reinserts each book (id-preserving so FKs resolve, carrying its
  reminder/`categoryId` fields), walks its entries **ordered by date** recomputing
  `pagesRead = ProgressEngine.pagesReadForDay(baseline, endPage)`, `currentPage =
  max(startPage, latest endPage)`, and `finishedAt = isFinished ? (imported ??
  exportedAt) : null`, and **inserts habits raw** (a habit has no derived field — its
  ✓/✗ state re-derives from the recomputed `ReadingEntries`). Any failure rolls back
  to the exact pre-import snapshot. **After the commit**,
  `ReminderScheduler.rescheduleAll` re-arms the restored reminders (a scheduler
  failure is swallowed so the committed restore still stands).
- **Backward read — v1 files still import.** The reader accepts versions **1 and 2**;
  a v1 file (no `habits` key, no reminder fields) imports cleanly → `habits: []`,
  reminders off, `categoryId` null. The round-trip is verified to preserve a count
  habit's **derived grid + streak**, not just its rows (the one place the derived
  model meets the recompute — ACH-17 / TC-HBAK-SVC-002).
- Parsing is **strict** — a missing/wrong-typed required field, an unknown habit
  `type`, a malformed `HH:mm`, or a `count` target < 1 throws `FormatException`
  (surfaced as a typed `BackupFailure`) rather than silently coercing and corrupting
  history. The single `HabitType.fromStorage`/`toStorage` mapping and the single
  `isValidHhmm` validator are reused (no second parser).
- Only **"replace"** import ships; "merge" is a TODO.
- The Export/Import buttons go through the OS **share sheet** (`share_plus`) and
  **file picker** (`file_picker`) — platform channels; the cubit just forwards to
  `BackupService`.

---

## 7. Extending the schema / migrations / backdating

### The v1→v2 migration (done)

The DB is at **`schemaVersion 2`**. `MigrationStrategy.onUpgrade` runs the additive
step under `if (from < 2)`:

```
createTable(habits);
addColumn(books, books.categoryId);        // nullable ⇒ no backfill needed
addColumn(books, books.reminderEnabled);   // withDefault(false) ⇒ ALTER backfills existing rows
addColumn(books, books.reminderTime);      // nullable
```

`beforeOpen` keeps `PRAGMA foreign_keys = ON`. The migration is proved
non-destructive by a **hand-rolled v1 fixture** (`test/helpers/v1_schema.dart` seeds
a raw SQLite at the frozen v1 DDL with `user_version = 1`, then `AppDatabase` re-opens
it and runs `onUpgrade(1→2)`); `app_database_migration_test.dart` (TC-HMIG-001)
asserts the old book + entry survive, `reminderEnabled` defaulted to `false`, the
`Habits` table and both `categoryId` columns are present & null, FK is ON, and
`schemaVersion == 2`. (Drift's `SchemaVerifier` infra is deferred to a future v3.)

### Add the next migration (v2 → v3)

1. Edit `core/database/tables.dart` (add column/table/index).
2. **Bump `schemaVersion`** to `3` in `AppDatabase`.
3. Add a new `if (from < 3) { … }` step in `MigrationStrategy.onUpgrade` (leave the
   `from < 2` step intact); a NOT NULL column on a non-empty table needs a
   `withDefault(...)` (see `reminderEnabled`).
4. Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs`
   (commit the updated `*.g.dart`).
5. Add a migration test opening a prior-version DB (follow the v1-fixture pattern).

> **The `categoryId` hook is intentional dead weight.** The nullable
> `Books.categoryId` / `Habits.categoryId` columns (+ backup fields) are present so
> the future *categories* feature is a pure additive change — no schema or backup
> bump. They're always null today; do not remove them (see [`TODOS.md`](../TODOS.md)).

### Backdated logging (deferred — see TODOS.md)

The schema already supports entries for any past date (`UNIQUE(bookId, date)`,
`INDEX(date)`). The reason it isn't exposed: today-only logging guarantees "today"
is the max date, so a write never invalidates a later entry's delta. A backdated
write **would** — it needs a forward recompute of the *next* entry's `pagesRead`
(its baseline changes). That recompute hook is the unbuilt piece; everything else
(storage, aggregation, import recompute) is ready. (Note: backdated reading would
also retroactively change habit ✓/✗ for those days, since habits derive from the
same entries.)

---

## 8. Testing topology (how the layers are verified)

| Layer | How it's tested |
|-------|-----------------|
| `ProgressEngine`, `DateRange`, `GoalEngine` | exhaustive pure unit tests — **100% coverage**, incl. DST weeks + the month-grid/week/month folds; `GoalEngine.isMet` is table-driven + property-tested (replaced `HabitEngine`) |
| DAOs / repos | in-memory Drift; write-path atomicity + rollback, cascade, upsert idempotency, aggregations, reactivity, the **v1→…→v8 migration fixtures** (v7→v8 = habits-dropped/goals-created), `GoalDao` CRUD + per-day goal-met derivation, backup round-trip (incl. a `Goals` row + an old-`habits`-backup regression) |
| `ReminderScheduler` | unit-tested against a **mocked** `FlutterLocalNotificationsPlugin` + fixed clock — next-fire, inexact mode, stable id, payload, cancel, rescheduleAll, cold-start route, init isolation (no real notifications) |
| Cubits | `bloc_test` + `mocktail` over mock repos + a fixed clock + controllable streams (incl. the `StatisticsCubit` two-axis generation-guard + the `GoalCubit` set/clear) |
| Widgets | `testWidgets` — render, validation (no silent clamp), empty states, light/dark, `textScale 2.0`, the month-calendar tri-state marks + Semantics + today-never-✗ |
| End-to-end | `test/e2e/golden_flow_test.dart` (MVP) and `test/e2e/goals_flow_test.dart` (goals — **replaced** the deleted habits flow) run headless in `flutter test` over the **real DI graph** (real Drift + real cubits/services); `integration_test/app_test.dart` is the device-grade version |

Why the e2e flow drives cubits/services rather than pumping `ReadLogApp`: a real
Drift DB inside the `flutter_test` FakeAsync runner hangs (FakeAsync never advances
Drift's background query completion). Driving the real cubits on the real event loop
and awaiting their streams is deterministic and exercises genuine end-to-end
behaviour; the widgets over those states are covered by the widget suite. The goals
e2e drives the real goal derivation (real `StatisticsRepositoryImpl` + `GoalEngine` +
`ProgressEngine.currentStreak`) end-to-end — set goal → log reading → the calendar's
tri-state marks → clear → marks gone, with the headline unaffected and a backup
round-trip of the `Goals` row — stubbing only `ReminderScheduler` (noop) and the
midnight timer. Reminder device behaviours are a manual checklist. Full detail + the
AC-by-AC matrices: `plans/2026-06-01/qa-report.md` (MVP) and
`plans/2026-06-15/` (goals + analytics).
