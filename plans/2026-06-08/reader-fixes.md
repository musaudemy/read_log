---
name: reader-fixes
status: done
created: 2026-06-08
parent: (none — post-ship bugfix epic over fb2-reader-feature)
---

# ReadLog — Reader bug-fixes + UX pass (pre-publish)

## Goal

Fix the functional bugs blocking publication of the FB2 reader and round out the
reading UX. **Top priority (the publish blocker): correct page navigation —
restoring/jumping to the right position and never silently overwriting progress
as "finished".** Then: opt-in text selection, page-break delimiters, a transient
page badge (replacing the progress line), jump-to-page, long-press quick actions
on book tiles, and a real in-app orientation override.

> **Priority order (refines the "listed order" delivery decision):** implement &
> independently verify **Task 2 (navigation/restore) FIRST** — it is the #1
> priority and the publish gate — then proceed in listed order (1, 3, 4, 5, 6, 7).

## Q&A (decisions taken 2026-06-08)

1. **Reliable positioning mechanism?** → **Add `scrollable_positioned_list`**
   (Google-maintained). Gives index-based `jumpTo`/`scrollTo` + an exact visible-
   item listener. Replaces the fragile estimated-`maxScrollExtent` + render-tree
   introspection. Needs the device p95-frame perf gate re-validated.
2. **Delivery?** → **One plan / one PR, listed order** — but navigation (Task 2)
   lands & is verified first (per the follow-up "navigation must be #1 priority").
3. **Long-press quick-actions set?** → **Reset progress · Mark as finished ·
   Delete · Edit details · Set/clear reminder.** Destructive actions confirmed.
4. **"Mark as finished" stats semantics?** → **Just flag finished** (set
   `finishedAt` + `currentPage=total`, `confirmed/bookmarkOffset=totalChars`) —
   do **NOT** credit the remaining pages to today's pages-read / streak / habits.
   Needs a small new repo method (no new clamp → AC-NF5 preserved).
5. **Orientation (new bug #7)?** → App-owned **Auto / Portrait / Landscape**
   override that *forces* rotation regardless of the OS auto-rotate setting and
   the phone's physical position. Replaces the bool "lock" with a 3-state enum.
6. **Text-selection mode (decided by architect; matches the user's own "back
   returns to normal reading" wording)?** → **Transient** opt-in mode entered
   from an overlay action; **back exits select mode** (not the reader). Not
   persisted.

## Root-cause notes (from reading the code)

- **Bug #2 has two compounding causes:**
  1. `_maybeRestoreBookmark` (`reader_page.dart`) jumps to
     `nodeIndex/(nodes.length-1) * maxScrollExtent`. On a lazy `ListView.builder`,
     `maxScrollExtent` is an **estimate** and node-index ratio ≠ pixel ratio →
     overshoot (often to the tail). Jumping deep into a lazy list also forces
     repeated build/measure passes → the **growing load jank** the user reports.
  2. That programmatic `jumpTo` fires `_onScroll` → `onScrollOffset(...)`, which
     feeds the tracker as a **contiguous scroll** (`isJump:false`). So the bad
     landing becomes a **confirm candidate**; on exit-settle it confirms, sets
     `finishedAt`, and `updateCurrentPage` overwrites `currentPage` with the last
     page. Each open/close creeps further → eventually "finished". **Matches the
     report exactly.**
- **Latent bug discovered:** `cubit.jumpToOffset()` (TOC tap) updates the page
  counter + tracker bookmark but **never moves the `ScrollController`** — the
  canvas does not actually scroll to the chapter. Fixed for free by Task 2's
  jump-request → `itemScrollController.scrollTo` wiring (shared with jump-to-page).
- **Bug #7:** `_applyOrientationLock` locks to the *current* orientation and "off"
  = follow device (`DeviceOrientation.values`). With OS auto-rotate off there is
  no path to landscape. Need explicit forced orientations.
- **Bug #1:** every text node is `SelectableText.rich`; its selection gesture
  recognizer competes with the canvas `GestureDetector.onTap` → "takes several
  taps to reveal controls".

## Acceptance Criteria

| ID | Criterion | Test (spec'd in Phase 4) |
|----|-----------|------|
| **AC-2A** | **(BLOCKER, P1)** Opening then closing a book repeatedly never advances confirmed progress on its own and never silently flips the book to "finished" / overwrites `currentPage`. | TC-NAV-CORRUPT-* |
| **AC-2B** | **(P1)** Programmatic positioning — bookmark restore, TOC jump, jump-to-page — moves the **bookmark only** (`isJump:true`) and can **never** advance confirmed progress. | TC-NAV-JUMP-* |
| **AC-2C** | **(P1)** Bookmark restore lands on the node containing the saved char offset, independent of font size / orientation, with **no growing load delay** across repeated opens. | TC-NAV-RESTORE-* |
| **AC-2D** | A TOC entry tap actually **scrolls** the canvas to that section. | TC-NAV-TOC-* |
| **AC-2E** | **(P1, new — review gap #1)** Opening a book and backing out **without scrolling** shows **no** Save/Keep dialog and commits nothing new — even when the persisted `bookmark > confirmed`. The dialog triggers **only** when the bookmark advanced *during this session*. | TC-NAV-NODIALOG-* |
| AC-1A | In normal reading mode body text is **not** selectable; a single tap anywhere reliably toggles the controls overlay (no missed taps). | TC-SELECT-TAP-* |
| AC-1B | A "Select text" overlay action enters an opt-in selection mode where text is selectable (copy works). | TC-SELECT-MODE-* |
| AC-1C | While in selection mode, system/gesture **back exits select mode** (returns to normal reading), not the reader; an affordance shows the mode is active. | TC-SELECT-BACK-* |
| AC-3 | A page-break delimiter (divider + "Page N" label) renders at each synthetic-page boundary as the reader scrolls. | TC-DELIM-* |
| AC-4A | The persistent progress bar/row is **removed** from the reader overlay. | TC-BADGE-* |
| AC-4B | A small page-number badge appears at the **top-left** whenever the position crosses a page boundary (forward **or** backward) and auto-hides shortly after. | TC-BADGE-* |
| AC-5 | The settings sheet has a **Go to page** control (bounded `1..totalPages`); submitting scrolls the canvas to that page as a **jump** (no confirmed-progress change). | TC-GOTO-* |
| AC-6A | Long-pressing a book tile opens a quick-actions menu: **Reset progress · Mark as finished · Delete · Edit details · Set/clear reminder**. Destructive actions are confirmed. | TC-TILE-MENU-* |
| AC-6B | **Mark as finished** moves the book to the Finished shelf (`finishedAt` set, `currentPage=total`) **without** adding remaining pages to today's total / streak / habits. | TC-MARKFIN-* |
| AC-6C | **Edit details** updates title / author / series and the library reflects it live. | TC-EDITMETA-* |
| **AC-6D** | **(new — review)** `markFinished` writes **no** `ReadingEntries` row; a finished-with-no-entries book derives the correct shelf and survives a backup export→import recompute. | TC-MARKFIN-NOENTRY-* |
| AC-7A | The reader offers an **Auto / Portrait / Landscape** orientation control; choosing Portrait/Landscape **forces** that orientation immediately, overriding the OS auto-rotate setting and the phone's physical position; Auto follows the device. | TC-ORIENT-* |
| AC-7B | Choosing **Landscape** rotates the reader to landscape even when system auto-rotate is **OFF**. (Device-verified.) | TC-ORIENT-DEVICE |
| **AC-7C** | **(new — review)** Existing per-book settings rows decode without corruption: legacy `orientationLock` tokens `'none'` **and** `'locked'` (the real sp-r1 tokens) → `auto`; unknown → `auto`. | TC-ORIENT-LEGACY-* |
| AC-NF1 | `fvm flutter analyze` 0 issues · `dart format` idempotent · all existing tests stay green. | CI |
| AC-NF2 | The AC-NF5 single-clamp / single-recompute grep tests still pass — `markFinished` adds **no** new `pagesReadForDay`/`recomputeBook` and no offset→page math outside `SyntheticPages`. | TC-R9-GREP-001/002 |
| AC-NF3 | **(hard gate)** Adding `scrollable_positioned_list` does **not** perturb the analyzer-7 / `test` / drift `pubspec.lock` lines — diff the lock before/after `pub get`; abort if those lines move. | Eng gate (lock diff) |
| AC-NF4 | **(device release gate, not a checkbox)** Device p95 frame < 16 ms holds with `ScrollablePositionedList` on the >5 MB fixture for BOTH a fresh open **and** a deep (~80%) bookmark restore. The headless surrogate `reader_lazy_build_test.dart` is updated to assert the lazy-build invariant on the **real** `ScrollablePositionedList`. | TC-R9-INT-001 (device) + TC-LAZY |

## Tasks

> **Agents:** all UI/logic → `flutter-developer`; tests → `flutter-tester`;
> the orientation/perf device check → `flutter-debugger` + `devops` (emulator).
> Design sign-off on new chrome (badge, delimiter, orientation control, tile
> menu) → `designer` **before** `flutter-developer` per the designer→frontend rule.

### Task 2 — Correct page navigation / restore (BLOCKER — implement & verify FIRST)
**Agent:** flutter-developer → flutter-tester
**Files:**
- `pubspec.yaml` — add `scrollable_positioned_list` (pin to the resolved version;
  document the pin-rationale comment like the other deps; confirm no analyzer/test
  /drift perturbation — AC-NF3).
- `lib/features/reader/presentation/pages/reader_page.dart` —
  - Replace `ListView.builder` + `ScrollController` + `_topVisibleNodeIndex` /
    `_findSliverList` render-tree introspection with `ScrollablePositionedList.builder`
    + `ItemScrollController` + `ItemPositionsListener`.
  - **Restore:** on first layout `itemScrollController.jumpTo(index: nodeIndexForOffset(bookmarkOffset))`
    AND call `cubit.jumpToOffset(bookmarkOffset)` (logical position as a **jump**).
    No pixel math; O(1)-ish jump (kills the lazy-list build jank → AC-2C).
  - **Position reporting:** derive the top visible item from
    `itemPositionsListener.itemPositions` → `nodes[index].charOffset` → report.
  - **Safety guard (core fix):** a `_programmaticJump` flag set around every
    `jumpTo`/`scrollTo`; while set, suppress scroll reporting (the landing is
    already recorded via `jumpToOffset`, `isJump`). Normal user scroll →
    `cubit.onScrollOffset(...)` (`isJump:false`). Guarantees programmatic
    positioning can never advance **confirmed** (AC-2A/2B).
  - Subscribe to a new cubit **jump-request stream** and perform the actual
    `itemScrollController.scrollTo(index:…)` for TOC (AC-2D) + jump-to-page (Task 5).
- `lib/features/reader/presentation/cubit/reader_cubit.dart` — add a broadcast
  `Stream<int> jumpRequests` (char offsets); have `jumpToOffset` (and Task 5's
  `goToPage`) emit on it. `jumpToOffset` already `isJump:true` (keep). No tracker
  change — `ReadingTracker` was already correct; the bug was the **caller**
  mislabeling restore as a scroll.
**Tests (flutter-tester):**
- TC-NAV-CORRUPT-001: open→restore→exit ×N never raises `confirmedOffset`/never
  sets `finishedAt` when the user didn't actually read forward (the regression).
- TC-NAV-JUMP-001: `jumpToOffset` / `goToPage` move bookmark, never confirmed,
  even after a long dwell + settle on the landing.
- TC-NAV-RESTORE-001: restore resolves the saved offset → correct node index.
- TC-NAV-TOC-001: a TOC tap emits a jump request (page scrolls).
**ACs:** AC-2A, AC-2B, AC-2C, AC-2D, AC-NF3, AC-NF4.

### Task 1 — Opt-in text selection (fix tap-to-reveal conflict)
**Agent:** flutter-developer → flutter-tester
**Files:**
- `lib/features/reader/presentation/widgets/reader_node_view.dart` — replace all
  `SelectableText.rich` with `Text.rich` (paragraph/heading/verse/footnote). In
  normal mode this frees the tap for the overlay.
- `lib/features/reader/presentation/cubit/reader_state.dart` — add transient
  `bool selectionMode` to `ReaderLoaded` (default false).
- `reader_cubit.dart` — `enterSelectionMode()` / `exitSelectionMode()`.
- `reader_page.dart` — when `selectionMode`: wrap the list in a `SelectionArea`
  (makes `Text` selectable), disable `onCanvasTap`, show a slim "Selecting text —
  Back to finish" bar; **PopScope intercepts back to exit select mode first**.
- `reader_controls_overlay.dart` — add a "Select text" action (top bar) →
  `cubit.enterSelectionMode()` + hide overlay.
**Tests:** TC-SELECT-TAP-001 (text not selectable + tap toggles overlay first
try), TC-SELECT-MODE-001 (SelectionArea present in mode), TC-SELECT-BACK-001
(back exits mode, not reader).
**ACs:** AC-1A, AC-1B, AC-1C.

### Task 3 — Page-break delimiters
**Agent:** designer (token/spec) → flutter-developer → flutter-tester
**Files:**
- `reader_node_view.dart` (or a new `reader_page_break.dart`) — a `ReaderPageBreak`
  widget: a thin `colors.readingDivider` rule + a subtle "Page N" label (tokens
  only).
- `reader_page.dart` item builder — prepend a `ReaderPageBreak` when a node starts
  a new synthetic page: `SyntheticPages.pageForOffset(nodes[i].charOffset) >
  pageForOffset(nodes[i-1].charOffset)`. Keeps the item index ↔ node mapping 1:1
  (so positioning math in Task 2 is unaffected). No new page math (reuses
  `SyntheticPages`).
**Tests:** TC-DELIM-001 (a boundary node renders a break; non-boundary doesn't).
**ACs:** AC-3.

### Task 4 — Transient page badge (replace the progress line)
**Agent:** designer (spec) → flutter-developer → flutter-tester
**Files:**
- `reader_controls_overlay.dart` — **remove** the "Row 1 — read-only progress"
  (`ProgressBar` + percent label, incl. `Key('reader_progress_label')`). Keep the
  action row.
- New `reader_page_badge.dart` — a top-left `AnimatedOpacity` badge showing
  `p.X / N`; appears on any `currentPage` change (forward/back), auto-hides after
  ~1.6 s. Lives in the canvas `Stack` (visible during normal reading, independent
  of the overlay). Driven by listening to `currentPage` in state (or `pageChanges`).
**Tests:** TC-BADGE-001 (no persistent progress bar; badge shows on page change,
both directions; hides after the timer — fake-async).
**ACs:** AC-4A, AC-4B.

### Task 5 — Jump to page (in settings)
**Agent:** flutter-developer → flutter-tester
**Files:**
- `reader_cubit.dart` — `goToPage(int zeroBasedPage)`: clamp `[0, totalPages-1]`,
  `offset = SyntheticPages.offsetForPage(page)`, then the **jump** path
  (`isJump`, emits a jump request → page scrolls). Reuses Task 2's wiring.
- `reading_settings_sheet.dart` — a "Go to page" row: current `p.X / N` label +
  a bounded numeric field (`1..totalPages`) + a Go button → `cubit.goToPage(n-1)`
  → close sheet. Validation rejects out-of-range.
**Tests:** TC-GOTO-001 (valid page → jump request + isJump, no confirmed change;
out-of-range rejected/clamped).
**ACs:** AC-5.

### Task 6 — Long-press quick actions on book tiles
**Agent:** designer (menu spec) → flutter-developer → flutter-tester
**Files:**
- `lib/features/books/domain/book_repository.dart` (+ `data/book_repository_impl.dart`)
  - `Future<Result<void>> markFinished(int bookId)` — **one txn**: set
    `currentPage=totalPages`, `finishedAt = now` (if null), `confirmedOffset =
    bookmarkOffset = totalChars`. **No** reading-entry write (AC-6B / decision 4).
  - `Future<Result<void>> updateMetadata(int bookId, {String? title, String?
    author, String? seriesName, String? seriesIndex})` — title/author/series edit.
  - Update `test/helpers/mocks.dart` for the two new interface methods.
- `lib/features/backup/data/backup_service.dart` — **`markFinished` round-trip contract
  (verified during planning; AC-6D).** `_recomputeDerivedProgress` calls
  `ProgressEngine.recomputeBook`, which for an **empty** `orderedEndPages` returns
  `currentPage = startPage`, `finished = false` → it would **un-finish** a
  zero-entry `markFinished` book on restore. Fix: when a book has **no** reading
  entries, **skip the recompute UPDATE** and preserve the snapshot's restored
  `current_page` / `finished_at` (there is nothing to recompute from). Reset books
  (also zero-entry, but `currentPage=startPage`/`finishedAt=null` in the snapshot)
  are **unaffected** — preserving yields the identical values. Books **with**
  entries recompute exactly as today (the "never trust derived values" rule holds).
- `lib/features/books/presentation/cubit/bookshelf_cubit.dart` — `resetProgress(id)`
  (→ `resetReadingProgress`), `markFinished(id)`, `updateMetadata(...)`;
  `deleteBook` exists. (Injected clock for `markFinished`'s `now` via the repo —
  the repo already owns `now` like `updateCurrentPage`.)
- `book_cover_card.dart` / `bookshelf_page.dart` — `onLongPress` on the card →
  a quick-actions bottom sheet (`ListTile`s): Reset progress (confirmDestructive),
  Mark as finished, Edit details (→ a metadata edit sheet, generalize
  `missing_metadata_sheet.dart` into an editable `book_metadata_sheet.dart` or a
  new sheet), Set/clear reminder (reuse `BookReminderCubit` + `reminder_field.dart`
  in a sheet), Delete (confirmDestructive).
**Tests:** TC-TILE-MENU-001 (long-press shows the 5 actions), TC-MARKFIN-001
(finished set; today's total **unchanged**; no `ReadingEntries` row; idempotent —
repo/cubit test), TC-MARKFIN-NOENTRY-001 (backup export→import keeps a
finished-no-entries book finished — update `test/features/backup/data/backup_service_v3_test.dart`),
TC-EDITMETA-001 (metadata persists + shelf reflects), reset/delete confirm flows.
**ACs:** AC-6A, AC-6B, AC-6C, AC-6D.

### Task 7 — In-app forced orientation (Auto / Portrait / Landscape)
**Agent:** flutter-developer → flutter-tester (+ flutter-debugger device check)
**Files:**
- `lib/features/reader/domain/reader_settings.dart` — replace `bool orientationLock`
  with `enum ReaderOrientation { auto, portrait, landscape }` (+ copyWith/props).
- `reader_settings_codec.dart` (**in `domain/`**, not `data/`) / `reader_settings_store_impl.dart`
  — serialize the enum to the existing `orientationLock TEXT` column (**no schema
  bump** — column is already TEXT). New forward tokens: `'auto'` / `'portrait'` /
  `'landscape'`. **Legacy decode (corrected from review):** the real sp-r1 stored
  tokens are `'none'` and `'locked'` — map **both** (and any unknown) → `auto`
  (old "lock to current" has no faithful enum equivalent). Encode never emits the
  legacy tokens again.
- `reader_page.dart` — `_applyOrientation(ReaderOrientation)`:
  `auto → DeviceOrientation.values`; `portrait → [portraitUp, portraitDown]`;
  `landscape → [landscapeLeft, landscapeRight]`. This **forces** rotation via
  `SystemChrome.setPreferredOrientations` regardless of OS auto-rotate. `dispose`
  still resets to `DeviceOrientation.values` (don't strand the rest of the app).
- `reader_cubit.dart` — `setOrientation(ReaderOrientation)` (persist per book) +
  a `cycleOrientation()` for the overlay button.
- `reader_controls_overlay.dart` — the lock IconButton → cycles auto→portrait→
  landscape (icon reflects state).
- `reading_settings_sheet.dart` — replace the "Lock orientation" switch with a
  3-way `SegmentedButton<ReaderOrientation>` (Auto / Portrait / Landscape).
**Tests:** TC-ORIENT-001 (cubit `setOrientation` persists; page applies the right
`setPreferredOrientations` list per value — verify via a `SystemChrome` channel
mock); TC-ORIENT-DEVICE (manual/emulator: landscape forces with auto-rotate off).
**ACs:** AC-7A, AC-7B.

## Inter-module impact
- **No schema/migration change** (orientation reuses the existing TEXT column;
  `markFinished`/`updateMetadata` touch existing columns). Schema stays v3.
- **Backup:** the snapshot itself is unchanged (generic; reminders stay denylisted —
  confirm TC-R8-SNAP-004 green), but **import gains one targeted fix** — preserve
  `current_page`/`finished_at` for a zero-entry book so a `markFinished` book
  survives restore (see Task 6 / AC-6D). This is the only backup-code change.
- **Core math untouched** — `ProgressEngine`, `SyntheticPages`, `ReadingTracker`
  unchanged; the navigation fix is purely in the **caller** (cubit/page). AC-NF5
  holds (Task 6's `markFinished` adds no clamp/recompute).
- **Existing tests to update** (not delete) — explicit casualty list from review
  (budget real effort; the first is a *rewrite*, the AC-2C proof):
  - `test/features/reader/presentation/reader_offset_mapping_test.dart` — **rewrite**
    for the `ScrollablePositionedList` mechanism (drives the real `ReaderScreen`,
    asserts reported offset via the now-replaced render-tree introspection).
  - `test/features/reader/presentation/reader_lazy_build_test.dart` — point at the
    **real** `ScrollablePositionedList` (today it builds a raw `ListView.builder`,
    so it won't catch a regression) → TC-LAZY / AC-NF4.
  - `test/features/reader/presentation/widgets/reader_controls_overlay_test.dart` —
    drop `reader_progress_label`; update `reader_action_orientation` (bool → 3-state).
  - `test/features/reader/presentation/widgets/reader_node_widgets_test.dart` —
    `SelectableText` → `Text.rich` + select-mode.
  - `test/features/reader/data/reader_settings_store_test.dart` — `orientationLock`
    bool round-trip → 3-value enum + the legacy-token decode case (AC-7C).
  - `test/e2e/fb2_golden_flow_test.dart` — the step touching progress chrome.
  - `integration_test/reader_test.dart` — the fling-scroll gate, reflect the SPL swap.
  - `test/helpers/mocks.dart` — `MockBookRepository` gets `markFinished`/`updateMetadata`
    (+ per-test `when(...)` wiring at call sites).

## CEO Review

**Verdict: GO WITH CHANGES** (founder-mode, mode = HOLD SCOPE — make the blocker
bulletproof and ship; don't gold-plate). Agent `abb58addb2e83a487`. Every
root-cause claim was validated against source. Top must-address (folded into
Resolution below):
1. **De-risk the perf assumption FIRST** — swap in `ScrollablePositionedList`, run
   the device AC-PERF gate with **two** fixtures (fresh-open + a deep ~80% bookmark)
   *before* stacking Tasks 1/3–7. Hard gate, not a checkbox (R1/R2).
2. **Close the bare-open Save/Keep misfire** — `exitNeedsDialog` fires on open→back
   with no reading (tracker seeded `bookmark>confirmed`). Part of the very
   "enter/close several times" symptom. → **AC-2E**.
3. **Get the legacy orientation token mapping right** — real tokens are
   `'none'`/`'locked'`, not `"true"/"false"`. → **AC-7C**.
4. **Strengthen blocker proof** — regression tests via **system-back** AND
   **background** exits; a debug tripwire in `commitOnExit` when the page leaps with
   no confirmed scroll; select-mode test asserts **copy actually works**.
5. **Make casualties + a cut line explicit** — list `fb2_golden_flow` + device test;
   pre-agree Task 6 splits to a fast-follow PR **only if** the perf check forces
   navigation rework (contingency; owner chose one-PR — see Sequencing).

Over/under-scope: Task 6 is the value/effort outlier (lowest-priority item, biggest
build) → the natural cut line under pressure. Everything else correctly scoped.

## Eng Review

**Verdict: GO WITH CHANGES.** Agent `ab17d0e03939b8ff0`. The blocker root-cause
chain was confirmed link-by-link in source (restore overshoot → `_onScroll` →
`onScrollOffset(isJump:false)` → `_tracker` confirms on settle → `finishedAt` +
`currentPage=total`), and the latent **TOC-doesn't-scroll** bug confirmed. The fix
direction is architecturally aligned (jump moves bookmark only — ADR-4). `markFinished`
preserves AC-NF5 (literal column writes, no clamp/recompute — like `resetReadingProgress`).
`setPreferredOrientations([landscape])` **does** override OS auto-rotate-off (the
plan's claim is correct). Top must-fix (folded into Resolution below):
1. **AC-NF3 hard gate** — diff `pubspec.lock` analyzer/test/drift lines.
2. **Specify the "top visible item" rule** for `ItemPositionsListener` — the item
   straddling the top edge (`min itemLeadingEdge among ≤ 0`), **not** `positions.first`
   (the set is unordered); test a partially-scrolled-off top item.
3. **Rewrite `reader_offset_mapping_test.dart`** (the AC-2C proof, coupled to the
   removed introspection).
4. **`markFinished`** mirrors `resetReadingProgress` exactly — one txn, book-existence
   guard, `finishedAt ?? now` idempotency, **no** entry write; add idempotency +
   no-stats-bump + no-entry tests.
5. **Selection-mode back must branch inside the existing `PopScope`/`_onPopInvoked`**
   without breaking the C-2 commit-on-system-back guard; test the two-step back
   (exit mode → second back commits+pops).
6. **AC-NF4 = device release gate**; update `reader_lazy_build_test.dart` to the real
   SPL widget so the headless surrogate stays honest.
7. **Orientation back-compat** — include `'locked'` in the →`auto` mapping; codec
   round-trip test → enum + legacy-decode case.

Also: close the new `jumpRequests` stream in `ReaderCubit.close()` (+ cancel the
page subscription in `dispose`); set `_programmaticJump` **before** `jumpTo` and
clear it **after the first `itemPositions` settle** (not a timer) to cover the
restore-then-immediate-exit race; badge driver should be `pageChanges` (carries
direction + `isJump`, fires on jumps too).

## Review Resolution (hardening — APPLY during implementation)

No conflicts between the two reviews; both GO-WITH-CHANGES. The following are now
**part of the plan** (the implementer must satisfy them; tests in Phase 4):

- **[R-A → Task 2] Top-visible-item rule.** Report the item **straddling the
  viewport top**: among `itemPositions` with `itemLeadingEdge <= 0`, pick the one
  with the **greatest** `itemLeadingEdge` (closest to the top); if none, the item
  with the **smallest** `itemLeadingEdge ≥ 0`. Never `positions.first`. Map →
  `nodes[index].charOffset`. Test a partially-scrolled-off top item.
- **[R-B → Task 2] `_programmaticJump` ordering + lifecycle.** Set the flag
  **before** any `jumpTo`/`scrollTo`; clear it **after the first `itemPositions`
  callback settles** post-jump (not a fixed timer). The landing is recorded once via
  `cubit.jumpToOffset` (`isJump`). Close `jumpRequests` in `ReaderCubit.close()`;
  cancel the page's subscription in `dispose`.
- **[R-C → Task 2] Bare-open dialog guard (AC-2E).** Track a session "bookmark
  advanced by user action" flag (set only on a **non-jump** scroll that raises the
  bookmark above the seeded value). `exitNeedsDialog` requires it **and**
  `bookmarkPage > confirmedPage`. Open→back with no scroll ⇒ no dialog, no commit.
- **[R-D → Task 2] Blocker proof.** TC-NAV-CORRUPT must exercise **system-back**
  and **background** (`AppLifecycleState.paused`) exits, multi-rebuild + dwell, ×N
  opens. Add a cheap `assert`/`debugPrint` tripwire in `commitOnExit` when the
  committed page exceeds prior `currentPage` with no confirmed advance this session.
- **[R-E → Task 1] Select-mode back.** Branch inside the existing
  `_onPopInvoked`/`PopScope`: if `selectionMode` → `exitSelectionMode()` and return
  (do **not** commit/pop); else the existing settle→(dialog)→commit→pop. Test the
  two-step back. TC-SELECT-MODE asserts **copy works** (not just `SelectionArea`
  present).
- **[R-F → Task 3] 1:1 invariant.** The page-break renders **inside** the node's
  item (prepended), never as a separate list item — assert `itemCount == nodes.length`
  so Task 2's `nodes[index]` addressing holds. Add a code comment stating the invariant.
- **[R-G → Task 6] `markFinished` shape.** Mirror `resetReadingProgress`: one
  `db.transaction`, book-existence guard, `finishedAt ?? now` idempotency, set
  `currentPage=totalPages` + `confirmed=bookmark=totalChars`, **no** `ReadingEntries`
  write. Tests: idempotent 2nd call; **no entry row**; today's total/streak/habits
  unchanged; backup export→import recompute + shelf rule correct for a
  finished-no-entries book (AC-6D).
- **[R-H → gates] AC-NF3 lock diff + AC-NF4 device gate** as restated in the AC table.

## Sequencing & gates (owner decision: one plan / one PR, navigation first)

1. **Gate 0 (de-risk):** add `scrollable_positioned_list`, `pub get`, **diff
   `pubspec.lock`** (AC-NF3). If analyzer/test/drift move → STOP, report.
2. **Land Task 2 first** as the opening commits; run the **device** AC-PERF gate
   (fresh-open + deep-bookmark) and a manual "open/close ×10, no creep-to-finished"
   check **before** stacking Tasks 1/3/4/5/6/7. Same PR, but ordered commits so #2
   is provably green first.
3. Then implement in listed order: 1 → 3 → 4 → 5 → 6 → 7.
4. **Contingency (reviewer ask, relayed once):** if the device perf check forces a
   navigation redesign, **Task 6** is the pre-agreed split to a fast-follow PR so the
   publish blocker doesn't wait on the metadata-edit sheet. Default remains one PR.
5. **Release gate:** AC-NF4 device run is a **publish blocker** (like the original
   AC-PERF deferral) — flutter-debugger + devops on an emulator.

## Implementation Result (2026-06-09)

**All 7 tasks implemented; pre-landing review = SHIP.** Delivered in this order:
Task 2 (blocker) → verified on a device APK by the owner → Tasks 6, 1, 3, 4, 5, 7.

| Gate | Result |
|------|--------|
| `fvm flutter analyze` | **0 issues** (independently re-run) |
| `fvm flutter test` (headless) | **780 passed, 0 failed** (709 baseline + 71 new; independently re-run) |
| `fvm dart format` | idempotent |
| AC-NF3 lock-diff | only `scrollable_positioned_list 0.3.8` added; analyzer-7 / test / drift pins **unchanged** |
| AC-NF5 grep guards | still green (markFinished/badge/backup add no clamp/recompute/offset-math) |
| Pre-landing review | **SHIP** — 0 blocker / 0 high / 0 must-fix (agent `a4905395216c203a6`); only finding was 2 stale `ListView.builder` doc comments, now fixed |

**Implementation agents:** Task 2 cubit `a27f0d8d6252ade3b` (interrupted; cubit half persisted) + completion `aa05f602d605acce1`; Task 6 `a1952018b69649269`; Round A (1/3/4) `a800638e4f672a4ee`; Round B (5/7) `a7f008dc68d865960`.

**Device-only gates still owed before publish (CI has no emulator — same deferral class as the original AC-PERF):**
- **AC-NF4** — `fvm flutter test integration_test` (p95 frame < 16 ms on the >5 MB fixture, fresh-open + deep ~80% bookmark). Headless surrogate `reader_lazy_build_test.dart` (TC-LAZY) is green.
- **AC-7B** — confirm Landscape forces rotation with system auto-rotate OFF (owner device check).

Not committed yet (awaiting owner's on-device sign-off). Schema stays v3; backup stays v3 (import gained the zero-entry preserve fix only).

## Test Specs
**Done** — `plans/2026-06-08/test-specs.md` (69 TC contracts; agent `a94826d7f73dcccf0`).
Every AC (AC-2A…AC-7C, AC-NF1…NF4) + every hardening item (R-A…R-H) is mapped to a
test with file path, type, fixtures/mocks, and Arrange→Act→Assert. Includes the
explicit "Existing tests to update" casualty table and the non-test "Gates"
(AC-NF3 lock-diff procedure, AC-NF4 device run). The AC-6D backup round-trip risk
it flagged is now resolved as a planned contract (Task 6 / backup_service.dart).
