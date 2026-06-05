---
name: impl-r7-progress-tracking
status: ongoing
created: 2026-06-05
parent: sp-r7-progress-tracking
---

## Micro-plan: reading → tracking engine integration

> Wire reading into the EXISTING engine. The pure tracker + the exit-commit are
> this subplan's core. **`updateCurrentPage` math is unchanged** (single clamp
> source — AC-NF5). `test-specs.md` sp-r7 is the behavioral contract for the
> tracker; implement to pass those TCs exactly (incl. the `>= T` boundary,
> TC-R7-TRACK-008).

## What to read first
- `lib/core/reader/`? no — create it. `lib/core/progress/progress_engine.dart`, `lib/features/books/data/book_repository_impl.dart` (`updateCurrentPage`, the `resetReadingProgress` stub to fill)
- `lib/core/fb2/synthetic_pages.dart` (`pageForOffset`/`offsetForPage`/`totalPages`/`isFinishedAtOffset`)
- r6 seam: `ReaderCubit.pageChanges` (broadcast `Stream<ReaderPageChange{charOffset,page,isJump}>`), `notifyExit({from})`, `currentCharOffset`; `Books.confirmedOffset`/`bookmarkOffset`
- `plans/2026-06-05/test-specs.md` (sp-r7 TCs) + design-spec dialogs (reset = `confirmDestructive`; on-exit = `confirmExitProgress`, default Keep); parent AC-R11..R16, CEO 4.5

## What to create new
- `lib/core/reader/reading_tracker.dart` (**PURE**, no Flutter/Drift): consumes page-change events with timestamps + `isJump`; maintains **`confirmedProgress`** (monotonic; a page advances it only when dwell on it ≥ `kReadingDwellFloor` (~1.5s, tunable named const) and it was reached by contiguous scroll, NOT a jump landing) and **`bookmark`** (latest position, incl. jumps). Deterministic; unit-tested with a fake clock + synthetic events. Match the sp-r7 TCs precisely.
- Exit-commit glue (in the reader feature): on `notifyExit`, take the tracker's `confirmedProgress` and call `BookRepository.updateCurrentPage(bookId, page, now)` ONCE, where:
  - **C3 tail rule:** if `SyntheticPages.isFinishedAtOffset(confirmedOffset, totalChars)` → commit `page = totalPages` (so `finishedAt` sets); else `page = pageForOffset(confirmedOffset)`.
  - persist `Books.confirmedOffset = confirmedOffset`.
- On-exit **Save/Keep dialog** (`confirmExitProgress`, default Keep): shown by `ReaderScreen` only when the exit bookmark page **> confirmedProgress** (skimmed ahead and stopped). "Save p.X" commits the bookmark page; "Keep p.Y" commits confirmed. AC-R14.

## What to change in existing code
- `BookRepositoryImpl.resetReadingProgress` (fill the stub, **transactional**): delete the book's `ReadingEntries`, set `currentPage = startPage`, `finishedAt = null`, `confirmedOffset = 0`, `bookmarkOffset = 0`. Wire a **"Reset reading progress"** action (reader settings sheet) behind `confirmDestructive()` with the CEO-4.5 blast-radius copy. AC-R15.
- Reader exit path (r6's `notifyExit`): extend from "flush bookmark only" to run the exit-commit + dialog. Keep bookmark-flush behavior.
- Do NOT duplicate the clamp; rely on `ProgressEngine`/`updateCurrentPage`. (recompute extraction `ProgressEngine.recomputeBook` is r8's job — don't do it here.)

## Tests (write per test-specs.md sp-r7, then pass)
Pure tracker: dwell≥T advances confirmed (monotonic); dwell<T doesn't; jump moves bookmark only (AC-R13); re-read earlier pages adds 0 to the day (AC-R11). Exit-commit: calls `updateCurrentPage` once; ahead-of-confirmed → Save/Keep both branches (AC-R14); finished-at-tail commits `totalPages` (C3). Reset: transactional wipe-to-baseline + confirm. Integration: a reader exit updates "pages read today"/streak/habits (AC-R16) via the unchanged engine. Use the fake clock.

## Acceptance (this step)
- `fvm flutter analyze` 0 issues · `fvm flutter test` all green (new + all prior) · `dart format` idempotent · `core/reader` pure · AC-NF5 grep still passes (clamp only in ProgressEngine).
