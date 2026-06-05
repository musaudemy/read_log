---
name: impl-r5-library-shelves-ui
status: ongoing
created: 2026-06-05
parent: sp-r5-library-shelves-ui
---

## Micro-plan: 3-shelf cover-card library + import UI + remove manual entry

> Rebuild the Books tab per the design spec. **This subplan owns the AC-R6
> manual-entry removal** (now safe — every consumer is replaced here). Opens r6's
> reader; uses r3's `previewImport`/`commitImport`; derives shelves from a single
> stream (Eng C9).

## What to read first
- `plans/2026-06-05/design-spec-fb2-reader.md` (Part A library + metadata sheet + empty states), `sp-r5-…md`, `test-specs.md` sp-r5
- `lib/features/books/presentation/{pages,cubit,widgets}/*` (BooksCubit, book_tile, books_list_page, **book_form_page**, **progress_editor**, **ProgressUpdateCubit**, book_detail_page, reminder_field)
- `lib/features/books/domain/book_repository.dart` (`previewImport`/`commitImport`, watch streams), `lib/app/{home_shell,router}.dart`
- r3 `BookFileStore`, r6 reader route `/reader/:id`

## What to create new
- `BookshelfPage` — 3-shelf `SegmentedButton` (Reading / Not started / Finished) over **one `watchAllBooks()` stream split in the cubit** (C9): Reading = started & !finished; Not started = currentPage==startPage & no entries; Finished = finishedAt!=null. Per-shelf empty states (spec copy).
- `BookCoverCard` + `BookCoverPlaceholder` + promote `ReadTodayChip` (per spec): cover, title/author, ProgressBar overlay, finished badge, "▲N today" pill. Tap → `/reader/:id`. Missing-file card variant (Eng 6C / spec Part E).
- **Cover handling (no schema change):** add a `CoverStore` (covers dir keyed by book **uuid**); extract + cache the FB2 cover image at import (thread the cover bytes from `previewImport`'s already-parsed doc through `commitImport`, or extract once post-commit). Card loads from `CoverStore`, placeholder if none.
- Import flow UI: FAB/app-bar "Import" → file_picker `.fb2` → `previewImport` → if `missing` non-empty OR duplicate, show the **metadata-completion sheet** (fills ONLY missing fields; duplicate → friendly "already in your library") → `commitImport`. First-run **"how to add a book" empty state** (CEO R-4).
- FB2-derived **read-only** book detail: open reader, reset progress (reuses r7), delete (confirmDestructive). Keep the existing reminder field (out of scope to change).

## What to change in existing code
- **Remove the manual surface (AC-R6):** delete `book_form_page` create/edit of title/totalPages/startPage, `progress_editor.dart`, `ProgressUpdateCubit` (+ tests retargeted). Remove their routes/actions from `router.dart`/`home_shell.dart`. **Update `no_manual_surface_test.dart` to assert removal** (the full TC-R5-NOMAN set). Remove now-dead `addBook`/`updateBook` from the repo interface+impl IF no longer referenced (they were retained in r1 for this step) — keep `insertBookWithId` (backup/import).
- `BooksCubit`: replace active/finished streams with the 3-shelf derivation.
- `pubspec.yaml`/Android: register the **`.fb2` intent-filter** in `AndroidManifest.xml` ("open with ReadLog" → import) + handle the inbound intent (AC-IMPORT-INTENT). If full intent handling is large, implement the manifest + a documented handler and cover with a unit test; note any device-only piece for r9.

## Tests (write per test-specs.md sp-r5, then pass)
3-shelf derivation from one stream; cover-card render + placeholder + missing-file variant; import happy path; metadata sheet prompts ONLY missing fields; duplicate handling; **no manual create/page path remains** (TC-R5-NOMAN); open-reader navigation; cover extraction/caching. Retarget the broken manual-entry/ProgressUpdate tests.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + retargeted + prior) · `dart format` idempotent · no manual book/page UI path (grep) · tokens-only.
