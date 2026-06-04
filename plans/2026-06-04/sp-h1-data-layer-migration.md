---
name: sp-h1-data-layer-migration
status: done
created: 2026-06-04
parent: habits-feature
---

# SP-H1 — Habit Data Layer + Drift Migration v2

## Goal
Add the `Habits` table and per-book reminder columns via a Drift migration (schemaVersion 1→2),
with a `HabitDao` and `HabitRepository`, preserving all existing data.

## What to read first
- Parent plan → Data model + "Adding a Drift migration" in `CLAUDE.md`
- `lib/core/database/{tables.dart,app_database.dart,daos/reading_entry_dao.dart}` (existing patterns)
- `lib/features/books/data/book_repository_impl.dart` (repo pattern)

## What to create / change
- `core/database/tables.dart` — add `Habits` table (id, name, type TEXT, targetPages INT NULL, createdAt, archivedAt NULL, sortOrder default 0); add columns to `Books`: `reminderEnabled` (bool, default false), `reminderTime` (TEXT NULL `HH:mm`).
- `core/database/app_database.dart` — bump `schemaVersion 1 → 2`; `onUpgrade`: `if (from < 2) { m.createTable(habits); m.addColumn(books, books.reminderEnabled); m.addColumn(books, books.reminderTime); }`. Keep `beforeOpen` FK pragma. Add `habitDao` accessor.
- `core/database/daos/habit_dao.dart` — `watchActiveHabits()` (archivedAt null, order by sortOrder), `watchAllHabits()`, `getById`, `insert`, `updateHabit`, `archive(id, at)`, `delete`, `nextSortOrder()`.
- `features/habits/domain/habit.dart` — `Habit` entity (Equatable) + `HabitType {yesno, count}`; `isCount`/validation helpers (no Flutter/Drift imports).
- `features/habits/domain/habit_repository.dart` — interface (CRUD + watch).
- `features/habits/data/habit_repository_impl.dart` — wraps `HabitDao`; maps rows ↔ domain. (Grid/streak read paths come in SP-H2/H3 using `ReadingEntryDao` + `HabitEngine`.)
- `core/di/locator.dart` — register `HabitDao`, `HabitRepository` (lazy singletons over the one DB).
- Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs` (commit `*.g.dart`).

## Key notes
- Migration MUST be additive & non-destructive; existing Books/ReadingEntries untouched.
- `type` stored as TEXT (`'yesno'|'count'`) mapped to the `HabitType` enum in the repo (no enum-index storage — rename-safe).
- Keep SQL in the DAO; mapping/business rules in the repo/domain.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-1 | Migration v1→v2 creates `Habits` + Books reminder columns; **existing data preserved** (ACH-11) |
| AC-2 | `HabitDao` CRUD + `watchActiveHabits` (archive hides) work on in-memory Drift |
| AC-3 | DI resolves `HabitDao`/`HabitRepository` as singletons |
| AC-4 | `build_runner` regenerates cleanly; analyze 0 |

## Tests (in-memory Drift)
- **Migration test:** build a v1 DB (seed a book + entries), open as v2, assert data intact + new table/columns exist.
- DAO CRUD + archive/sortOrder ordering; repo row↔domain mapping incl. `targetPages` null for yes/no.

## Agent
`flutter-developer`.

---

## Review-Driven Updates (2026-06-04 — authoritative; overrides conflicts above)
- **Category hook (user pick):** add nullable `Books.categoryId` (INT NULL) **and** `Habits.categoryId` (INT NULL) to the v2 migration. No `Categories` table; null = uncategorized/global. Feature deferred — columns are unused for now.
- **`reminderEnabled` default backfill (Eng A-4.2):** declare the column `withDefault(const Constant(false))` so the generated `ALTER TABLE ADD COLUMN` backfills existing rows (a NOT NULL column added without a default fails on a non-empty table). Assert post-upgrade a pre-existing book has `reminderEnabled == false`.
- **CRITICAL — v1 migration fixture test (Eng A-4 / ACH-18):** there is **no prior-version schema fixture** in the repo. Add a hand-rolled one: open a raw SQLite at the *current generated v1 DDL* (CREATE TABLE books/reading_entries exactly as today) via `customStatement`, seed a book + reading entry, then construct `AppDatabase` (v2) on that file and assert: (a) book + entry intact, (b) old book `reminderEnabled == false`, (c) `Habits` + both `categoryId` columns queryable & null, (d) `PRAGMA foreign_keys` ON. (Eng Decision 5A — hand-rolled now; Drift `SchemaVerifier` infra deferred to a future v3.)
- **Single `HabitType` mapping (Eng Q-4):** put `HabitType.fromStorage(String)` / `.toStorage()` on the domain enum; reused by the repo mapper **and** the backup DTO (no second parser).

---

## Implementation Result (2026-06-04 — flutter-developer)

**Status: DONE.** Migration v1→v2 landed additively; all existing data preserved; baseline green (analyze 0, full suite 336 green, `dart format` idempotent, `build_runner` clean). drift/drift_dev unchanged at 2.29.0.

**Files created**
- `lib/core/database/daos/habit_dao.dart` — `watchActiveHabits`/`watchAllHabits`/`getById`/`watchById`/`insertHabit`/`updateHabit`/`archive`/`unarchive`/`deleteHabit`/`nextSortOrder` (+ `getAllHabits`/`deleteAllHabits` for H5).
- `lib/features/habits/domain/habit.dart` — `Habit` (Equatable) + `enum HabitType {yesno,count}` with the **single** `fromStorage`/`toStorage` mapping (unknown ⇒ `FormatException`) + `isValidShape` (count ⇒ target ≥ 1). No Flutter/Drift imports.
- `lib/features/habits/domain/habit_repository.dart` — CRUD + `watchActiveHabits`/`watchAllHabits` only (grid/streak deferred to H2, per spec).
- `lib/features/habits/data/habit_repository_impl.dart` — wraps `HabitDao`, validates shape (`Result`/`ValidationFailure`), maps rows↔`Habit` via the one `HabitType` mapping; yes/no normalizes target to null; count→yes/no edit clears stale target.
- `test/helpers/v1_schema.dart` — frozen v1 DDL (books/reading_entries/date-index, verified against the generated schema) + `buildV1DatabaseFile(...)`.
- `test/core/database/app_database_migration_test.dart` — TC-HMIG-001..004.
- `test/features/habits/{domain/habit_test.dart, data/habit_dao_test.dart, data/habit_repository_impl_test.dart}` — TC-HENG-MAP-*, TC-HDAO-*, repo CRUD/mapping.

**Files changed**
- `lib/core/database/tables.dart` — new `Habits` table (id, name, type TEXT, targetPages INT NULL, createdAt, archivedAt NULL, sortOrder default 0, categoryId INT NULL); `Books` += `categoryId` INT NULL, `reminderEnabled` BOOL `withDefault(false)`, `reminderTime` TEXT NULL.
- `lib/core/database/app_database.dart` — `schemaVersion 1→2`; `onUpgrade` `if (from < 2)` → `createTable(habits)` + `addColumn(books, categoryId/reminderEnabled/reminderTime)`; kept `beforeOpen` FK pragma; added `Habits`/`HabitDao` to `@DriftDatabase`; `habitDao` accessor generated.
- `lib/core/di/locator.dart` — registered `HabitDao` + `HabitRepository` (lazy singletons over the one DB).
- `test/core/database/app_database_test.dart` — the two DB-schema assertions bumped `== 1 → == 2` (TC-DAO-OPEN-002, TC-DAO-MIG-001); added a `Habits` empty-check. **Backup envelope version untouched (stays 1 — H5's job).**
- `test/helpers/db_harness.dart` — added `seedHabit(...)`.
- `pubspec.yaml`/`.lock` — added `sqlite3: 2.9.4` to `dev_dependencies` (pinned to the already-locked transitive version → resolution unchanged) so the migration-test helper can hand-build the v1 fixture; resolves `depend_on_referenced_packages`. drift/drift_dev untouched.
- Regenerated + committed `*.g.dart` (`app_database.g.dart`, `habit_dao.g.dart`).

**TC-HMIG-001 (CRITICAL) — how it works:** Drift 2.29 builds DDL from column metadata (no embedded `CREATE TABLE` strings) and `NativeDatabase`'s `NoVersionDelegate` never writes `user_version`, so driving a bare executor's `beforeOpen` left `user_version=0` (would mis-route to `onCreate`) and tripped `_BeforeOpeningExecutor`'s open-assert. Resolved by seeding the v1 fixture with the **raw `sqlite3` API** (the same native lib Drift uses): exec frozen v1 DDL + rows, `PRAGMA user_version = 1`, close; then `AppDatabase(NativeDatabase(file))` re-opens and runs `onUpgrade(1→2)`. Asserts (a) book intact, (b) entry intact, (c) `reminderEnabled==false`/`reminderTime==null` (default backfill), (d) `Habits` queryable & empty, (e) both `categoryId` columns null, (f) FK ON, (g) `schemaVersion==2`. TC-HMIG-004 proves the default backfilled **two** pre-existing rows.

**Contracts confirmed:** migration additive & non-destructive · `reminderEnabled` default backfills · single `HabitType` mapping (one `fromStorage`/`toStorage`, reused by repo; available for H5 backup) · domain layer Flutter/Drift-free · SQL in DAO, mapping/validation in repo/domain.

**Note for downstream (test-spec deviation, non-weakening):** the migration fixture is built with the raw `sqlite3` API rather than a Drift `customStatement`-driven executor — same intent ("hand-rolled v1 DDL, no `SchemaVerifier`"), and strictly more correct (it actually sets `user_version=1`). All TC-HMIG assertions (a–g) are met. Surfaced for the Architector.
