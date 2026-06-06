# Fix: C-2 PopScope regression — a throwing on-exit bookmark write traps the user on the reader

status: done
branch: feature/fb2-reader
severity: Medium (regression introduced by the C-2 PopScope fix)

## 1. PLAN

### The bug
`lib/features/reader/presentation/pages/reader_page.dart` wraps the loaded reader in
`PopScope(canPop: false, onPopInvokedWithResult: _onPopInvoked)`. Both exit handlers —
`_onPopInvoked` (system/gesture back, ~:172-183) and `_onBack` (overlay back button,
~:161-164) — do `await _settleAndCommitOnExit()` BEFORE popping, with no guard.

`_settleAndCommitOnExit` → `cubit.prepareExit()` → `flushBookmark()` →
`_repository.saveBookmark()` → an **unguarded** Drift write
(`reader_repository_impl.dart:49-52`). Under a DB fault (disk full / locked / corrupt)
that write throws; the exception propagates out of `_settleAndCommitOnExit()` before
`Navigator.pop()` runs. Because `canPop: false`, the framework already declined to pop,
so the user is **trapped on the reader** (back does nothing). Pre-fix, system-back always
popped — so this is a regression on the dominant exit path.

`commitOnExit`'s `updateCurrentPage` already returns a `Result` (non-throwing) and its
`saveConfirmedOffset` is already try/caught — only the `prepareExit`/`flushBookmark`
bookmark write was left able to throw.

### The fix (minimal, no behavior change on the happy path)
Guarantee the pop runs regardless of the exit/commit/bookmark outcome:
- `reader_page.dart` `_onPopInvoked` AND `_onBack`: wrap `await _settleAndCommitOnExit()`
  in `try { … } catch (_) { /* exit must still proceed */ }`, then run the existing
  `if (!mounted) return;` + `if (navigator.canPop()) navigator.pop()` (for `_onBack`,
  the existing `if (mounted) context.pop()`).
- ALSO harden `flushBookmark` (cubit) / `saveBookmark` (repo write) defensively so the
  bookmark write swallows its own error — but the exit-handler guard is the REQUIRED part
  that makes a throw unable to trap the user.
- Do NOT weaken the commit: progress commit + bookmark flush are still ATTEMPTED; we only
  ensure a failure can't block the pop.

### Files to change
1. `lib/features/reader/presentation/pages/reader_page.dart`
   - `_onBack`: guard the await; pop unconditionally after.
   - `_onPopInvoked`: guard the await; pop unconditionally after.
2. `lib/features/reader/presentation/cubit/reader_cubit.dart`
   - `flushBookmark`: swallow the write error (defensive belt-and-suspenders so even the
     overlay/background path can't throw out of prepareExit).

## 2. REVIEW (architecture fit)
- Honors "Named, typed errors / no raw Drift internals reach the UI" — a Drift write
  failure is now swallowed at the exit boundary instead of crashing the pop.
- No change to the core progress algorithm, the `_committed`-once guard, or the
  `updateCurrentPage` clamp source (AC-NF5 untouched).
- C-2 intent preserved: the exit sequence (settle → commit → flush) is still ATTEMPTED on
  every back; we only ensure a throw can't defeat the pop. The existing C-2 tests
  (commit-once + bookmark flushed on a normal back) must stay green.

## 3. TEST (test-first — must fail before, pass after)
Add to `test/features/reader/presentation/reader_pop_scope_test.dart` (sibling to the
existing C-2 tests, reusing the same harness):

- **New test:** stub `repo.saveBookmark` to THROW (a `StateError`/DB-fault stand-in),
  pump the real pushed `MaterialPageRoute` reader, dwell-read forward, then drive a REAL
  system back via `tester.binding.handlePopRoute()`. Assert the reader **still pops**
  (`find.byType(ReaderScreen)` → `findsNothing`, `find.text('open reader')` →
  `findsOneWidget`). This must throw-and-trap (test FAILS) against current code, and pass
  after the guard.
- Keep both existing C-2 tests green (commit once on a normal back; commit-once under the
  back+background race).

## 4. IMPLEMENT
Write the test, confirm FAIL, apply the two-file guard, confirm PASS, then run the full
gate.

## Definition of done
- new "throwing saveBookmark → reader still pops" test FAILED before, passes after
- `fvm flutter analyze` → 0 issues
- full `fvm flutter test` → all green (0 failed / 0 hung); existing C-2 tests still green
- `fvm dart format --set-exit-if-changed .` → 0 changed
