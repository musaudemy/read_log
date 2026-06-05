---
name: impl-r8-backup-v3
status: ongoing
created: 2026-06-05
parent: sp-r8-backup-v3
---

## Micro-plan: backup v3 — generic schema snapshot + zip-with-files

> **User decision D-D = fully-generic, schema-driven snapshot** (overrode the
> curated alternative). Eng's caveat is handled by a **post-restore recompute**:
> export is generic (all tables/columns); import generic-inserts, then recomputes
> the *derived* progress fields. **Replaces backup v2 (no back-compat — redesign
> freely; no real backups exist).**

## What to read first
- `lib/core/backup/backup_model.dart` + `lib/features/backup/data/backup_service.dart` (v2 — being REPLACED; lift the recompute walk at ~:197) + its cubit/settings page
- `lib/core/database/app_database.dart` (`schemaVersion=3`, `allTables` introspection), `tables.dart`
- `lib/core/progress/progress_engine.dart` (extract recompute here), `lib/features/books/data/{book_file_store,cover_store}.dart` (files to bundle)
- `plans/2026-06-05/sp-r8-backup-v3.md` + the **sp-r8 section of `test-specs.md`**; parent Eng C1/C6, 5A–5D, 1E (zip-slip), ADR-8

## What to create new
- `core/backup/snapshot.dart` — **generic** dump via Drift introspection: `{ formatVersion, schemaVersion, exportedAt, tables: { <table>: [rowMap...] } }` for every table, **minus the denylist** (`Books.reminderEnabled`/`reminderTime` — device-local, 5C). Strict typed reads on import (don't lose the loud-failure safety).
- `core/backup/archive.dart` — write/read a **zip** (`archive` pkg): `backup.json` (the manifest) + `books/<uuid>.fb2` (raw book files; **covers are NOT bundled — re-extracted on import** since they're derivable). Comment-header the temp-swap state machine.
- `ProgressEngine.recomputeBook(startPage, totalPages, orderedEndPages) → (perEntryPagesRead, currentPage, finishedAtFlag)` (C6) — the single recompute home; used by v3 import (and replaces the v2 inline walk).
- Import flow (**atomic**, C1/5B): (1) read zip, **validate `schemaVersion` — reject NEWER before any mutation** (clear message); (2) extract files to `books_import_tmp/` with **zip-slip sanitization** (reject `..`/absolute, 1E/5D); (3) DB restore **in one transaction**: wipe tables, generic-insert all rows, then **recompute** the derived progress fields (currentPage/finishedAt/pagesRead) per book from the entry `endPage` sequence (raw `bookmarkOffset`/`confirmedOffset`/`totalChars`/uuid/etc. restored verbatim; reminders default off, **drop the post-commit rescheduleAll**, 5C); (4) on DB success **atomically swap** `books/` ← tmp (rename old→`books_old/`, tmp→`books/`, delete old); (5) startup **reconcile** for a crash between commit and swap. Any failure before the swap → delete tmp, DB rolled back → original state intact.

## What to change in existing code
- Replace `BackupModel` (v2 curated DTOs) + rewrite `backup_service` for the snapshot+zip; drop v1/v2 JSON read. Update the backup cubit + settings page (export → share a `.zip`; import → pick a `.zip`).
- `pubspec.yaml`: add **`archive`** — first run `fvm flutter pub add archive` (or `--dry-run`) and CONFIRM the lock delta touches only `archive` (+ leaf deps), NOT analyzer/test/drift. If it would bump the pins, STOP and report.
- Refactor the (removed) v2 recompute callers to `ProgressEngine.recomputeBook`.

## Tests (write per test-specs.md sp-r8, then pass)
Round-trip lossless after recompute (export → wipe → import → identical state, derived recomputed); **generic coverage guard** (every table+column except the denylist appears in the snapshot — fails if a new column is dropped); **file+DB atomic restore** with named failure paths (DB-restore throws → files+DB both rolled back, prior library intact; crash-between-commit-and-swap → reconcile); newer `schemaVersion` rejected **before** mutation; **zip-slip** entry rejected; reminders excluded + not rescheduled; retarget/replace the v2 backup tests.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + retargeted + prior) · `dart format` idempotent · `archive` is the only new dep + pins intact · recompute lives only in `ProgressEngine` (AC-NF5).
