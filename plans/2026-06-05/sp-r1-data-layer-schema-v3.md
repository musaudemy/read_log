---
name: sp-r1-data-layer-schema-v3
status: done
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Evolve the Drift schema to **v3**: make `Books` FB2-aware, add **UUID** sync
identity + an injected **id-generator seam**, store **reader settings**, and
remove the manual-book write surface. Foundation for all other subplans.

## What to read first
- [ ] `lib/core/database/tables.dart`, `app_database.dart` (schemaVersion 2, migration)
- [ ] `lib/core/database/daos/book_dao.dart`, `reading_entry_dao.dart`
- [ ] `lib/features/books/data/book_repository_impl.dart` (write path to retain)
- [ ] `lib/core/di/locator.dart` (clock seam → mirror for id seam)
- [ ] `test/core/database/app_database_migration_test.dart`, `test/helpers/v1_schema.dart`

## What to create new
- `core/database/` columns on `Books`: `uuid` (TEXT, unique), `format`
  (`'fb2'`), `filePath` (TEXT, relative), `fileHash` (TEXT), `totalChars` (INT),
  `seriesName`/`seriesIndex` (nullable, from `<description>`).
- `uuid` (TEXT) on `ReadingEntries` for sync identity.
- A `ReaderSettings` store: global defaults + per-book overrides (font size,
  family serif/sans, theme day/night, orientation lock). Table or key-value —
  Eng to choose.
- `core/di` **id-generator seam**: `String Function() newId` (uuid v4), seeded in
  `locator.dart`, overridable in tests (mirrors the `DateTime Function() clock`).
- `core/util` id generator wrapper (uses `uuid` package).

## What to change in existing code
- `Books.totalPages` becomes **derived** from `totalChars` (synthetic) — keep the
  column but populate it from the parser; `startPage` defaults 0.
- `BookRepositoryImpl.addBook` → `importBook(...)` shape (no manual totalPages);
  drop `updateBook` manual-edit path that exposes total pages/start.
- Retain `updateCurrentPage` **unchanged** (still the engine).
- `MigrationStrategy.onUpgrade`: add `if (from < 3) { …addColumns…; backfill
  uuids for existing rows via id seam; create ReaderSettings… }`. Keep
  `beforeOpen` PRAGMA.
- Bump `schemaVersion => 3`; regenerate `*.g.dart` via build_runner.

## Inter-module impact
- `backup` (sp-r8) reads the full schema generically — new cols auto-included.
- `books`/`statistics`/`habits` repos keep working (additive migration).
- Decision (CEO): pre-existing manual books on upgrade — legacy read-only vs drop.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R6 | No manual book/total-page write surface remains. |
| AC-R8 | Reader settings persist (global + per-book override). |
| AC-R17 | v2→v3 additive & non-destructive; UUIDs backfilled; id seam injected & test-overridable. |
| AC-R19 | `domain` stays Drift-free; impls swappable at DI. |
