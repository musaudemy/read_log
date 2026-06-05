---
name: impl-r3-book-file-storage
status: ongoing
created: 2026-06-05
parent: sp-r3-book-file-storage
---

## Micro-plan: book file storage + import flow

> **Interface refinement (architect-approved):** r1's `importBook({required String
> pickedPath})` stub is replaced by a **two-step flow** so the UI (r5) can prompt
> for missing metadata between parse and insert: **`previewImport` → (r5 prompts) →
> `commitImport`**. Update r1's "no-manual-surface" test so it still forbids a
> manual *type-your-own-book* / *type-current-page* path, but allows this import API.

## What to read first
- `lib/core/fb2/{fb2_parser,fb2_metadata,fb2_document,synthetic_pages}.dart` (r2 — the parse + `totalChars` + `pageSize`)
- `lib/features/books/data/book_repository_impl.dart`, `domain/book_repository.dart` (r1 stubs to fill), `daos/book_dao.dart` (`insertBookWithId` retained)
- `lib/core/database/app_database.dart` (app-docs dir pattern), `lib/core/di/locator.dart` (id seam `getIt<IdGenerator>()`)
- `plans/2026-06-05/sp-r3-book-file-storage.md` + the **sp-r3 section of `test-specs.md`**; parent Eng 6A/6B/6C

## What to create new
- `features/books/data/book_file_store.dart` — resolves `<appDocs>/books/`; `Future<({String relPath,String hash})> store(List<int> bytes)` copies to `<uuid>.fb2` (uuid via `IdGenerator`), sha256 via `crypto`; `delete(relPath)` (idempotent); `resolve(relPath)→absolute`; `exists(relPath)`. App-private only; never trust the picked filename.
- `features/books/domain/` import types: `ImportPreview { Fb2Metadata metadata; Set<Fb2MissingField> missing; int totalChars; bool hasCover; int? duplicateBookId; }` + a `BookMetadata` value for resolved fields.
- Repo API (replaces the r1 stub): `Future<Result<ImportPreview>> previewImport(String pickedPath)` (read bytes → parse → hash → **dedupe check by hash before any copy** (6A/AC-R3) → return; no DB write); `Future<Result<int>> commitImport({required String pickedPath, required BookMetadata resolved, required int totalChars, required String hash})` — copy file → insert Book row (`format:'fb2'`, `filePath`, `fileHash`, `totalChars`, `totalPages = SyntheticPages.totalPages(totalChars)`, `uuid`) → **rollback the copied file if the insert throws** (6A).

## What to change in existing code
- `book_repository.dart`/`_impl.dart`: replace `importBook` stub with `previewImport`/`commitImport`; `deleteBook` deletes the **row first** (entries cascade) then the file (idempotent) (6B); add typed missing-file failure on `resolve` (6C). Keep `resetReadingProgress` stub (r7).
- Update r1's no-manual grep test to the refined import API (still asserts no manual page/totalPages typing path).
- `pubspec.yaml`: promote `crypto` to a direct dep (already transitive; confirm no analyzer/test/drift bump).
- `locator.dart`: register `BookFileStore`.

## Tests (write per test-specs.md sp-r3, then pass)
store+sha256+resolve/exists; **dedupe by hash** (AC-R3); **orphan avoidance** (copy ok / insert fail → file removed, no orphan); delete order (row then file, idempotent on missing file); missing-file `resolve` → typed failure; `previewImport` reports missing fields + duplicate + totalChars; `commitImport` sets `totalPages` from `totalChars`. Use a fake `BookFileStore`/temp dir + the fake id generator.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + all prior) · `dart format` idempotent · no orphan file/row on any failure path.
