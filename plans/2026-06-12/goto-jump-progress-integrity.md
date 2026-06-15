# Plan — Go-to-page slider + forward-jump progress-integrity fixes

status: done
date: 2026-06-12
result: 1015 tests green · analyze 0 issues · APK debug build OK
owner: musa (flutter-debugger agent)

Two related bugs in the FB2 reader. (D) is a reading-progress INTEGRITY bug.

---

## BUG C (simple) — go-to-page slider must not navigate on release

**File:** `lib/features/reader/presentation/widgets/reader_settings_panel.dart` (`_GoToPageRow`).

**Current:** the Slider `onChangeEnd` calls `_onSliderChangeEnd → _jumpTo → cubit.goToPage`.
**Owner wants:** the slider ONLY live-updates the page-number field (`onChanged`); navigation
happens ONLY via the typed field + the **Go** button.

**Fix:** remove `onChangeEnd` from the Slider (and the now-dead `_onSliderChangeEnd`). Keep
`onChanged` updating `_sliderPage` + the field text. Keep field+Go (`_submit → _jumpTo`).

**Tests:** rewrite TC-GOTO-SLIDER-001 to the new contract (drag updates field text + slider
value; NO jump on release; only Go navigates). TC-GOTO-SLIDER-002 (single-page hides slider)
and TC-GOTO-004 (field+Go works; out-of-range rejected) unchanged.

---

## BUG D (integrity) — a forward JUMP is counted as read AND shows no Save/Keep warning

### Part 1 — no dialog on a deliberate forward jump
`_updatePosition` arms `_bookmarkAdvancedByUser` ONLY when `!isJump && clamped > _seededBookmarkOffset`.
A forward jump (`goToPage`/`jumpToOffset`, `isJump:true`) never arms it → `exitNeedsDialog`
(`_bookmarkAdvancedByUser && bookmarkPage > confirmedPage`) is false → no dialog → default-Keep
commit happens silently.

**Owner-intended fix:** arm `_bookmarkAdvancedByUser` when `clamped > _seededBookmarkOffset` for a
jump too (a jump PAST the seeded restore position is a real user interaction). The seeded restore
jump lands at `clamped == _seededBookmarkOffset` → still does NOT arm (preserves AC-2E).

Change the guard from:
```dart
if (!isJump && clamped > _seededBookmarkOffset) _bookmarkAdvancedByUser = true;
```
to:
```dart
if (clamped > _seededBookmarkOffset) _bookmarkAdvancedByUser = true;
```
(A non-jump scroll above the seed AND a jump above the seed both arm; a restore-to-seed jump
`clamped == seed` does not. A scroll/jump below the seed does not.)

### Part 2 — confirmed leaps across a jump gap
`ReadingTracker.onPageChange`: after a forward jump to Z (`_pendingByScroll=false`, never confirms
Z), a subsequent **scroll** event to Z+δ sets `_pendingByScroll=true` and `_pendingOffset=Z+δ`.
On settle, the only gate is `pending > _confirmedOffset` — so it confirms Z+δ, leaping across the
entire skipped span from the old confirmed frontier. That counts the skipped pages as read.

**Contiguity invariant:** confirmed must only advance by contiguous reading from its OWN frontier
— a scroll landing must be **adjacent** to the existing confirmed frontier (within one page /
pageSize) to be eligible. A jump moves the frontier-of-reading away, so reading forward from a
far jump landing is NOT contiguous with confirmed and must not confirm across the gap.

**Fix (minimal, in the tracker):** track the previous event's offset (`_lastOffset`). A scroll
event is only *contiguity-eligible* to confirm if it is contiguous with the prior position —
i.e. it did not arrive via a discontinuous leap. Concretely: a scroll page is confirm-eligible
only when its offset is within `dwellFloor`-irrelevant **page contiguity** of either the current
confirmed frontier or the immediately-preceding scrolled position. Implement as: a scroll
confirms `pending` only if `pending <= _confirmedOffset + pageSize` (contiguous next-page) OR
`pending` was reached by a contiguous chain from confirmed. Simplest correct rule that passes all
existing tracker tests + the new gap test:

- Keep a `_pendingContiguous` bool: a scroll event is contiguous iff its offset is `<=`
  `max(_confirmedOffset, _lastSettledScrollOffset) + pageSize` (i.e. it advanced at most one page
  beyond the confirmed/contiguous frontier). A jump always breaks contiguity (the next scroll
  after a jump that lands far ahead is non-contiguous → not eligible until reading walks back into
  the confirmed+1 band).

Confirm this preserves: TC-R7-TRACK-001/002/003/004/005/006/007/008 + PROP + the cubit dwell-read
tests (which scroll in contiguous steps from 0, so each step is confirmed-eligible).

### Bookmark-jump path (Epic C)
`jumpToBookmark` / `jumpToHighlight` reuse `jumpToOffset` → same `isJump:true` path → the Part 1
fix arms the dialog identically for a forward bookmark/highlight jump past the seed.

---

## Tests to add (reproduce-first)

1. `reading_tracker_test.dart` — NEW: a forward jump then dwell at the landing does NOT confirm
   across the gap (confirmed stays at the pre-jump frontier).
2. `reader_cubit_test.dart` — NEW: read+confirm ~page 3, `goToPage(50)`, exit →
   `exitNeedsDialog` TRUE; Keep commits page 3 (not 50); confirmed did not leap.
3. `reader_cubit_test.dart` — NEW: a forward bookmark/highlight-style `jumpToOffset` past the seed
   arms the dialog too.
4. UPDATE TC-NAV-NODIALOG-003 case (2) in `reader_cubit_test.dart`: a forward jump PAST the seed
   now ARMS the dialog (was: asserts false). The seeded-restore-to-seed case stays silent
   (covered by AC-2E pop-scope tests + case (1)).
5. UPDATE TC-NAV-JUMP-001: it already commits page 0 on Keep; add/clarify that `exitNeedsDialog`
   is now true (a deliberate jump arms it) but Keep still commits confirmed 0.
6. UPDATE TC-GOTO-SLIDER-001 (settings panel) to the new no-release-jump contract.

## Hard gates that MUST stay green
reader_pop_scope_test (incl. AC-2E TC-NAV-NODIALOG-001/002 + R-P4 publish blocker),
reader_offset_mapping_test, ac_nf5_grep_test, reader_controls_dispatch_grep_test,
reader_exit_integration_test (AC-R11 re-read adds 0), reading_tracker_test (all existing).
