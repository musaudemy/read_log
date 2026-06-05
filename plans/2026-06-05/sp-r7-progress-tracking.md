---
name: sp-r7-progress-tracking
status: ongoing
created: 2026-06-05
parent: fb2-reader-feature
---

## Goal
Wire reading into the **existing tracking engine**: derive confirmed progress
from reading (dwell-floor), keep a separate resume bookmark, and commit
**monotonic** progress on exit via `updateCurrentPage` — with the conditional
save/keep dialog and a reset action.

## What to read first
- [ ] `lib/features/books/data/book_repository_impl.dart` (`updateCurrentPage`)
- [ ] `lib/core/progress/progress_engine.dart` (clamp = single source of truth)
- [ ] sp-r2 (synthetic pages), sp-r6 (scroll offset + jump events)
- [ ] `TodayTotalCubit` / statistics (headline updates after commit)

## What to create new
- `core/reader/reading_tracker.dart` (PURE): given a stream of (page, dwellMs,
  isJump) events, maintain **confirmedProgress** (advances only on dwell ≥ `T`,
  monotonic) and **bookmark** (latest position). Deterministic, unit-tested with
  a fake clock. `T` = tunable constant.
- Exit-commit logic: on reader close/background, call
  `updateCurrentPage(book, offsetForPage(confirmedProgress), now)`; if exit
  position > confirmedProgress → conditional **Save X / Keep Y** dialog (default
  Keep).
- `resetReadingProgress(bookId)` repo method (transactional): clear entries /
  reset currentPage & finishedAt to baseline for a re-read.
- Persist bookmark + confirmedProgress (sp-r1 columns or reader-settings store).

## What to change in existing code
- `BookRepositoryImpl`: add `resetReadingProgress`; ensure FB2 books use the
  **up-only** rule (guard against downward commits except via reset).
- Keep `updateCurrentPage` math intact (no clamp duplication — AC-NF5).

## Inter-module impact
- Drives `TodayTotalCubit`, statistics, **habits grid** (all derive from
  ReadingEntries) — no engine change, just a new caller.

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-R11 | Up-only; re-reading earlier pages adds 0 to the day. |
| AC-R12 | Sub-`T` skim does not advance confirmed progress. *(MVP/P2 per CEO.)* |
| AC-R13 | Bookmark independent of progress; reopen returns to it. |
| AC-R14 | Exit commits via `updateCurrentPage`; ahead-of-progress shows dialog. |
| AC-R15 | Reset-progress works (transactional). |
| AC-R16 | Headline/streaks/stats/habits update from reader-committed progress. |
