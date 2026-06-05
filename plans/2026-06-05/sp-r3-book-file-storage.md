---
name: sp-r3-book-file-storage
status: done
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Own the **book-file lifecycle**: pick an `.fb2` (file_picker), copy it into an
**app-private** `books/` directory, dedupe by content hash, link it to a `Book`
row, and handle delete + missing-file gracefully.

## What to read first
- [ ] `lib/core/database/app_database.dart` (`getApplicationDocumentsDirectory` usage)
- [ ] sp-r1 (`Books.filePath/fileHash`), sp-r2 (metadata extraction)
- [ ] existing `file_picker`/`path_provider`/`path` usage (backup service)

## What to create new
- `features/books/data/book_file_store.dart` — resolve `<appDocs>/books/`;
  `import(pickedPath)` → hash (sha256), copy as `<uuid>.fb2`, return rel path +
  hash; `delete(relPath)`; `resolve(relPath)` → absolute; `exists()`.
- `features/books/domain/book_repository.dart`: add `importBook(...)` returning
  `Result<int>` — parse metadata → (prompt missing) → store file → insert row in
  **one** flow; rollback file on row-insert failure.
- Import cubit/flow wiring (BooksCubit or a dedicated ImportCubit).

## What to change in existing code
- `BookRepositoryImpl`: implement `importBook`; `deleteBook` also deletes the file
  (after row delete; idempotent), mirroring cancel-on-delete reminder discipline.

## Inter-module impact
- sp-r5 triggers import from the library; sp-r8 bundles `books/` into the zip and
  restores it; missing-file state surfaces in library + reader.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R1 | Import copies file to app-private storage + creates a linked book. |
| AC-R3 | Same-hash re-import detected (no silent duplicate). |
| — | Delete removes file + row; missing file yields a typed failure, not a crash. |
| — | File op + row insert are consistent (no orphan file/row on partial failure). |
