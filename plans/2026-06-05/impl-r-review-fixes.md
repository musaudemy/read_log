---
name: impl-r-review-fixes
status: ongoing
created: 2026-06-05
parent: fb2-reader-feature
---

## Micro-plan: pre-landing review fixes (blockers + ship-gate ACs)

> Fixes from the pre-landing review. Each fix is **test-first**: add the test
> that reproduces the bug (it must FAIL against current code), then fix. The two
> CRITICALs are reachable defects the unit tests structurally miss.

## C-1 (CRITICAL — data loss) — backup reconcile/swap not idempotent
`lib/features/backup/data/backup_service.dart` (`_swapInStagedBooks` ~:214, `reconcile` ~:394).
Crash window: after `tmp→books` rename succeeds but before the marker is deleted, a
re-run of `_swapInStagedBooks` renames the NEW `books/` aside and (tmp now absent)
creates an empty `books/`, then deletes `books_old/` → **all book files lost**.
**Fix:** delete the `.swap_pending` marker **immediately after** the `tmp→books`
rename succeeds (before deleting `books_old/`); make `reconcile()` treat
"marker present + tmp absent + books present" as *swap-already-done* (clear
`books_old/` + marker only; never rename `books/` aside). **Test (must fail first):**
seed exactly that on-disk state (marker present, tmp absent, `books/` holding the
NEW files) → run `reconcile()` → assert all book files survive.

## C-2 (CRITICAL — progress loss) — reader system-back bypasses commit
`lib/features/reader/presentation/pages/reader_page.dart` (reader entered via
`context.push('/reader/:id')`; `_onBack` wired only to the overlay button).
Android hardware/gesture back pops the route directly → neither `commitOnExit` nor
a final bookmark flush runs (AC-R14/R16 defeated on the dominant exit path).
**Fix:** wrap `ReaderScreen` in `PopScope(canPop: false, onPopInvokedWithResult: …)`
running the same sequence as `_onBack`: settle → if `exitNeedsDialog` show
Save/Keep → `commitOnExit` → then pop. Keep the existing `_committed` guard (no
double-commit on back+background). **Test (must fail first):** a widget test that
triggers a real Navigator/system pop (NOT a direct cubit call) and asserts
`updateCurrentPage` was invoked exactly once + bookmark flushed.

## H-1 (HIGH — AC-PERF) — import-path parse on the UI thread
`book_repository_impl.dart` (`previewImport` ~:272, `_cacheCover` ~:417) call
`Fb2Parser.parse` synchronously. **Fix:** route import parse + cover extraction
through the existing isolate seam (`Fb2ParseRunner`/`isolateParseFb2`, the one the
reader open uses) so a large/image-heavy import can't jank/ANR. Test: import path
uses the isolate seam (verify via the injectable runner/seam in a test).

## H-2 (HIGH — AC-PARSE-ROBUST) — no FB2 size ceiling
No size guard anywhere. **Fix:** a named `kMaxFb2Bytes` const; reject larger files
with a typed `ImportFailure` (import path) / `ReaderError` (open path) **before**
reading/parsing. Test: an over-cap file is rejected with the typed failure, no parse.

## M-1 (MEDIUM — AC-R10/C4) — layout-based offset mapping
`reader_page.dart:77` `_onScroll` maps offset by `pixels/maxScrollExtent*totalChars`
(font/screen-dependent → bookmark not device-independent). **Fix:** anchor to the
**top visible node's `charOffset`** (content-anchored, deterministic). Test: same
content position yields the same offset across font sizes (or document the chosen
approach explicitly if a full fix is deferred).

## M-2 / M-3 (MEDIUM — cheap robustness)
- M-2: `reconcile()` no-marker `books_old/` branch — guard to **refuse deleting
  `books_old/` when `books/` is missing/empty** (belt-and-suspenders w/ C-1).
- M-3: `snapshot_test.dart` coverage guard derives columns from a dumped row (skips
  empty tables) → derive expected columns from `table.$columns` (live schema).

## Acceptance
- Each bug has a test that **failed before** the fix and passes after.
- `fvm flutter analyze` 0 issues · full `fvm flutter test` green · `dart format` idempotent · AC-NF5 intact.
- C-1/C-2 closed; H-1/H-2/M-1/M-2/M-3 addressed. Then Architect re-reviews the blockers.
