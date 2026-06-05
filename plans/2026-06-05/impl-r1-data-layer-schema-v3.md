---
name: impl-r1-data-layer-schema-v3
status: done
created: 2026-06-05
parent: sp-r1-data-layer-schema-v3
---

## Micro-plan: schema v3 + UUID seam + ReaderSettings (ADDITIVE only)

> **Sequencing rule (critical):** r1 is **purely additive** so the tree compiles +
> all existing tests stay green at the end of this step. The **removal** of the
> manual `addBook`/`updateBook` write surface and its grep test happen in **r5**
> (when their UI callers are deleted). Do NOT remove manual methods here.

## What to read first
- `lib/core/database/tables.dart`, `app_database.dart` (schemaVersion 2, migration), `daos/book_dao.dart`, `daos/reading_entry_dao.dart`
- `lib/core/di/locator.dart` (clock seam pattern to mirror), `lib/features/books/data/book_repository_impl.dart`
- `test/helpers/v1_schema.dart` + `test/core/database/app_database_migration_test.dart` (frozen-schema test pattern)
- `plans/2026-06-05/test-specs.md` → sp-r1 TCs; Eng Review conditions C2/C3/C4/C5/C8 in the parent plan

## What to create new
- **Books columns (additive):** `uuid TEXT` (nullable, then UNIQUE INDEX), `format TEXT` default `'fb2'`, `filePath TEXT` nullable, `fileHash TEXT` nullable, `totalChars INT` default 0, `seriesName TEXT` nullable, `seriesIndex TEXT` nullable, `bookmarkOffset INT` default 0, `confirmedOffset INT` default 0. (positions store CHAR OFFSETS — C4.)
- **ReadingEntries column:** `uuid TEXT` (nullable, then UNIQUE INDEX).
- **`ReaderSettings` table (C5):** `id` PK, `bookId INT` nullable (FK Books, cascade; **null row = global defaults**), `fontScale REAL` nullable, `fontFamily TEXT` nullable (`'serif'|'sans'`), `themeMode TEXT` nullable (`'day'|'night'|'system'`), `orientationLock TEXT` nullable. **Merge rule = field-level (C5/TC-R1-RS-003):** effective setting = per-book field ?? global field ?? hardcoded default. Lock this in a documented pure helper.
- **id-generator seam (C2):** `AppDatabase(super.executor, {String Function()? newId})` defaulting to a real uuid-v4 generator; expose for the migration backfill and tests. A `core/util` uuid wrapper (uses the already-transitive `uuid` package — promote to a direct dep).
- **Repo additions (additive, C8):** add `importBook(...)` and `resetReadingProgress(...)` to `BookRepository` + impl **stubs** that throw `UnimplementedError` (filled by r3/r7). Keep `BookDao.insertBookWithId`. Do NOT remove `addBook`/`updateBook` yet.

## What to change in existing code
- `tables.dart`: add the columns/table above (defaults so ADD COLUMN backfills non-empty tables — mirror the v2 `reminderEnabled` comment).
- `app_database.dart`: `schemaVersion => 3`; `onUpgrade` add `if (from < 3) { addColumn×N; createTable(readerSettings); backfill uuid via newId for books + reading_entries; CREATE UNIQUE INDEX on both uuids; UPDATE books SET format='legacy' for all pre-existing rows (legacy = no file, read-only) }`. Keep `beforeOpen` PRAGMA. Thread `newId` into the migration (NOT via getIt — migration runs before DI).
- `locator.dart`: register the id seam; pass it where `AppDatabase` is constructed (prod uses real uuid).
- Regenerate: `fvm dart run build_runner build --delete-conflicting-outputs` (commit the updated `*.g.dart`).

## Tests (test-first per test-specs.md sp-r1)
- New `test/helpers/v2_schema.dart` (frozen v2 DDL: Books+reminder/category cols, ReadingEntries, Habits; stamp `user_version=2`, seed rows).
- Migration v2→v3: rows preserved; uuids backfilled non-null + unique (deterministic via injected `newId`); new tables/columns exist; FK pragma on; idempotent re-open; legacy books marked `format='legacy'`.
- ReaderSettings field-level merge (global only; per-book override; partial override falls back per field).
- Existing migration/db/repo tests still green (additive).

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green · `dart format` idempotent · generated files committed · **no existing test broken** (additive).
