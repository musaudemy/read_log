# ReadLog — Architecture

Deep dive into how ReadLog is built. For conventions and commands see
[`../CLAUDE.md`](../CLAUDE.md); for ownership see
[`agents/CONTEXT-MAP.md`](agents/CONTEXT-MAP.md).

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
- **DI** is `get_it` (`core/di/locator.dart`): `AppDatabase` + DAOs + both repos +
  `BackupService` as singletons; cubits as factories, except `TodayTotalCubit`
  which is a **lazy singleton** (one app-wide headline).
- **Injected clock everywhere "today" matters.** No logic calls `DateTime.now()`
  directly; a `DateTime Function() clock` is threaded through the DI graph
  (`ProgressUpdateCubit`, `StatisticsCubit`, `TodayTotalCubit`, `BackupService`) so
  tests are deterministic. Production defaults the seam to `DateTime.now`.

### App shell & navigation

`app/app.dart` is `MaterialApp.router` (light/dark themes, `ThemeMode.system`).
`app/router.dart` (go_router 15.x) defines:

| Route | Screen |
|-------|--------|
| `/` | `HomeShell` — `NavigationBar` (Books ↔ Stats) over an `IndexedStack`; the prominent today-total app bar lives on the Books tab |
| `/book/new`, `/book/:id`, `/book/:id/edit` | Books feature pages (`:id/edit` resolves the `Book` via `repo.getBook`; missing id → 404) |
| `/settings` | Backup (export/import) |
| _fallback_ | `not_found_page.dart` (404 with "Go home") |

If the database can't be opened, `main.dart` renders `db_recovery_screen.dart`
instead of the shell (AC-18) — no crash.

---

## 2. Data model (Drift)

Two tables (`core/database/tables.dart`). Schema is at `schemaVersion 1`.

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

## 6. Backup format (JSON export / import)

Manual backup safety net (no cloud). Model: `core/backup/backup_model.dart`;
service: `features/backup/data/backup_service.dart`; UI: `/settings`.

**Versioned envelope** (`kBackupSchemaVersion = 1`), pretty-printed:

```jsonc
{
  "schemaVersion": 1,
  "exportedAt": "2026-06-01T12:00:00.000",
  "books": [
    { "id": 1, "title": "...", "author": "...", "totalPages": 300,
      "startPage": 20, "currentPage": 90, "createdAt": "...", "finishedAt": null }
  ],
  "readingEntries": [
    { "id": 1, "bookId": 1, "date": "2026-06-01",
      "endPage": 60, "pagesRead": 40, "updatedAt": "..." }
  ]
}
```

- **Export** writes every row, including the *derived* `currentPage`/`finishedAt`/
  `pagesRead`, so the file is human-readable and a round-trip is lossless.
- **Import recomputes — it never trusts the file's derived values.**
  `importReplace` validates `schemaVersion` **first** (unknown →
  `BackupVersionException`, *no* DB mutation), then inside **one transaction**:
  wipes both tables, reinserts each book (id-preserving so FKs resolve), and for
  each book walks its entries **ordered by date**, recomputing
  `pagesRead = ProgressEngine.pagesReadForDay(baseline, endPage)` (baseline =
  `startPage`, then the prior entry's `endPage`), `currentPage = max(startPage,
  latest endPage)`, and `finishedAt = isFinished ? (imported ?? exportedAt) :
  null`. Any failure rolls back to the exact pre-import snapshot (TC-BAK-SVC-002).
- Parsing is **strict** — a missing/wrong-typed required field throws
  `FormatException` (surfaced as a typed `BackupFailure`) rather than silently
  coercing and corrupting history.
- Only **"replace"** import ships in MVP; "merge" is a TODO.
- The Export/Import buttons go through the OS **share sheet** (`share_plus`) and
  **file picker** (`file_picker`) — platform channels; the cubit just forwards to
  `BackupService`.

---

## 7. Extending the schema / backdating

### Add a Drift migration

The DB ships at `schemaVersion 1` with an empty `onUpgrade` skeleton
(`core/database/app_database.dart`). To evolve it:

1. Edit `core/database/tables.dart` (add column/table/index).
2. **Bump `schemaVersion`** in `AppDatabase` (e.g. `1 → 2`).
3. Add the stepwise change in `MigrationStrategy.onUpgrade(m, from, to)` (guard by
   `from`); keep `beforeOpen`'s `PRAGMA foreign_keys = ON`.
4. Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs`
   (commit the updated `*.g.dart`).
5. Add a migration test opening a prior-version DB (pattern established by the v1
   open test).

### Backdated logging (TODO-1)

The schema already supports entries for any past date (`UNIQUE(bookId, date)`,
`INDEX(date)`). The reason it isn't exposed: today-only logging guarantees "today"
is the max date, so a write never invalidates a later entry's delta. A backdated
write **would** — it needs a forward recompute of the *next* entry's `pagesRead`
(its baseline changes). That recompute hook is the unbuilt piece; everything else
(storage, aggregation, import recompute) is ready.

---

## 8. Testing topology (how the layers are verified)

| Layer | How it's tested |
|-------|-----------------|
| `ProgressEngine`, `DateRange` | exhaustive pure unit tests — **100% coverage**, incl. DST weeks |
| DAOs / repos | in-memory Drift; write-path atomicity + rollback, cascade, upsert idempotency, aggregations, reactivity |
| Cubits | `bloc_test` + `mocktail` over mock repos + a fixed clock + controllable streams |
| Widgets | `testWidgets` — render, validation (no silent clamp), empty states, light/dark, `textScale 2.0` |
| End-to-end | `test/e2e/golden_flow_test.dart` runs headless in `flutter test` over the **real DI graph** (real Drift + real cubits/services); `integration_test/app_test.dart` is the device-grade version |

Why the e2e flow drives cubits/services rather than pumping `ReadLogApp`: a real
Drift DB inside the `flutter_test` FakeAsync runner hangs (FakeAsync never advances
Drift's background query completion). Driving the real cubits on the real event loop
and awaiting their streams is deterministic and exercises genuine end-to-end
behaviour; the widgets over those states are covered by the widget suite. Full
detail + the AC-by-AC matrix: `plans/2026-06-01/qa-report.md`.
