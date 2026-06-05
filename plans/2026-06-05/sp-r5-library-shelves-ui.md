---
name: sp-r5-library-shelves-ui
status: ongoing
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Rebuild the Books tab as a **3-shelf library** (Reading / Not started /
Finished) of **cover-image cards**, with **FB2 import** as the only way to add a
book. Removes the manual add/edit UI.

## What to read first
- [ ] sp-r4 design spec; sp-r3 import flow; sp-r1 schema
- [ ] `features/books/presentation/{pages,cubit,widgets}` (BooksCubit, book_tile,
      books_list_page, book_form_page, book_detail_page)
- [ ] `lib/app/home_shell.dart`, `router.dart` (tab + routes)

## What to create new
- `BookshelfPage` with 3 shelves (TabBar/segmented) over reactive streams;
  cover-card widget; per-shelf empty states.
- Import entry point (FAB/app-bar action) → sp-r3 flow → **missing-metadata
  prompt** (only absent fields).
- Book detail/actions: open reader, reset progress, delete.

## What to change in existing code
- `BooksCubit`/repository streams: expose `watchReading/watchNotStarted/
  watchFinished` (derive from currentPage/startPage/finishedAt).
- **Remove** `book_form_page` manual create/edit of title/totalPages/startPage and
  the manual progress editor (`progress_editor.dart`, ProgressUpdateCubit) — or
  reduce to FB2-derived read-only detail.
- Update `router.dart`/`home_shell.dart` labels/routes accordingly.

## Inter-module impact
- Opens sp-r6 reader; reminder field (existing) stays but see TODOS re: rethink.
- Stats/habits unaffected (read the same tables).

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R4 | 3 shelves derive correctly from progress + finishedAt. |
| AC-R5 | Cover-card library per design spec; minimalist retained. |
| AC-R2 | Import prompts only for missing metadata. |
| AC-R6 | No manual book/page entry path remains. |
