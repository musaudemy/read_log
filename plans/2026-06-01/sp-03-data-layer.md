---
name: sp-03-data-layer
status: done
created: 2026-06-01
parent: readlog-mvp
---

# SP-03 — Data Layer (Drift, Repositories, DI)

## Goal
Implement local persistence with Drift: tables, DAOs, the `AppDatabase`, repository
interfaces + implementations, and DI wiring. Expose **reactive streams** for the UI.

## What to read first
- [ ] Parent plan → "Data model (Drift tables)" + core algorithm
- [ ] Reference: `~/.claude/skills/patterns/repository.md`, `~/.claude/skills/flutter/flutter-networking.md` (stream patterns), `flutter-di.md`
- [ ] SP-01 `core/di/locator.dart`

## What to create new
- `core/database/tables.dart` — `Books`, `ReadingEntries` table classes (schema per parent).
- `core/database/app_database.dart` — `@DriftDatabase(tables, daos)`; schemaVersion 1; `MigrationStrategy` (foreign keys ON).
- `core/database/daos/book_dao.dart` — watchActiveBooks(), watchAllBooks(), getById(), insert(), update(), delete(), setCurrentPage().
- `core/database/daos/reading_entry_dao.dart` — upsertForDay(bookId,date,endPage,pagesRead), latestEntryBefore(bookId,date), watchEntriesInRange(start,end), sumPagesInRange(), sumByDateInRange(), sumByBookInRange().
- `features/books/domain/book.dart` — `Book` entity (Equatable) + `progress` getter (currentPage/totalPages), `isFinished`.
- `features/books/domain/book_repository.dart` — interface.
- `features/books/data/book_repository_impl.dart` — wraps `BookDao` + `ReadingEntryDao`; **owns the write-side of the core algorithm** (computes baseline + pagesRead on page update). *(Pure calc delegated to ProgressEngine in SP-04; this repo orchestrates persistence.)*
- `features/statistics/domain/reading_entry.dart`, `period.dart` (enum Day/Week/Month + date-range model).
- `features/statistics/domain/statistics_repository.dart` — interface (totals + series + per-book).
- `features/statistics/data/statistics_repository_impl.dart` — aggregation queries via `ReadingEntryDao`.
- `core/di/locator.dart` — register `AppDatabase` (singleton), DAOs, repositories.

## Key implementation notes
- `date` stored as `DateTime` normalized to midnight local (or ISO `yyyy-MM-dd` text — pick one, document). Provide `DateOnly` helper in `core/utils`.
- **All reads return `Stream`** where the UI needs reactivity (active books, today total, current period stats).
- Enforce `PRAGMA foreign_keys = ON` so book delete cascades entries.
- Keep SQL aggregation in DAOs; repositories map rows → domain models. No business rules in DAOs except the SUM/GROUP BY.
- The page-update flow (orchestration): `repo.updateCurrentPage(bookId, newPage, today)` →
  read `latestEntryBefore` → `baseline` → `ProgressEngine.pagesRead(baseline, newPage)` →
  `upsertForDay` + `book.currentPage`/`finishedAt`. (ProgressEngine arrives in SP-04; stub a local pure fn until then.)

## Inter-module impact
- Everything reads through these repos. SP-04 provides the pure calc; SP-05/06 consume streams.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | DB creates tables; FK cascade deletes entries on book delete |
| AC-2 | `updateCurrentPage` upserts one entry per (book, day) with correct `pagesRead` |
| AC-3 | Aggregation queries return correct SUMs for range/day/book |
| AC-4 | Streams emit on writes (reactivity) |
| AC-5 | DI resolves DB, DAOs, repositories as singletons |

## Tests
- DAO tests against in-memory Drift DB: insert/update/delete, upsert idempotency, cascade.
- Aggregation tests: known entries → expected day/week/month SUMs and per-book splits.
- Repository test: update-page flow writes correct baseline-derived `pagesRead`.

## Agent
`flutter-developer` (DB + repos + DI). Uses repository + DI skills.

---

## Review-Driven Updates (2026-06-01 — authoritative; overrides conflicts above)
- **Atomic write path:** `updateCurrentPage` runs baseline-read + entry-upsert + book-update inside a single
  `db.transaction(...)`. (AC-17)
- **`finishedAt` set AND clear:** on every write, `currentPage = P` and
  `finishedAt = (P >= totalPages) ? (existing ?? now) : null`. Repo test: correct a finished book below total →
  `finishedAt == null`, book returns to active, `currentPage` restored. Invariant: `currentPage = max(startPage, latest endPage)`.
- **`date` = ISO `yyyy-MM-dd` TEXT** (local civil date). Add `civilDate(DateTime)`/`DateOnly` helper in `core/utils`.
- **No engine stub:** import the real `ProgressEngine.pagesReadForDay` from **`core/progress/`** (built in SP-04, Wave 2).
  Remove the earlier "stub a local pure fn" instruction. `ReadingEntry`, `Period`, `DateRange` live in `core/` (shared).
- **DB-open failure:** wrap `AppDatabase` init in try/catch → throw `DatabaseOpenException`; expose an init-failure
  state the shell (SP-07) renders as a recovery screen (no crash). (AC-18)
- **Migrations:** add a `MigrationStrategy` skeleton at `schemaVersion 1` (empty `onUpgrade`) + a test opening a v1 DB
  (establishes the pattern; documented in SP-09).
- **Typed failures:** add `core/utils/failures.dart` (`DatabaseFailure`, `ValidationFailure`) + make `Result` non-optional
  on the write/form paths (no thrown-and-stringified Drift internals reaching the UI).
- **Tests:** multi-edit-same-day → exactly one `(book,date)` row and period SUM counts it once.

---

## Implementation Result (2026-06-01 — flutter-developer)

**Status: DONE.** `flutter analyze` → 0 issues; `flutter test` → **162 passed** (51 new
data-layer TCs); `dart format` idempotent; `build_runner` reproducible (committed `*.g.dart`).

### Files created
- `lib/core/database/tables.dart` — `Books`, `ReadingEntries` (`date` TEXT ISO, `UNIQUE(bookId,date)`,
  `@TableIndex` on `date`, FK `ON DELETE CASCADE`).
- `lib/core/database/app_database.dart` — `@DriftDatabase(tables, daos)`, `schemaVersion 1`,
  `MigrationStrategy` (beforeOpen `PRAGMA foreign_keys = ON`; empty `onUpgrade` skeleton); `open()` via
  path_provider + `openFile(File)` (unit-testable) both wrapping failures → `DatabaseOpenException`;
  `AppDatabase.forTesting(QueryExecutor)` ctor.
- `lib/core/database/database_open_exception.dart` — `DatabaseOpenException`.
- `lib/core/database/daos/book_dao.dart` — watchActive/Finished/All, watchById, getById, insert,
  updateBook/updateById, deleteBook.
- `lib/core/database/daos/reading_entry_dao.dart` — `upsertForDay` (UNIQUE upsert), `latestEntryBefore`,
  `entryForDay`, `watchEntriesInRange`, `watch/sumPagesInRange`, `sumByDateInRange`, `sumByBookInRange`,
  `distinctEntryDates`/`watchDistinctEntryDates`.
- `lib/core/utils/failures.dart` (`Failure`/`DatabaseFailure`/`ValidationFailure`), `lib/core/utils/result.dart`
  (`Result`/`Success`/`ResultFailure`).
- `lib/features/books/domain/book.dart` (Equatable; progress getters delegate to `ProgressEngine`),
  `book_repository.dart` (interface), `data/book_repository_impl.dart` (transactional write path).
- `lib/features/statistics/domain/statistics_repository.dart` (+ `DayPages`/`BookPages`),
  `data/statistics_repository_impl.dart` (today-total stream, period sum, zero-filled series via
  `DateRange.daysIn`, per-book breakdown, streak via `ProgressEngine.currentStreak`).
- `lib/core/di/locator.dart` — `AppDatabase` (singleton), DAOs + both repos (lazy singletons);
  `main.dart` guards `DatabaseOpenException` with a minimal recovery screen (full UI = SP-07).
- Tests: `test/helpers/db_harness.dart` + `test/core/database/{book_dao,reading_entry_dao,app_database}_test.dart`,
  `test/core/di/locator_test.dart`, `test/features/books/data/book_repository_impl_test.dart`,
  `test/features/statistics/data/statistics_repository_impl_test.dart`.

### Contracts confirmed
- **One transaction:** entire `updateCurrentPage` (baseline read → upsert → book update) inside a single
  `_db.transaction(...)`; failure rolls back fully and returns a typed `DatabaseFailure` (no raw Drift to UI).
- **`finishedAt` SET and CLEAR:** `finished ? (book.finishedAt ?? now) : null` on every write.
- **Invariant** `currentPage = max(startPage, latest endPage)` maintained (today is the max date).
- **`date` = ISO `yyyy-MM-dd` TEXT** (via `civilDate`); generated DDL confirms TEXT column + index.
- **Single clamp (AC-NF5):** exactly one `max(0,` in `lib/`, in `ProgressEngine.pagesReadForDay` (imported,
  no stub). Repo's `max(startPage, newPage)` is the separate invariant clamp.

### Acceptance TCs (must-be-green) — all passing
- **F1 atomic:** TC-REPO-040 (happy), TC-REPO-041 (injected 2nd-write failure → full rollback, typed
  `DatabaseFailure`, no entry row, currentPage unchanged), TC-REPO-INV-001.
- **F2 un-finish:** TC-REPO-030 (finish sets `finishedAt==now`), TC-REPO-031 (correct below total →
  `finishedAt==null`, currentPage=100, back in active), TC-REPO-032 (re-finish keeps original instant).
- **F4 DB-open:** TC-DAO-OPEN-001 (corrupt file → `DatabaseOpenException`), TC-DAO-OPEN-002, TC-DAO-MIG-001.
- **Cascade:** TC-DAO-CASCADE-001/002 (`PRAGMA foreign_keys` asserted ON).
- **Idempotency:** TC-DAO-E-002 (3 edits → one row), TC-DAO-AGG-007 (period SUM counts day once),
  TC-REPO-011 (same-day downward correction → 1 row).
- **Aggregation:** TC-DAO-AGG-001..006; **reactivity:** TC-DAO-REACT-001/002/003; **DI:** TC-NF-002.

### Notes for downstream
- `BookRepositoryImpl(db, bookDao, entryDao)` takes DAOs as ctor params — the seam used to inject the
  throwing-DAO decorator for the rollback test; a real DAO double over the same `db` participates in the txn.
- Backdated logging would require recomputing the *next* entry's delta (today-only ⇒ today is always max date);
  schema is ready (TODO-1). `statistics_repository` exposes both one-shot and reactive streak/total for SP-06.
