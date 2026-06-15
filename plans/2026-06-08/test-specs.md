# Test Specs — Reader bug-fixes + UX pass (`reader-fixes.md`)

> **Mode:** Test-first / contract specs. These are the acceptance contracts the
> `flutter-developer` implements **to**, and the `flutter-tester` realises. They
> define behaviour, not implementation. Tests come first; code second.
>
> **Plan:** `plans/2026-06-08/reader-fixes.md` (AC-2A…AC-7C, AC-NF1…NF4 +
> Review Resolution items R-A…R-H).
> **Toolchain:** `fvm flutter test` (headless), `fvm flutter test
> integration_test` (device). Tests mirror `lib/` under `test/`.

---

## 0. Conventions every TC below inherits (read once)

These match the existing reader suite — follow them verbatim so the new tests
drop into the established harness.

- **Mocks** (`test/helpers/mocks.dart`): `MockReaderRepository`,
  `MockReaderSettingsStore`, `MockBookRepository` (mocktail). Call
  `setUpAll(registerCommonFallbacks)` once. **`registerCommonFallbacks` must be
  extended** for the new `ReaderOrientation` enum if it is ever passed via
  `any()` (see §7) — but the per-book settings path passes a concrete
  `ReaderSettings`, already a registered fallback, so likely no change.
- **Fake clock** — the mutable `_Now` helper (`call()` returns now, `advance(d)`
  moves it) is copied at the bottom of cubit/widget files (see
  `reader_cubit_test.dart`). The reader's dwell is the clock-time *between*
  synthetic page events; `kReadingDwellFloor` = 1500 ms, so `t = 1600` confirms,
  `300` is a peek.
- **Fake parse runner** — never spawn a real isolate headlessly. Use
  `parseRunner: (b, {required timeout}) async => document` (inline) or the
  `okRunner` delayed variant when the Loading→Loaded transition must be
  observable. `compute()` hangs under FakeAsync.
- **Driving the real `ReaderScreen`** in a `testWidgets` — push it as a real
  `MaterialPageRoute` (see `reader_pop_scope_test.dart::pumpReaderRoute`) so
  `PopScope`/system-back behave as in production. Drive a **real** system back
  via `tester.binding.handlePopRoute()` (NOT a direct `_onBack`/cubit call).
- **Background exit** — `tester.binding.handleAppLifecycleStateChanged(
  AppLifecycleState.paused)` (or, in a pure cubit test,
  `cubit.notifyExit(from: ReaderExitTrigger.background)`).
- **Real DB** for repo specs — `newTestDatabase()` (`db_harness.dart`) +
  `BookRepositoryImpl(db, db.bookDao, db.readingEntryDao,
  const NoopReminderScheduler(), tempBookFileStore())`. A `BookDao` decorator
  that throws on `updateById` (same DB ⇒ same txn) proves atomic rollback — see
  `_ThrowingOnBookUpdateDao` in `book_repository_reset_test.dart`.
- **Fixtures** (`test/helpers/fb2_fixtures.dart`): `fb2WarAndPeace()` (multi-
  section + TOC + cover, ~`totalChars` derived), `fb2MultiPage(pages:, sections:)`
  (sized multi-page, the navigation workhorse), `fb2Large(approxMb:)` /
  `fb2ImageHeavyLarge(images:)` (device perf fixtures, generated in-test).
- **Realistic data** — keep the existing book identities (`War and Peace` /
  `Leo Tolstoy`, `The Long Night` / `Ada Lovelace`, `The Metamorphosis`).
- **`SystemChrome` capture** (§7) — there is **no** existing helper; the new
  pattern is specified inline in TC-ORIENT-002.

**Key invariant the whole plan rests on (do not violate in any test):**
`itemCount == nodes.length` for the reader list (R-F). Every position assertion
uses `nodes[index].charOffset` as the content anchor.

---

## Summary tables

### New / rewritten test files

| Test File | Type | Covers | New TCs |
|---|---|---|---|
| `test/features/reader/presentation/reader_offset_mapping_test.dart` | widget | AC-2A,2B,2C,2E + R-A/B/C/D | **REWRITE** — 9 |
| `test/features/reader/presentation/reader_pop_scope_test.dart` | widget | AC-2A,2E,1C + R-C/D/E | extend — 5 |
| `test/features/reader/presentation/cubit/reader_cubit_test.dart` | bloc | AC-2B,2D,5,7A,7C | extend — 8 |
| `test/features/reader/presentation/reader_lazy_build_test.dart` | widget | AC-NF4 | **REWRITE** — 2 |
| `test/features/reader/presentation/reader_jump_request_test.dart` *(new)* | widget | AC-2D,2C,5 + R-A/B | 5 |
| `test/features/reader/presentation/widgets/reader_node_widgets_test.dart` | widget | AC-1A,1B | edit + 3 |
| `test/features/reader/presentation/reader_selection_mode_test.dart` *(new)* | widget | AC-1A,1B,1C + R-E | 5 |
| `test/features/reader/presentation/widgets/reader_page_break_test.dart` *(new)* | widget | AC-3 + R-F | 4 |
| `test/features/reader/presentation/widgets/reader_page_badge_test.dart` *(new)* | widget | AC-4A,4B | 4 |
| `test/features/reader/presentation/widgets/reader_controls_overlay_test.dart` | widget | AC-4A,7A | edit — 3 |
| `test/features/reader/presentation/widgets/reading_settings_sheet_test.dart` *(new/extend)* | widget | AC-5,7A | 4 |
| `test/features/reader/data/reader_settings_store_test.dart` | unit+db | AC-7A,7C | edit — 3 |
| `test/features/reader/presentation/reader_orientation_test.dart` *(new)* | widget | AC-7A | 3 |
| `test/features/books/data/book_repository_mark_finished_test.dart` *(new)* | db | AC-6B,6D + R-G | 6 |
| `test/features/books/data/book_repository_update_metadata_test.dart` *(new)* | db | AC-6C | 4 |
| `test/features/books/presentation/cubit/bookshelf_cubit_test.dart` | bloc | AC-6A,6B,6C | edit — 4 |
| `test/features/books/presentation/widgets/book_quick_actions_test.dart` *(new)* | widget | AC-6A,6B,6C | 6 |
| `test/features/books/data/book_mark_finished_backup_test.dart` *(new)* | db+backup | AC-6D | 1 |
| `integration_test/reader_test.dart` | device | AC-NF4,7B | edit — 1 (+TC-ORIENT-DEVICE) |
| `test/helpers/mocks.dart` | — | (support) | add 2 stub methods |

### AC → TC coverage matrix (every AC mapped)

| AC | TCs |
|----|-----|
| AC-2A | TC-NAV-CORRUPT-001/002/003 |
| AC-2B | TC-NAV-JUMP-001/002/003 |
| AC-2C | TC-NAV-RESTORE-001/002/003, TC-LAZY (no-jank surrogate) |
| AC-2D | TC-NAV-TOC-001/002 |
| AC-2E | TC-NAV-NODIALOG-001/002/003 |
| AC-1A | TC-SELECT-TAP-001/002 |
| AC-1B | TC-SELECT-MODE-001/002 |
| AC-1C | TC-SELECT-BACK-001/002 |
| AC-3 | TC-DELIM-001/002/003/004 |
| AC-4A | TC-BADGE-001 (+ overlay edit TC-OVL-PROG-REMOVED) |
| AC-4B | TC-BADGE-002/003/004 |
| AC-5 | TC-GOTO-001/002/003/004 |
| AC-6A | TC-TILE-MENU-001/002 |
| AC-6B | TC-MARKFIN-001/002/003 + TC-MARKFIN-CUBIT-001 |
| AC-6C | TC-EDITMETA-001/002/003 + TC-EDITMETA-CUBIT-001 |
| AC-6D | TC-MARKFIN-NOENTRY-001/002 + TC-MARKFIN-BACKUP-001 |
| AC-7A | TC-ORIENT-001/002/003 + TC-ORIENT-CUBIT-001 + TC-ORIENT-SHEET-001 |
| AC-7B | TC-ORIENT-DEVICE (device) |
| AC-7C | TC-ORIENT-LEGACY-001/002 |
| AC-NF1 | Gate G-1 (analyze/format) |
| AC-NF2 | TC-R9-GREP-001/002 (existing, must stay green) + TC-MARKFIN-GREP |
| AC-NF3 | Gate G-2 (pubspec.lock diff) |
| AC-NF4 | TC-R9-INT-001 (device, two fixtures) + TC-LAZY |

---

# Task 2 — Correct page navigation / restore (BLOCKER)

> Files under test: `reader_page.dart` (now `ScrollablePositionedList` +
> `ItemScrollController`/`ItemPositionsListener` + `_programmaticJump` guard +
> jump-request subscription), `reader_cubit.dart` (new broadcast
> `Stream<int> jumpRequests`).
>
> **Contracts the implementer must satisfy (named here so tests can assert them):**
> - `ReaderCubit.jumpRequests` — a **broadcast** `Stream<int>` of char offsets;
>   `jumpToOffset(offset)` and `goToPage(page)` both emit on it; closed in
>   `ReaderCubit.close()`.
> - `jumpToOffset` keeps `isJump: true` (bookmark-only — unchanged).
> - The page reports the **top-straddling** item's `nodes[index].charOffset` via
>   `onScrollOffset` (R-A rule below), and **suppresses** that report while
>   `_programmaticJump` is set (R-B).
> - `itemCount == nodes.length` (R-F) — addressing stays 1:1.

## TC-NAV-CORRUPT-001 — open→restore→exit ×N never advances confirmed (back path)

- **Proves:** AC-2A · R-D
- **File:** `reader_offset_mapping_test.dart` (rewrite)
- **Type:** widget
- **Fixtures/mocks:** `MockReaderRepository`/`MockReaderSettingsStore`/
  `MockBookRepository`; inline `parseRunner` over `Fb2Parser.parseString(
  fb2MultiPage(pages: 40, sections: 6))`; mutable `_Now`. `ReaderBook` seeded
  with `bookmarkOffset` deep in the book (e.g. char `45000`, ~page 30) and
  `confirmedOffset: 0` (the regression seed: persisted bookmark ≫ confirmed).
- **Arrange:** push the real `ReaderScreen` route (`pumpReaderRoute`). Stub
  `updateCurrentPage(any, any, now)` → `Result.success(0)` and capture its args.
- **Act:** loop **3 times**: `pumpAndSettle` (restore fires on first layout) →
  `tester.binding.handlePopRoute()` (system back) → `pumpAndSettle` → re-push the
  route. **Never** call `onScrollOffset` (no user reading); advance the clock a
  few seconds between opens.
- **Assert:**
  - Every captured `updateCurrentPage` call has `newPage == 0`
    (`SyntheticPages.pageForOffset(0)`), i.e. confirmed never rose.
    *(If the cubit skips the commit entirely when confirmed==0 and bookmark
    didn't advance this session — the R-C path — assert `verifyNever(()=>
    bookRepo.updateCurrentPage(...))` instead. Either outcome is acceptable; the
    contract is "confirmed/finished never advances on a bare open." The
    implementer must pick one and the test asserts that one.)*
  - No call ever sets a page `>= totalPages` ⇒ `finishedAt` can never be set.
  - **Tripwire (R-D):** if the implementer added the debug `assert`/`debugPrint`
    in `commitOnExit` for "committed page exceeds prior currentPage with no
    confirmed advance," the test must run in debug (asserts on) and **not** trip.

## TC-NAV-CORRUPT-002 — same, via Android system-back AND background, with dwell

- **Proves:** AC-2A · R-D (the two non-overlay exit paths)
- **File:** `reader_offset_mapping_test.dart`
- **Type:** widget
- **Arrange:** as 001, but seed `bookmarkOffset` at page 30 and `confirmedOffset`
  at page 5 (char `7500`) — a realistic resume where confirmed < bookmark.
- **Act:** ×N=3 cycles, alternating exit mechanism: (a) `handlePopRoute()`,
  (b) `handleAppLifecycleStateChanged(AppLifecycleState.paused)`. In each cycle,
  **before** exiting, perform a multi-rebuild + dwell that does NOT scroll past
  confirmed: e.g. `onScrollOffset(restoredOffset)` then `now.advance(1600ms)`
  (dwell on the restored position — must not raise confirmed because the
  restored landing was a jump, not a contiguous read above the seed).
- **Assert:** captured `updateCurrentPage` page is always `<= 5`
  (`confirmedPage` for the seed) and never `>= totalPages`. `finishedAt` never
  set. The book stays on the Reading shelf conceptually (confirmed unchanged).

## TC-NAV-CORRUPT-003 — a genuine forward read DOES advance confirmed (control)

- **Proves:** AC-2A (the guard isn't over-broad — real reading still counts)
- **File:** `reader_offset_mapping_test.dart`
- **Type:** widget
- **Arrange:** seed `bookmarkOffset: 0`, `confirmedOffset: 0`.
- **Act:** `pumpAndSettle`; dwell-read forward: `onScrollOffset(4500)` →
  `now.advance(1600ms)`; `handlePopRoute()`.
- **Assert:** `updateCurrentPage(7, 3, now)` called once (page 3 == confirmed for
  char 4500). Confirms the suppression guard only suppresses **programmatic**
  jumps, never real scroll reporting.

## TC-NAV-JUMP-001 — `jumpToOffset` / `goToPage` move bookmark, never confirmed (after long dwell)

- **Proves:** AC-2B
- **File:** `reader_cubit_test.dart` (extend the existing exit group)
- **Type:** bloc (pure cubit; no widget)
- **Fixtures/mocks:** existing `build()` helper + `_Now`.
- **Arrange:** `cubit.open(7)` (War & Peace, totalChars 90000 → 60 pages).
- **Act:** `cubit.jumpToOffset(60000)` (page 40); `now.advance(5s)` (long dwell);
  `cubit.goToPage(50)` if `goToPage` exists, else a second `jumpToOffset`;
  `now.advance(5s)`; `cubit.prepareExit()`.
- **Assert:** `cubit.confirmedOffset == 0` (no jump ever confirmed, even with a
  5 s dwell — a jump landing is navigation); `cubit.bookmarkOffset == 60000` or
  the last jumped offset; `cubit.confirmedPage == 0`. `commitOnExit(save:false)`
  ⇒ `updateCurrentPage(7, 0, now)`.

## TC-NAV-JUMP-002 — `jumpRequests` emits on jump; closed on `close()`

- **Proves:** AC-2B · R-B (stream lifecycle)
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `cubit.open(7)`; subscribe `final seen=<int>[]; final sub =
  cubit.jumpRequests.listen(seen.add);`
- **Act:** `cubit.jumpToOffset(9000)`; `cubit.jumpToToc(toc.last)`;
  `await Future.delayed(Duration.zero)`.
- **Assert:** `seen` contains `9000` then `toc.last.charOffset` in order. It is a
  **broadcast** stream (a second `listen` succeeds — assert no
  "Stream already listened" throw). After `await cubit.close()`, the stream is
  done: `expect(cubit.jumpRequests, emitsDone)` is **not** required (already
  closed); instead assert `close()` completes without error and no late event is
  delivered.

## TC-NAV-JUMP-003 — a programmatic restore is reported once as a JUMP (not a scroll)

- **Proves:** AC-2B · R-B (`_programmaticJump` suppression)
- **File:** `reader_offset_mapping_test.dart`
- **Type:** widget
- **Arrange:** seed `bookmarkOffset` at char `30000` (page 20). Spy on the cubit
  via a real `ReaderCubit` (mock repos) whose `pageChanges` the test records.
- **Act:** push route; `pumpAndSettle` (restore happens). Record all
  `ReaderPageChange`s emitted during restore.
- **Assert:** the restore produced **exactly one** logical position change for
  the restored offset, with `isJump == true` (it came through `jumpToOffset`),
  and **no** `isJump:false` page-change reporting the restored offset (the
  `_programmaticJump` flag suppressed the `ScrollablePositionedList`'s settle
  callback). `saveConfirmedOffset` was not driven upward by the restore.

## TC-NAV-RESTORE-001 — saved offset resolves to the correct node index

- **Proves:** AC-2C
- **File:** `reader_offset_mapping_test.dart`
- **Type:** widget
- **Fixtures/mocks:** `fb2MultiPage(pages: 12, sections: 4)`; capture the
  `ItemScrollController.jumpTo(index:)` target — the cleanest way is to assert
  the **reported** offset post-restore: after `pumpAndSettle`, the first real
  `onScrollOffset` (driven by the position listener) must report the
  `charOffset` of the node containing the bookmark.
- **Arrange:** seed `bookmarkOffset` = the `charOffset` of a known mid-document
  heading (resolve it: `final target = document.nodes.firstWhere((n) => n is
  Fb2Heading && n.text.trim()=='Chapter 3'); bookmarkOffset = target.charOffset`).
- **Act:** push route; `pumpAndSettle`.
- **Assert:** the node containing `bookmarkOffset` is the one whose `charOffset`
  is the largest `<= bookmarkOffset` (the `_nodeIndexForOffset` contract). The
  visible top item (via `find` on the heading text, or the reported offset) maps
  to that node. Concretely: `find.text('Chapter 3')` is in the viewport, and the
  cubit's `currentCharOffset == target.charOffset` after the position settles.

## TC-NAV-RESTORE-002 — restore is font/orientation-independent (no pixel math)

- **Proves:** AC-2C (content-anchored; the old pixel-ratio bug)
- **File:** `reader_offset_mapping_test.dart`
- **Type:** widget
- **Arrange:** same target heading as 001, `bookmarkOffset = target.charOffset`.
- **Act:** restore once at `fontSizeStep: xs`, record the post-restore reported
  offset; tear down; restore again at `fontSizeStep: xxl`, record again.
- **Assert:** both runs report `target.charOffset` (identical) — independent of
  the font scale. A pixel-ratio restore (the removed code) would land on
  different nodes at the two scales. *(This is the content-anchored guarantee the
  old `reader_offset_mapping_test.dart` proved; carry it forward on the new
  mechanism.)*

## TC-NAV-RESTORE-003 — top-visible-item selection rule (R-A), partially-scrolled-off top item

- **Proves:** AC-2C · **R-A** (the `ItemPositionsListener` rule)
- **File:** `reader_jump_request_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** a unit test of the **pure selection function**. The
  implementer must factor the top-item rule into a testable pure function, e.g.
  `int? topVisibleIndex(Iterable<ItemPosition> positions)` (or a static helper).
  If it cannot be extracted, drive the real list and assert the reported offset.
- **Arrange:** construct `ItemPosition`s simulating a viewport where item 4 has
  `itemLeadingEdge == -0.2` (its top scrolled *above* the viewport top, still
  partly visible), item 5 has `itemLeadingEdge == 0.3`, item 3 has
  `itemLeadingEdge == -0.9`. The set is **unordered** (insert out of order).
- **Act:** call the rule.
- **Assert:** it returns **index 4** — "among `itemLeadingEdge <= 0`, the one
  with the **greatest** leading edge (closest to top)". Add a second case: when
  **no** item has `itemLeadingEdge <= 0` (everything below the top, e.g. fresh
  open scrolled above item 0), it returns the item with the **smallest**
  `itemLeadingEdge >= 0`. Add a third: `positions.first` would give the wrong
  answer for the unordered set (assert the rule ≠ `positions.first.index`).

## TC-NAV-TOC-001 — a TOC entry tap emits a jump request

- **Proves:** AC-2D
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `cubit.open(7)`; subscribe `jumpRequests`.
- **Act:** `cubit.jumpToToc((cubit.state as ReaderLoaded).document.toc.last)`.
- **Assert:** the `jumpRequests` stream emitted `toc.last.charOffset`; the
  emitted `pageChanges` event for it has `isJump == true`; `confirmedOffset`
  unchanged (0).

## TC-NAV-TOC-002 — TOC tap actually scrolls the canvas (the latent bug)

- **Proves:** AC-2D (end-to-end: jump-request → `itemScrollController.scrollTo`)
- **File:** `reader_jump_request_test.dart`
- **Type:** widget
- **Fixtures/mocks:** real `ReaderScreen` route over `fb2MultiPage(pages: 12)`;
  inline parse runner.
- **Arrange:** push route; `pumpAndSettle` (top = page 1 / "Chapter 1").
- **Act:** open the overlay (tap canvas → `pumpAndSettle`), tap the TOC action
  (`reader_action_toc`), tap the last chapter entry in the sheet;
  `pumpAndSettle`.
- **Assert:** the canvas scrolled — `find.text('Chapter 4')` (the last section
  heading) is now visible (`findsOneWidget`) and `Chapter 1`'s heading is no
  longer in the viewport. The cubit's `currentCharOffset` advanced to (≈) that
  chapter's offset; `confirmedOffset` still 0 (jump never confirms). *(Before the
  fix `jumpToOffset` moved only the counter; the canvas did not move — this test
  would have failed, catching the regression noted in the plan's root-cause.)*

## TC-NAV-NODIALOG-001 — open→back with NO scroll ⇒ no Save/Keep dialog, no commit (persisted bookmark > confirmed)

- **Proves:** **AC-2E** · **R-C** (the bare-open misfire)
- **File:** `reader_pop_scope_test.dart` (extend)
- **Type:** widget
- **Fixtures/mocks:** `ReaderBook` seeded `bookmarkOffset` at page 20 (char
  `30000`) and `confirmedOffset` at page 5 (char `7500`) — the exact seed that
  *used* to make `exitNeedsDialog` fire on a bare open (`bookmark>confirmed`).
- **Arrange:** push real route; `pumpAndSettle` (restore lands at page 20). Do
  **not** scroll.
- **Act:** `tester.binding.handlePopRoute()` (system back); `pumpAndSettle`.
- **Assert:**
  - **No** Save/Keep dialog appears — `find.byType(AlertDialog)` /
    `find.text('Keep')` `findsNothing` (the dialog is `confirmExitProgress`).
  - The reader popped (`find.byType(ReaderScreen)` `findsNothing`).
  - **No new commit** raising progress: either `verifyNever(updateCurrentPage)`,
    or — if a silent confirmed-commit still runs — its page is `<= 5`
    (confirmed), never the bookmark page 20. The contract: the bookmark advancing
    *only by restore* must not count as "skimmed ahead this session."

## TC-NAV-NODIALOG-002 — open→scroll-ahead→back ⇒ dialog DOES show (positive control)

- **Proves:** AC-2E (the session-flag *does* fire on real user skim)
- **File:** `reader_pop_scope_test.dart`
- **Type:** widget
- **Arrange:** seed `bookmarkOffset: 0`, `confirmedOffset: 0`; push route;
  `pumpAndSettle`.
- **Act:** dwell-read to page 3 (`onScrollOffset(4500)`, advance 1600 ms), then
  **skim ahead** to page 10 (`onScrollOffset(15000)`, advance 300 ms — a peek
  that raises the bookmark above confirmed *by a user scroll this session*);
  `handlePopRoute()`; `pumpAndSettle`.
- **Assert:** the Save/Keep dialog appears (`find.text('Keep')` and/or the Save
  option `findsOneWidget`). Choose **Keep** → `updateCurrentPage(7, 3, now)`
  called once (confirmed). The reader then pops.

## TC-NAV-NODIALOG-003 — session "bookmark advanced by user" flag (R-C) unit/logic

- **Proves:** AC-2E · R-C (the flag semantics, isolated)
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `open(7)` with a `ReaderBook` seeded `bookmarkOffset: 30000`,
  `confirmedOffset: 7500` (bookmark>confirmed at open).
- **Act / Assert (three sub-cases, fresh cubit each):**
  1. **No events** → `prepareExit()` → `exitNeedsDialog == false` (the seeded
     bookmark>confirmed must NOT, by itself, request the dialog).
  2. **Only a jump** (`jumpToOffset(45000)`) → `prepareExit()` →
     `exitNeedsDialog == false` (a jump raises the bookmark but isn't a "user
     reading scroll ahead").
  3. **A non-jump scroll** that raises the bookmark above the seed
     (`onScrollOffset(40000)`, short dwell) → `prepareExit()` →
     `exitNeedsDialog == true`. This is the only path that arms the dialog.

---

# Task 1 — Opt-in text selection

> Files under test: `reader_node_view.dart` (`SelectableText.rich` →
> `Text.rich`), `reader_state.dart` (`bool selectionMode` on `ReaderLoaded`),
> `reader_cubit.dart` (`enterSelectionMode()`/`exitSelectionMode()`),
> `reader_page.dart` (wrap in `SelectionArea` + disable `onCanvasTap` + slim bar +
> PopScope branch), `reader_controls_overlay.dart` ("Select text" action).
>
> **Contract:** `ReaderLoaded.selectionMode` (default `false`);
> `cubit.enterSelectionMode()` sets it true + hides overlay;
> `cubit.exitSelectionMode()` sets it false. In `selectionMode`, the list is
> wrapped in a `SelectionArea` and the canvas tap is a no-op.

## TC-SELECT-TAP-001 — normal mode: body text is NOT selectable; nodes use `Text.rich`

- **Proves:** AC-1A
- **File:** `reader_node_widgets_test.dart` (edit: the existing TC-R6-NODE
  tests currently assert `SelectableText` — flip them to `Text` / `RichText`)
- **Type:** widget
- **Arrange:** pump `Fb2NodeView` for a paragraph / heading / verse / footnote
  (the four currently using `SelectableText.rich`).
- **Assert:** `find.byType(SelectableText)` `findsNothing` in each; the text is a
  `Text.rich` (assert via `tester.widget<Text>(...)` and read `.textSpan` /
  `RichText`'s span as the existing tests do, adjusted to `Text`). The rendered
  string still appears (`find.text('Book One')` etc.). **Update the existing
  span-reading assertions** (TC-R6-NODE-001/002/003/007) from
  `tester.widget<SelectableText>(...).textSpan` to the `Text.rich` equivalent
  (`tester.widget<Text>(...).textSpan` or the descendant `RichText`).

## TC-SELECT-TAP-002 — a single tap reliably toggles the controls overlay (no missed taps)

- **Proves:** AC-1A (the tap-conflict fix — the user's "several taps" complaint)
- **File:** `reader_selection_mode_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** real `ReaderScreen` route over `fb2WarAndPeace()`; inline
  parse.
- **Arrange:** push route; `pumpAndSettle`. Overlay starts hidden
  (`overlayVisible == false`).
- **Act:** **single** `tester.tap(find.byType(ReaderScreen))` over the body text
  region (tap on a paragraph); `pump()`.
- **Assert:** the overlay is now visible on the **first** tap — `find.byKey(
  const Key('reader_back'))` `findsOneWidget` (the overlay's top bar). Tap again
  → hidden. *(Pre-fix the `SelectableText` gesture recognizer ate the tap, so the
  first tap was swallowed — this asserts one-tap reliability.)*

## TC-SELECT-MODE-001 — "Select text" enters a mode that wraps content in `SelectionArea`

- **Proves:** AC-1B
- **File:** `reader_selection_mode_test.dart`
- **Type:** widget
- **Arrange:** push route; `pumpAndSettle`; tap canvas to reveal overlay.
- **Act:** tap the new "Select text" action in the top bar (key e.g.
  `Key('reader_action_select')`); `pumpAndSettle`.
- **Assert:** `(cubit.state as ReaderLoaded).selectionMode == true`; the body is
  now wrapped in a `SelectionArea` (`find.byType(SelectionArea)` `findsOneWidget`
  within the canvas subtree); the overlay hid on entering (the action also calls
  `hideOverlay`); the slim "Selecting text — Back to finish" bar is shown
  (`find.textContaining('Selecting text')` or its `Key`).

## TC-SELECT-MODE-002 — copy actually works in selection mode (not just widget present)

- **Proves:** AC-1B · CEO must-address #4 ("assert copy works")
- **File:** `reader_selection_mode_test.dart`
- **Type:** widget
- **Fixtures/mocks:** mock the clipboard via
  `tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
  SystemChannels.platform, ...)` capturing `Clipboard.setData`; OR drive a real
  `SelectionArea` + `SelectableRegion` selection and invoke copy.
- **Arrange:** enter selection mode (as 001) over a paragraph with known text
  ("Well, Prince, so Genoa and Lucca are now just family estates.").
- **Act:** select the paragraph's text — programmatically select all within the
  `SelectionArea` (e.g. obtain the `SelectableRegionState` and
  `selectAll()`/`copySelection()`, or simulate a long-press-drag selection then
  trigger the toolbar "Copy"). Then trigger copy.
- **Assert:** the captured `Clipboard.setData` call carries text containing the
  paragraph's content (non-empty, matches the selected substring). This proves
  the `Text.rich` inside `SelectionArea` is genuinely selectable+copyable — not
  merely that a `SelectionArea` widget exists.
- **Coverage risk note:** programmatic selection of a `SelectionArea` is fiddly;
  if `selectAll()` via the region state proves flaky, the fallback contract is:
  assert the body `Text` widgets in selection mode are inside a `SelectionArea`
  AND that a `SelectableRegion` is present and enabled (`find.byType(
  SelectableRegion)`), plus a `Clipboard.setData` round-trip on a manually built
  identical `SelectionArea`. Flag if the team wants the stronger assertion as a
  device test instead.

## TC-SELECT-BACK-001 — back exits select mode, NOT the reader (R-E)

- **Proves:** AC-1C · **R-E** (branch inside `_onPopInvoked`)
- **File:** `reader_selection_mode_test.dart`
- **Type:** widget
- **Arrange:** push real route; `pumpAndSettle`; enter selection mode (cubit in
  `selectionMode == true`).
- **Act:** `tester.binding.handlePopRoute()` (system back); `pumpAndSettle`.
- **Assert:** `selectionMode == false` (mode exited); the reader is **still
  mounted** (`find.byType(ReaderScreen)` `findsOneWidget`); `updateCurrentPage`
  was **NOT** called (no commit on this back — it only exited the mode). The slim
  selecting bar is gone.

## TC-SELECT-BACK-002 — two-step back: exit mode, then a second back commits + pops (C-2 guard intact)

- **Proves:** AC-1C · R-E · must not break C-2 system-back commit
- **File:** `reader_selection_mode_test.dart`
- **Type:** widget
- **Arrange:** push route; `pumpAndSettle`; dwell-read to page 3 (so there is
  confirmed progress to commit); enter selection mode.
- **Act:** first `handlePopRoute()` (exits mode, `pumpAndSettle`), then a
  **second** `handlePopRoute()` (`pumpAndSettle`).
- **Assert:** after the first back: still on reader, `selectionMode == false`,
  no commit. After the second back: `updateCurrentPage(7, 3, now)` called
  **exactly once**, bookmark flushed (`saveBookmark` ≥ 1), reader popped
  (`ReaderScreen` `findsNothing`). This proves the R-E branch returns early in
  selection mode but the normal settle→commit→pop path is intact afterwards
  (the C-2 guard from `reader_pop_scope_test.dart` still holds).

---

# Task 3 — Page-break delimiters

> Files under test: a new `ReaderPageBreak` widget (in `reader_node_view.dart`
> or `reader_page_break.dart`) + the `reader_page.dart` item builder prepending
> it. **R-F invariant:** the break renders **inside** the node's item (prepended
> to that node's widget), never as a separate list item — so
> `itemCount == nodes.length`.

## TC-DELIM-001 — a page-boundary node renders a `ReaderPageBreak`; a non-boundary node does not

- **Proves:** AC-3 · R-F
- **File:** `reader_page_break_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** build a small node list where two adjacent nodes straddle a
  synthetic-page boundary. Concretely, parse `fb2MultiPage(pages: 4, sections: 2)`
  and find an index `i` where `SyntheticPages.pageForOffset(nodes[i].charOffset,
  totalChars: doc.totalChars) > SyntheticPages.pageForOffset(nodes[i-1].
  charOffset, totalChars: doc.totalChars)` (a real boundary), and an index `j`
  where the two are equal (no boundary).
- **Arrange:** pump the **item builder** in isolation — the test should pump the
  same widget the builder produces for index `i` and for index `j`. (If the
  builder is a private closure, extract a small `reader_page_item.dart`
  `ReaderListItem({nodes, index, settings, ...})` so it is unit-testable. Specify
  this extraction as a contract.)
- **Assert:** the item at boundary index `i` contains a `ReaderPageBreak`
  (`find.byType(ReaderPageBreak)` `findsOneWidget`) showing "Page N" where
  `N == pageForOffset(nodes[i].charOffset)+1`; the item at non-boundary index `j`
  contains **no** `ReaderPageBreak`.

## TC-DELIM-002 — the page-break shows the divider + correct "Page N" label (tokens-only)

- **Proves:** AC-3 (the visual contract; no raw literals)
- **File:** `reader_page_break_test.dart`
- **Type:** widget
- **Arrange:** pump `ReaderPageBreak(page: 7, colors: ReadingThemeColors.paper)`
  (page is 0-based internally → label "Page 8", or specify the API as 1-based —
  the test asserts whatever the API documents; pin it: **label text == "Page 8"
  for the 8th page**).
- **Assert:** a `Divider`/thin rule using `colors.readingDivider` is present; the
  label text matches; the widget renders under both `paper` and `night` palettes
  without exception (loop both, `tester.takeException()` `isNull`).

## TC-DELIM-003 — `itemCount == nodes.length` (the 1:1 invariant Task 2 relies on)

- **Proves:** **R-F** (the addressing invariant)
- **File:** `reader_page_break_test.dart`
- **Type:** widget
- **Fixtures/mocks:** real `ReaderScreen` route over `fb2MultiPage(pages: 8)`.
- **Arrange:** push route; `pumpAndSettle`.
- **Assert:** the `ScrollablePositionedList`'s `itemCount` equals
  `document.nodes.length`. Read it via
  `tester.widget<ScrollablePositionedList>(find.byType(
  ScrollablePositionedList)).itemCount` (the SPL exposes `itemCount`), and
  compare to `loaded.document.nodes.length`. *(Guards against the tempting "add
  a break as its own list item," which would desync `nodes[index]` addressing
  and silently re-break Task 2.)* Add a code-comment-presence note: the builder
  must carry a comment stating the invariant (not asserted by test, called out
  for review).

## TC-DELIM-004 — first node (page 0) renders NO page break above it

- **Proves:** AC-3 (boundary at index 0 is not a "crossing")
- **File:** `reader_page_break_test.dart`
- **Type:** widget
- **Arrange:** pump the item at index 0.
- **Assert:** no `ReaderPageBreak` (there is no `i-1`; page 0 is the start, not a
  boundary crossing). `find.byType(ReaderPageBreak)` `findsNothing`.

---

# Task 4 — Transient page badge (replace the progress line)

> Files under test: `reader_controls_overlay.dart` (**remove** Row-1 progress +
> `Key('reader_progress_label')` + `ProgressBar`), new `reader_page_badge.dart`
> (`AnimatedOpacity` top-left badge in the canvas `Stack`, auto-hides ~1.6 s).
> **Driver:** `pageChanges` (carries direction + `isJump`, fires on jumps too).

## TC-OVL-PROG-REMOVED (part of TC-BADGE-001) — the persistent progress bar/row is gone

- **Proves:** AC-4A
- **File:** `reader_controls_overlay_test.dart` (edit)
- **Type:** widget
- **Arrange:** pump the overlay over a real cubit (existing `pumpOverlay`
  helper).
- **Assert:** `find.byKey(const Key('reader_progress_label'))` `findsNothing`;
  `find.byType(ProgressBar)` `findsNothing` in the overlay. **Update existing
  TC-R6-OVL-001** (drop the `reader_progress_label` expectation) and **delete
  TC-R6-OVL-004** (the "progress readout shows page X / N" test — the readout is
  removed; replace its intent with TC-BADGE-002). Keep the action-row keys
  (`reader_action_daynight` … `reader_action_orientation`).

## TC-BADGE-001 — badge widget exists in the canvas Stack and is hidden at rest

- **Proves:** AC-4A/4B (structure)
- **File:** `reader_page_badge_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** real `ReaderScreen` route over `fb2WarAndPeace()`; inline
  parse; `fakeAsync`/`tester.pump(duration)` for the auto-hide timer.
- **Arrange:** push route; `pumpAndSettle`. No page change yet.
- **Assert:** the badge widget (`find.byType(ReaderPageBadge)` or
  `find.byKey(const Key('reader_page_badge'))`) exists but is **transparent /
  hidden** (its `AnimatedOpacity.opacity == 0`, read via
  `tester.widget<AnimatedOpacity>`). The progress label is gone (cross-check
  AC-4A).

## TC-BADGE-002 — badge appears on a forward page-boundary crossing, shows `p.X / N`

- **Proves:** AC-4B (forward)
- **File:** `reader_page_badge_test.dart`
- **Type:** widget
- **Arrange:** push route; `pumpAndSettle`.
- **Act:** `cubit.onScrollOffset(4500)` (crosses to page index 3 → display
  "p.4 / N"); `tester.pump()` (let the opacity animate in).
- **Assert:** the badge opacity is `> 0` (visible), top-left positioned, text
  contains `p.4 / ${loaded.totalPages}` (1-based display via `displayPage`). It
  lives in the canvas `Stack` (visible without opening the overlay).

## TC-BADGE-003 — badge appears on a BACKWARD crossing and on a JUMP

- **Proves:** AC-4B (both directions + jumps; driver is `pageChanges`)
- **File:** `reader_page_badge_test.dart`
- **Type:** widget
- **Arrange:** push route; `pumpAndSettle`; scroll forward to page 5
  (`onScrollOffset(7500)`, `pump`) → badge shows.
- **Act (backward):** `cubit.onScrollOffset(3000)` (page 2 — a backward
  crossing); `pump()`. **Then (jump):** `cubit.jumpToOffset(60000)` (page 40, a
  jump); `pump()`.
- **Assert:** the badge re-appears (opacity > 0) and updates its label on the
  **backward** crossing (`p.3 / N`), and again on the **jump** (`p.41 / N`).
  Confirms the driver fires on backward moves and on `isJump:true` events.

## TC-BADGE-004 — badge auto-hides ~1.6 s after the last change (fake-async)

- **Proves:** AC-4B (auto-hide)
- **File:** `reader_page_badge_test.dart`
- **Type:** widget (fake-async via `tester.pump(Duration)`)
- **Arrange:** push route; `pumpAndSettle`; `onScrollOffset(4500)`; `pump()`
  (badge visible).
- **Act:** `tester.pump(const Duration(milliseconds: 1700))` then
  `pumpAndSettle` (let the fade-out finish).
- **Assert:** the badge opacity is back to `0` (hidden). A second change before
  the timer elapses **resets** the timer: scroll, `pump(800ms)`, scroll again,
  `pump(800ms)` → still visible (total 1.6 s but the timer restarted), then
  `pump(1700ms)` → hidden. *(Specify the constant: the implementer must use a
  named `kReaderBadgeHoldDuration` ≈ 1.6 s — assert against it, not a magic
  literal, so the test tracks the source.)*

---

# Task 5 — Jump to page (in settings)

> Files under test: `reader_cubit.dart` `goToPage(int zeroBasedPage)` (clamp
> `[0, totalPages-1]`, `offset = SyntheticPages.offsetForPage(page)`, jump path:
> `isJump`, emits a jump request), `reading_settings_sheet.dart` "Go to page"
> row (current `p.X / N` + bounded `1..totalPages` field + Go button).

## TC-GOTO-001 — valid page → jump request + `isJump`, no confirmed change

- **Proves:** AC-5
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `open(7)` (totalChars 90000 → 60 pages); subscribe `jumpRequests`
  + `pageChanges`.
- **Act:** `cubit.goToPage(9)` (0-based page 9 == display "page 10").
- **Assert:** `jumpRequests` emitted `SyntheticPages.offsetForPage(9) == 13500`;
  the `pageChanges` event has `isJump == true` and `page == 9`;
  `currentPage == 9`; `confirmedOffset == 0` (a jump never confirms). With a
  subsequent `now.advance(5s)` + `prepareExit()`, `confirmedPage == 0`.

## TC-GOTO-002 — out-of-range page is clamped (cubit) — no crash, lands at an edge

- **Proves:** AC-5 (clamp `[0, totalPages-1]`)
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `open(7)` (60 pages → max 0-based index 59).
- **Act/Assert:**
  - `cubit.goToPage(999)` → clamps to page 59; `pageChanges.page == 59`;
    `currentPage == 59`. **Does not** trigger the C3 tail-finish on its own
    (a jump never confirms; `confirmedOffset == 0`).
  - `cubit.goToPage(-5)` → clamps to page 0; `currentPage == 0`.

## TC-GOTO-003 — last page (`page == totalPages` display) lands the last page, no tail-finish

- **Proves:** AC-5 (the explicit "last page does NOT trigger C3 tail-finish")
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `open(7)` (60 pages).
- **Act:** the settings sheet submits display "page 60" → `cubit.goToPage(59)`.
  Then `now.advance(5s)`; `prepareExit()`; `commitOnExit(save:false)`.
- **Assert:** `currentPage == 59`; **`confirmedOffset == 0`** (the jump to the
  last page is navigation, not reading) ⇒ `commitOnExit` calls
  `updateCurrentPage(7, 0, now)`, **never** `updateCurrentPage(7, 60, ...)`. The
  book is NOT flipped to finished by jumping to its last page. *(This is the
  precise guard the AC calls out — jumping to the end must not auto-finish.)*

## TC-GOTO-004 — settings-sheet "Go to page" row: validation + wiring

- **Proves:** AC-5 (the UI control)
- **File:** `reading_settings_sheet_test.dart` (new or extend)
- **Type:** widget
- **Fixtures/mocks:** real cubit (mock repos) opened over `fb2WarAndPeace()`;
  open the settings sheet (`showReadingSettingsSheet`). Spy on `cubit.goToPage`
  via the `jumpRequests` stream (cleanest: assert the emitted offset) or a
  `verify` if `goToPage` is on a mock — here the cubit is real, so subscribe
  `jumpRequests`.
- **Arrange:** open the sheet; find the "Go to page" row (`Key('reader_goto_
  field')` + `Key('reader_goto_button')`) and the current "p.X / N" label.
- **Act/Assert:**
  - Enter `10`, tap Go → `jumpRequests` emits `offsetForPage(9)`; the sheet
    closes (`find.byType` of the sheet content `findsNothing`).
  - Enter `0` or `999` (out of `1..totalPages`) → the field shows a validation
    error and **no** jump request is emitted (Go is rejected/disabled). Assert
    `jumpRequests` saw nothing for the bad input.
  - Enter non-numeric → rejected, no jump.

---

# Task 6 — Long-press quick actions on book tiles

> Files under test: `book_repository.dart` (+ impl) — new
> `markFinished(int bookId)` and `updateMetadata(int bookId, {title, author,
> seriesName, seriesIndex})`; `bookshelf_cubit.dart` — `resetProgress`,
> `markFinished`, `updateMetadata`; `book_cover_card.dart`/`bookshelf_page.dart`
> — `onLongPress` → quick-actions sheet; a generalised metadata edit sheet.
> `test/helpers/mocks.dart` — the two new interface methods.
>
> **R-G contract for `markFinished` (mirror `resetReadingProgress` exactly):**
> ONE `db.transaction`; book-existence guard (`null` → `DatabaseFailure`);
> set `currentPage = totalPages`, `finishedAt = finishedAt ?? now`,
> `confirmedOffset = bookmarkOffset = totalChars`; **NO `ReadingEntries` write**;
> no clamp/recompute (AC-NF5). `now` comes from the repo's injected `_clock`.

## TC-MARKFIN-001 — `markFinished` sets the finished state, writes no entry (repo, real DB)

- **Proves:** AC-6B · AC-6D · R-G
- **File:** `book_repository_mark_finished_test.dart` (new)
- **Type:** db (real in-memory Drift)
- **Fixtures/mocks:** `newTestDatabase()`; `BookRepositoryImpl(..., clock: () =>
  DateTime(2026,6,5,9))`. Seed a **not-started** FB2 book (`currentPage 0`,
  `finishedAt null`, `confirmedOffset 0`, `bookmarkOffset 0`, `totalChars 90000`,
  `totalPages 60`) with **zero** reading entries.
- **Act:** `await repo.markFinished(id)`.
- **Assert (read the row back via `bookDao.getById`):**
  - `result.isSuccess`.
  - `currentPage == 60` (`totalPages`); `finishedAt != null`
    (== the injected `now`, `DateTime(2026,6,5,9)`);
    `confirmedOffset == 90000`; `bookmarkOffset == 90000`.
  - `entryDao.getAllEntries().where((e)=>e.bookId==id)` is **empty** — **no**
    `ReadingEntries` row was written.
  - Identity fields untouched (`title`, `totalChars`).

## TC-MARKFIN-002 — `markFinished` is idempotent (2nd call keeps the original `finishedAt`)

- **Proves:** AC-6B · R-G (`finishedAt ?? now` idempotency)
- **File:** `book_repository_mark_finished_test.dart`
- **Type:** db
- **Arrange:** seed a not-started book; use an **advanceable** clock
  (`_Now`-style or a mutable closure).
- **Act:** `markFinished(id)` at `now = T0`; advance the clock to `T1 = T0 + 1d`;
  `markFinished(id)` again.
- **Assert:** `finishedAt` after the 2nd call still equals **T0** (not T1) —
  idempotent; `currentPage` still `totalPages`; offsets still `totalChars`. Still
  no reading entries. Mirrors `updateCurrentPage`'s `finishedAt ?? now` rule
  (TC-REPO-032 lineage).

## TC-MARKFIN-003 — `markFinished` is atomic; a mid-write failure rolls back; missing book → typed failure

- **Proves:** AC-6B · R-G (one txn, existence guard, rollback)
- **File:** `book_repository_mark_finished_test.dart`
- **Type:** db
- **Fixtures/mocks:** a `BookDao` decorator throwing on `updateById` (the single
  write `markFinished` performs), same DB ⇒ same txn — copy
  `_ThrowingOnBookUpdateDao` from `book_repository_reset_test.dart`.
- **Act/Assert:**
  - **Missing book:** `markFinished(99999)` → `result.isFailure`,
    `failureOrNull` is `DatabaseFailure` (the existence guard); no crash.
  - **Throwing update:** build a `BookRepositoryImpl` over the throwing dao; seed
    a book; `markFinished(id)` → `isFailure` (`DatabaseFailure`); read the row
    back: `currentPage`/`finishedAt`/offsets are **unchanged** from the seed
    (the transaction rolled back). Still no entries.

## TC-MARKFIN-NOENTRY-001 — a finished-no-entries book contributes 0 to today/streak/habits

- **Proves:** **AC-6D** (the no-stats-bump guarantee — the decision-4 semantics)
- **File:** `book_repository_mark_finished_test.dart`
- **Type:** db
- **Fixtures/mocks:** real DB + `ReadingEntryDao` aggregation helpers
  (`sumPagesInRange`, `distinctEntryDates`) — same as
  `book_repository_reset_test.dart::TC-R7-RESET-003`.
- **Arrange:** seed **two** books: book A with a real reading entry on today
  (`endPage 10, pagesRead 10`), book B not-started.
- **Act:** `markFinished(B)`.
- **Assert:** `sumPagesInRange(today, today)` is still **10** (book A only) —
  finishing B added **0** pages-read; `distinctEntryDates` unchanged (B added no
  date). Today's total / streak / habit grids (all derived from
  `ReadingEntries`) are unaffected. *(This is the core "just flag finished, don't
  credit remaining pages" contract.)*

## TC-MARKFIN-NOENTRY-002 — a finished-no-entries book lands on the Finished shelf

- **Proves:** AC-6D (shelf rule for the new state)
- **File:** `bookshelf_cubit_test.dart` (extend) — OR a focused repo+cubit test
- **Type:** bloc
- **Arrange:** a `Book` with `finishedAt != null`, `confirmedOffset == totalChars
  (90000)`, `currentPage == totalPages`, **no entries** (the cubit doesn't read
  entries — it splits on `finishedAt`/`isStarted`).
- **Act:** push `[thatBook]` through the `watchAllBooks` stream.
- **Assert:** `BookshelfLoaded.finished` contains it; `reading`/`notStarted`
  empty. (`finishedAt != null` wins regardless of entries — confirms the shelf
  rule needs no entry row.)

## TC-MARKFIN-BACKUP-001 — a finished-no-entries book survives export→import recompute

- **Proves:** **AC-6D** (the backup round-trip for the new state) · TC-R8-SNAP-004
  still green
- **File:** `book_mark_finished_backup_test.dart` (new)
- **Type:** db + backup (real `BackupService` over real in-memory Drift +
  `BookFileStore` over a temp dir — follow `fb2_golden_flow_test.dart` step 8
  wiring, or `backup_service_v3_test.dart`)
- **Arrange:** import/seed a real FB2 book; `markFinished(id)` (finished, no
  entries, offsets at `totalChars`). Snapshot the derived state
  (`currentPage`, `finishedAt`, `confirmedOffset`, `isFinished`, entry count).
- **Act:** `service.exportToBytes()` → `service.importFromBytes(zip)` (wipe +
  restore + `ProgressEngine.recomputeBook`).
- **Assert:** post-import the book is **still finished** — `finishedAt != null`,
  `currentPage == totalPages`, `confirmedOffset == totalChars`, **still zero
  reading entries**, and the recompute did **not** fabricate entries or
  un-finish it. *(Critical: `recomputeBook` walks the entry `endPage` sequence;
  with **no entries** it must leave `currentPage`/`finishedAt` consistent with
  the snapshotted book row — verify the import path handles the no-entries
  finished book. If recompute would reset `finishedAt` to null for a
  zero-entries book, THAT is a conflict to report — see Conflict Analysis.)*

## TC-MARKFIN-CUBIT-001 — `BookshelfCubit.markFinished` delegates to the repo

- **Proves:** AC-6B (cubit wiring)
- **File:** `bookshelf_cubit_test.dart` (extend)
- **Type:** bloc
- **Arrange:** `MockBookRepository`; `when(()=>repo.markFinished(any))
  .thenAnswer((_) async => const Result.success(null))`; `watchAllBooks` →
  empty stream.
- **Act:** `cubit.markFinished(7)`.
- **Assert:** `verify(()=>repo.markFinished(7)).called(1)`. (The shelf updates
  reactively via `watchAllBooks` once the row changes — no manual emit.)

## TC-EDITMETA-001 — `updateMetadata` persists title/author/series (repo, real DB)

- **Proves:** AC-6C
- **File:** `book_repository_update_metadata_test.dart` (new)
- **Type:** db
- **Arrange:** seed a book (`title 'The Long Night'`, `author 'Ada Lovelace'`,
  `seriesName null`).
- **Act:** `repo.updateMetadata(id, title: 'The Longer Night', author: 'Ada
  Lovelace', seriesName: 'Night Trilogy', seriesIndex: '1')`.
- **Assert (read back):** `title == 'The Longer Night'`, `seriesName == 'Night
  Trilogy'`, `seriesIndex == '1'`; **non-metadata fields untouched**
  (`currentPage`, `finishedAt`, `confirmedOffset`, `filePath`, `fileHash`,
  `totalChars`). `result.isSuccess`.

## TC-EDITMETA-002 — partial update (only some fields) leaves the rest intact

- **Proves:** AC-6C (the nullable-param semantics)
- **File:** `book_repository_update_metadata_test.dart`
- **Type:** db
- **Arrange:** seed with `author 'Ada Lovelace'`, `seriesName 'Night Trilogy'`.
- **Act:** `repo.updateMetadata(id, title: 'New Title')` (author/series omitted).
- **Assert:** `title == 'New Title'`; `author` and `seriesName` **unchanged**.
  *(Pin the contract: an omitted/`null` param means "leave as-is," not "clear."
  If the design intends `null` = clear for series, the test must reflect that —
  the implementer must document which. Default assumption here: omitted = leave.)*

## TC-EDITMETA-003 — `updateMetadata` of a missing book → typed failure, no crash

- **Proves:** AC-6C (robustness)
- **File:** `book_repository_update_metadata_test.dart`
- **Type:** db
- **Act:** `repo.updateMetadata(99999, title: 'x')`.
- **Assert:** `isFailure`, `failureOrNull` is `DatabaseFailure`.

## TC-EDITMETA-CUBIT-001 — `BookshelfCubit.updateMetadata` delegates; library reflects live

- **Proves:** AC-6C (live reflection)
- **File:** `bookshelf_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `MockBookRepository`; `watchAllBooks` driven by a test controller
  starting with `[book(title:'Old')]`; `when(()=>repo.updateMetadata(...))`
  → success.
- **Act:** `cubit.updateMetadata(7, title: 'New')`; then push the post-edit list
  `[book(title:'New')]` through the controller (simulating the reactive re-emit).
- **Assert:** `verify(()=>repo.updateMetadata(7, title: 'New', ...)).called(1)`;
  the cubit's latest `BookshelfLoaded` shows the book with title 'New' on its
  shelf (live reflection via the single `watchAllBooks` stream).

## TC-TILE-MENU-001 — long-press a card opens a 5-action quick-menu

- **Proves:** AC-6A
- **File:** `book_quick_actions_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** pump a `BookCoverCard` (or the bookshelf page item) wired
  with `onLongPress`. The menu is a bottom sheet of `ListTile`s.
- **Arrange:** pump the card for a started, not-finished book.
- **Act:** `tester.longPress(find.byType(BookCoverCard))`; `pumpAndSettle`.
- **Assert:** the sheet shows all five actions by key/text: **Reset progress**,
  **Mark as finished**, **Delete**, **Edit details**, **Set/clear reminder**
  (`find.text(...)` for each, or `Key('quick_action_reset')` …
  `quick_action_finish` / `quick_action_delete` / `quick_action_edit` /
  `quick_action_reminder`).

## TC-TILE-MENU-002 — destructive actions are gated by `confirmDestructive`

- **Proves:** AC-6A (destructive confirmation)
- **File:** `book_quick_actions_test.dart`
- **Type:** widget
- **Arrange:** long-press to open the menu (as 001), wiring a `MockBookRepository`
  / a spy callback for `deleteBook` and `resetProgress`.
- **Act/Assert:**
  - Tap **Delete** → a `confirmDestructive` dialog appears (`find.text(
    'Delete')` confirm + a Cancel). Tapping **Cancel** → the repo's `deleteBook`
    is **NOT** called. Re-open, tap Delete, tap the confirm → `deleteBook(id)`
    called once.
  - Tap **Reset progress** → `confirmDestructive` with the blast-radius copy
    (interpolating the title, like `reading_settings_sheet.dart::_confirmReset`).
    Cancel → no `resetProgress`; Confirm → `resetProgress(id)` called once.
  - **Mark as finished** (non-destructive per decision 3 — confirm only the
    destructive ones): assert it calls `markFinished(id)` **without** requiring a
    `confirmDestructive` *(or with a light confirm if the designer specified one
    — pin to: no blast-radius destructive dialog; tapping it triggers
    `markFinished` once)*.

---

# Task 7 — In-app forced orientation (Auto / Portrait / Landscape)

> Files under test: `reader_settings.dart` (`bool orientationLock` → `enum
> ReaderOrientation { auto, portrait, landscape }`), `reader_settings_codec.dart`
> (encode/decode the enum to the existing `orientationLock TEXT` column; new
> tokens `'auto'`/`'portrait'`/`'landscape'`; legacy `'none'`/`'locked'`/unknown
> → `auto`), `reader_settings_store_impl.dart`, `reader_page.dart`
> (`_applyOrientation` → `SystemChrome.setPreferredOrientations`),
> `reader_cubit.dart` (`setOrientation`, `cycleOrientation`),
> `reader_controls_overlay.dart` (cycle button), `reading_settings_sheet.dart`
> (3-way `SegmentedButton`).
>
> **`registerCommonFallbacks` note:** if any `when(...any())` passes a
> `ReaderOrientation`, register a fallback. The settings path passes
> `ReaderSettings` (already registered), so this is likely unnecessary.

## TC-ORIENT-CUBIT-001 — `setOrientation` persists per book + applies live

- **Proves:** AC-7A (the cubit/persistence half)
- **File:** `reader_cubit_test.dart`
- **Type:** bloc
- **Arrange:** `open(7)`.
- **Act:** `cubit.setOrientation(ReaderOrientation.landscape)`.
- **Assert:** `(cubit.state as ReaderLoaded).settings.orientation ==
  ReaderOrientation.landscape` (immediately, live); `verify(()=>
  settingsStore.saveForBook(7, any())).called(1)` (per-book persist). Then
  `cubit.cycleOrientation()` cycles auto→portrait→landscape→auto (assert the
  enum advances one step and persists each time). *(Replaces the old
  `toggleOrientationLock` bool test.)*

## TC-ORIENT-001 — the page applies the correct `setPreferredOrientations` list per enum (channel mock)

- **Proves:** **AC-7A** (the forcing behaviour — the core of bug #7)
- **File:** `reader_orientation_test.dart` (new)
- **Type:** widget
- **Fixtures/mocks:** capture `SystemChrome.setPreferredOrientations` via the
  platform channel mock (there is no existing helper — specify it):
  ```dart
  final calls = <List<String>>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform, (call) async {
      if (call.method == 'SystemChrome.setPreferredOrientations') {
        calls.add(List<String>.from(call.arguments as List));
      }
      return null;
    });
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
  ```
  Real `ReaderScreen` route over `fb2WarAndPeace()`; real cubit (mock repos).
- **Arrange:** push route; `pumpAndSettle` (the `listenWhen` on
  `settings.orientation` drives `_applyOrientation`).
- **Act/Assert (drive each value, clear `calls` between):**
  - `cubit.setOrientation(ReaderOrientation.portrait)`; `pump()` → last `calls`
    entry == `['DeviceOrientation.portraitUp', 'DeviceOrientation.portraitDown']`.
  - `landscape` → `['DeviceOrientation.landscapeLeft',
    'DeviceOrientation.landscapeRight']`.
  - `auto` → `DeviceOrientation.values` (all four:
    portraitUp/Down, landscapeLeft/Right).
  *(The channel encodes the enum as `'DeviceOrientation.<name>'` strings — assert
  on those.)*

## TC-ORIENT-002 — `dispose` resets orientation to `DeviceOrientation.values` (don't strand the app)

- **Proves:** AC-7A (the reset-on-exit contract already in `dispose`)
- **File:** `reader_orientation_test.dart`
- **Type:** widget
- **Arrange:** push route with the channel mock; `setOrientation(landscape)`;
  `pump()`.
- **Act:** pop the reader (`handlePopRoute` + `pumpAndSettle`) so `dispose` runs.
- **Assert:** the **last** `setPreferredOrientations` call carries all four
  `DeviceOrientation.values` (the reader released its lock so the rest of the app
  rotates freely). Mirrors the existing `dispose` behaviour, retained for the
  enum.

## TC-ORIENT-003 — overlay cycle button reflects + applies state

- **Proves:** AC-7A (the overlay control)
- **File:** `reader_controls_overlay_test.dart` (edit — replaces TC-R6-OVL-003)
- **Type:** widget
- **Arrange:** pump overlay over a real cubit (existing `pumpOverlay`).
- **Act/Assert:** the `reader_action_orientation` button now **cycles** the enum:
  initial `auto` → tap → `portrait` → tap → `landscape` → tap → `auto`. After
  each tap assert `(cubit.state as ReaderLoaded).settings.orientation` advanced
  and `saveForBook` was called. The icon reflects the current state (assert the
  `Icon` differs per state, or a `Key`/tooltip per value). **Update the existing
  TC-R6-OVL-003** which asserted the bool `orientationLock` toggle.

## TC-ORIENT-SHEET-001 — settings sheet 3-way `SegmentedButton<ReaderOrientation>`

- **Proves:** AC-7A (the sheet control)
- **File:** `reading_settings_sheet_test.dart` (new/extend)
- **Type:** widget
- **Arrange:** open the settings sheet over a real cubit; the old
  `SwitchListTile(Key('reader_settings_orientation'))` is **replaced** by a
  `SegmentedButton` (`Key('reader_settings_orientation')`, segments Auto /
  Portrait / Landscape).
- **Act:** tap the "Landscape" segment.
- **Assert:** `cubit`'s `settings.orientation == ReaderOrientation.landscape`;
  the segmented button shows landscape selected. (The old switch test must be
  removed/replaced.)

## TC-ORIENT-LEGACY-001 — codec decodes legacy `'none'`/`'locked'`/unknown → `auto`; round-trips new tokens

- **Proves:** **AC-7C** (the corrected legacy mapping)
- **File:** `reader_settings_store_test.dart` (edit the codec group)
- **Type:** unit
- **Arrange:** call `ReaderSettingsCodec.decode(ResolvedReaderSettings(...,
  orientationLock: <token>))` for each legacy token.
- **Act/Assert:**
  - `orientationLock: 'none'` → `settings.orientation == ReaderOrientation.auto`.
  - `orientationLock: 'locked'` → `ReaderOrientation.auto` (the real sp-r1
    "lock to current" has no faithful enum equivalent — maps to auto).
  - `orientationLock: 'garbage'` (unknown) → `ReaderOrientation.auto`.
  - **New tokens round-trip:** `encode(settings with orientation: portrait)`
    → `orientationLock == 'portrait'`; decode back → `portrait`. Same for
    `landscape` and `auto`. **Encode never emits `'none'`/`'locked'` again**
    (assert the encoded token is one of `{'auto','portrait','landscape'}` for
    every enum value).

## TC-ORIENT-LEGACY-002 — the existing codec round-trip matrix updated to the enum

- **Proves:** AC-7A/7C (carry-forward of the existing exhaustive round-trip)
- **File:** `reader_settings_store_test.dart` (edit)
- **Type:** unit + db
- **Arrange:** the existing "every (palette, family, step, lock) combination
  round-trips" test currently loops `lock in [true,false]` — **change** to loop
  `orientation in ReaderOrientation.values`.
- **Assert:** every `(palette, family, step, orientation)` combination
  round-trips through `encode`/`decode` with `back.orientation == orientation`.
  Also update the store-over-real-DB merge tests: the per-book/global merge of
  `orientation` resolves field-by-field (a per-book `landscape` overrides a
  global `auto`).

## TC-ORIENT-DEVICE — Landscape forces rotation with system auto-rotate OFF (device)

- **Proves:** **AC-7B** (publish gate; not headless)
- **File:** `integration_test/reader_test.dart` (add a test)
- **Type:** device (emulator)
- **Arrange:** launch the real app; import + open a book; set the device's system
  auto-rotate **OFF** (document the adb/emulator step:
  `adb shell settings put system accelerometer_rotation 0`); hold the device
  physically portrait.
- **Act:** in the reader, choose **Landscape** (the segmented button or cycle
  button).
- **Assert:** the reader rotates to landscape anyway (assert the
  `MediaQuery.orientation` inside the reader is `Orientation.landscape`, or the
  rendered canvas width > height). *(Manual/flutter-debugger verification — the
  plan marks this a device release gate, like AC-PERF.)*

---

# Regression / gates

## TC-LAZY — `reader_lazy_build_test.dart` re-pointed at the real `ScrollablePositionedList`

- **Proves:** **AC-NF4** (headless surrogate stays honest) · R-A/R-F structure
- **File:** `reader_lazy_build_test.dart` (**rewrite**)
- **Type:** widget
- **Why:** the current test builds a raw `ListView.builder` and counts
  `built` — it would **not** catch a regression once the reader uses
  `ScrollablePositionedList`. Re-point it at the real reader list.
- **Arrange:** push the real `ReaderScreen` route (mock repos, inline parse) over
  a large doc — build a ~600-paragraph FB2 (the existing in-test builder) so
  `nodes.length > 500`; OR `fb2MultiPage(pages: 40)`.
- **Act:** `pumpAndSettle`.
- **Assert:**
  - The reader renders a `ScrollablePositionedList` (`find.byType(
    ScrollablePositionedList)` `findsOneWidget`), **not** a bare
    `ListView.builder`.
  - Only a small viewport's worth of `Fb2NodeView`s are materialised —
    `find.byType(Fb2NodeView).evaluate().length` `< 100` and
    `< nodes.length` (the lazy-build invariant on the real widget — AC-PERF
    surrogate).
  - `itemCount == nodes.length` (R-F — read off the SPL widget; cross-ref
    TC-DELIM-003).
  - **No growing-jank smoke:** fling-scroll a few times
    (`tester.fling` + `pumpAndSettle` ×3) and assert `tester.takeException()`
    `isNull` and the materialised-node count stays bounded (`< 100`) — the deep
    restore + scroll must not balloon the build window (AC-2C "no growing load
    delay," headless surrogate).
- **Keep** the second existing test (image-heavy smoke) but re-point it at the
  real reader list too (or leave as a node-level smoke — note for the tester).

## Gate G-1 (AC-NF1) — analyze + format + full suite green

- **Type:** CI gate (not a test)
- **Procedure:** `fvm flutter analyze` → **0 issues**; `dart format
  --set-exit-if-changed .` → idempotent; `fvm flutter test` → **all green**
  (709 existing + the new TCs; the **rewritten/edited** files below must compile
  and pass).
- **Note:** the `bloc_test` `isA().having()` chains in `bookshelf_cubit_test.dart`
  carry an `// ignore_for_file: require_trailing_commas` header — keep it when
  extending.

## Gate G-2 (AC-NF3) — `pubspec.lock` diff (hard gate)

- **Type:** Eng gate (not a test)
- **Procedure:**
  1. `git stash`-clean tree; record the **before** lock lines for `analyzer`,
     `test`, `test_api`, `drift`, `drift_dev`:
     `git show HEAD:pubspec.lock` → grep those package stanzas (`version:` lines).
  2. Add `scrollable_positioned_list` to `pubspec.yaml` (pin the resolved
     version, with a pin-rationale comment mirroring the other deps).
  3. `fvm flutter pub get`.
  4. `git diff pubspec.lock` — **assert the `analyzer` / `test` / `test_api` /
     `drift` / `drift_dev` version lines are UNCHANGED.** Only
     `scrollable_positioned_list` (and any genuinely-new transitive of *its* own,
     not the analyzer/test/drift set) may appear.
  5. **If any of those five move → STOP, do not proceed, report.** (This is
     CEO/Eng top-must-fix; the whole drift/analyzer-7 pin rests on it.)

## Gate (AC-NF2) — single-clamp / single-recompute grep tests stay green

- **Type:** existing tests (must remain green) + one assertion
- **Procedure:**
  - `test/core/progress/ac_nf5_grep_test.dart` (TC-R9-GREP-001/002) and
    `habit_engine_grep_test.dart` must stay green after Task 6 lands. Run them
    explicitly post-`markFinished`.
  - **TC-MARKFIN-GREP (optional reinforcement):** a grep test asserting
    `book_repository_impl.dart`'s `markFinished` body contains **no**
    `pagesReadForDay`, no `recomputeBook`, and no `offsetForPage`/`pageForOffset`
    (the offset→page math) — it writes `totalChars`/`totalPages` as literal
    column values only (mirrors `resetReadingProgress`). Pattern: read the source,
    regex the method body, assert absence. *(If the team prefers to rely on the
    existing AC-NF5 grep, skip this — but it's a cheap targeted guard.)*

## Gate (AC-NF4) — device p95-frame, BOTH fixtures

- **Type:** device test (publish gate)
- **File:** `integration_test/reader_test.dart` (edit TC-R9-INT-001)
- **Procedure:** the existing TC-R9-INT-001 flings `fb2Large(approxMb:6)`. **Add
  a second measurement**: a **deep (~80%) bookmark restore** — before opening,
  set the book's `bookmarkOffset` to ~0.8 × `totalChars` (via the repo/DAO), open
  the reader, let the restore land, **then** measure a fling-scroll p95. Assert
  **both** the fresh-open p95 and the deep-restore p95 are `< 16 ms` on the real
  `ScrollablePositionedList`. Reflect the SPL swap in the `find.byType(
  Scrollable)` usage (SPL still exposes a `Scrollable`, so `find.byType(
  Scrollable).first` keeps working — confirm on device).

---

# Existing tests to update (casualty list — UPDATE, do not delete)

The plan pre-agreed these; here is the precise change per file:

| File | Change |
|---|---|
| `test/features/reader/presentation/reader_offset_mapping_test.dart` | **REWRITE** — the two M-1 tests drove the removed render-tree introspection. Replace with TC-NAV-CORRUPT-*, TC-NAV-JUMP-003, TC-NAV-RESTORE-001/002/003 over `ScrollablePositionedList`. Keep the **content-anchored, font-independent** assertion intent (TC-NAV-RESTORE-002). |
| `test/features/reader/presentation/reader_lazy_build_test.dart` | **REWRITE** → TC-LAZY (real SPL, materialised-node bound, itemCount==nodes.length, fling smoke). |
| `test/features/reader/presentation/widgets/reader_controls_overlay_test.dart` | Drop `Key('reader_progress_label')` + `ProgressBar` expectation in TC-R6-OVL-001; **delete** TC-R6-OVL-004 (progress readout removed → covered by TC-BADGE-002); **replace** TC-R6-OVL-003 (bool lock) with TC-ORIENT-003 (3-state cycle). |
| `test/features/reader/presentation/widgets/reader_node_widgets_test.dart` | `SelectableText` → `Text.rich`: update span-reading in TC-R6-NODE-001/002/003/007 (`tester.widget<SelectableText>` → `Text`/`RichText`); add TC-SELECT-TAP-001 (no `SelectableText` in normal mode). |
| `test/features/reader/data/reader_settings_store_test.dart` | `orientationLock` bool → `ReaderOrientation` enum: rewrite the round-trip matrix (TC-ORIENT-LEGACY-002), the night/day + defaults tests keep working (palette unaffected), add TC-ORIENT-LEGACY-001 (legacy `'none'`/`'locked'`/unknown → auto). |
| `test/features/reader/presentation/reader_pop_scope_test.dart` | Extend with TC-NAV-NODIALOG-001/002 (bare-open no-dialog + positive control). The existing C-2 system-back + throwing-write + race tests **stay** (R-E must not break them) — re-run them. |
| `test/features/reader/presentation/cubit/reader_cubit_test.dart` | Extend (not rewrite): add TC-NAV-JUMP-001/002, TC-NAV-TOC-001, TC-NAV-NODIALOG-003, TC-GOTO-001/002/003, TC-ORIENT-CUBIT-001. The existing exit-commit group (TC-R7-EXIT-*) and scroll/jump (TC-R6-CUBIT-002/003) stay green. |
| `test/features/books/presentation/cubit/bookshelf_cubit_test.dart` | Add TC-MARKFIN-CUBIT-001, TC-EDITMETA-CUBIT-001, TC-MARKFIN-NOENTRY-002, and the new cubit methods' delegation. Keep the 8 shelf tests. |
| `test/helpers/mocks.dart` | `MockBookRepository` auto-implements the new `markFinished`/`updateMetadata` (mocktail needs no body); add `registerFallbackValue(ReaderOrientation.auto)` to `registerCommonFallbacks` **iff** §7 passes the enum via `any()`. Per-test `when(()=>repo.markFinished(any())).thenAnswer(...)` / `updateMetadata` wiring at call sites. |
| `test/e2e/fb2_golden_flow_test.dart` | The step-5/step-7 chrome assertions reference the headline, not the removed progress label, so the script itself is unaffected. **Re-run** to confirm the reader still commits via the unchanged `updateCurrentPage` after the SPL swap (it drives the cubit directly, not the widget, so the SPL change is transparent). No edit expected; flag if the fake-doc single-node assumption interacts with page-break/SPL. |
| `integration_test/reader_test.dart` | Edit TC-R9-INT-001 to add the deep-restore p95 measurement (AC-NF4); add TC-ORIENT-DEVICE (AC-7B). Confirm `find.byType(Scrollable).first` still resolves the SPL. |

---

# Test placement rationale

- **Navigation/restore** → `test/features/reader/presentation/` (widget-level,
  drives the real `ReaderScreen`) + `cubit/` (pure stream/flag logic). Mirrors
  the existing split (`reader_offset_mapping_test.dart` vs `reader_cubit_test.dart`).
- **Selection / badge / delimiter / orientation control** → `presentation/
  widgets/` (focused widget tests) + a couple of route-level files for the
  PopScope/SelectionArea integration. Matches `widgets/reader_*_test.dart`.
- **`markFinished` / `updateMetadata`** → `test/features/books/data/` (real-DB
  repo tests, the home of `book_repository_reset_test.dart` /
  `..._import_test.dart`). The backup round-trip → a dedicated `data/` file (the
  backup service is a books-adjacent concern, like `fb2_golden_flow` step 8).
- **Quick-actions menu** → `test/features/books/presentation/widgets/` (next to
  `book_cover_card_test.dart`).
- **Codec/store** → `test/features/reader/data/` (where the codec test lives).
- **Device gates** → `integration_test/` (excluded from headless `flutter test`).

---

# Conflict Analysis

Ran the existing reader/books suites mentally against the planned changes; the
**casualties are exactly the plan's list** (no surprises). Categorised:

### Expected breakage (tests that intentionally change — update, don't delete)
- `reader_offset_mapping_test.dart` (rewrite — coupled to the removed render-tree
  introspection; the AC-2C proof moves to the SPL mechanism).
- `reader_lazy_build_test.dart` (rewrite — must point at the real SPL or it stops
  catching regressions).
- `reader_controls_overlay_test.dart` (progress label + bool-lock assertions
  removed by AC-4A / AC-7A).
- `reader_node_widgets_test.dart` (`SelectableText` → `Text.rich` — AC-1A).
- `reader_settings_store_test.dart` (bool lock → enum — AC-7A/7C).
- These are **behaviour-intended** changes, all pre-listed in the plan's casualty
  table. No conflict with the design.

### Unexpected breakage
- **None at the logic level.** The core math (`ProgressEngine`, `SyntheticPages`,
  `ReadingTracker`) is untouched, so all `core/` tests, the AC-NF5 grep tests, and
  the exit-commit cubit group stay green. `markFinished` mirrors
  `resetReadingProgress` (literal column writes), so AC-NF5 holds.

### One risk to watch (flag, not a blocker) — AC-6D recompute interaction
- **TC-MARKFIN-BACKUP-001 surfaces a real question:** backup import runs
  `ProgressEngine.recomputeBook` from the **entry `endPage` sequence**. A
  `markFinished` book has **zero entries**. The implementer must confirm
  `recomputeBook` (or the import restore) leaves a **no-entries** book's
  `finishedAt`/`currentPage`/`confirmedOffset` **as snapshotted** (it restores
  the book row generically, then recomputes derived fields — with no entries the
  recompute must be a no-op that preserves the row, NOT a reset to
  `currentPage = startPage` / `finishedAt = null`). If `recomputeBook` would
  un-finish a zero-entries book, that is a **design conflict** to resolve
  *before* implementation (options: (a) `markFinished` writes a synthetic
  "finished" entry — rejected by decision 4 / AC-6D "no entry row"; (b) recompute
  must treat "no entries + finished row" as authoritative and preserve it). **The
  test asserts the book stays finished; if it fails, the conflict is in the
  recompute path, and `flutter-developer` must make the import preserve a
  finished-no-entries book without fabricating an entry.** This is the single
  place where AC-6D's "no entry" and backup's "recompute from entries" can
  collide — called out so it's designed, not discovered.

### Verdict: **CLEAR** (no implementation-strategy rethink required)
All breakage is the expected, pre-agreed casualty set. The one risk (AC-6D ×
recompute) is a **contract to pin during implementation**, not a flaw in the
plan — the test makes it explicit so it can't be missed. No alternative approach
needed.

---

# Coverage Impact (expected)

- **New behaviour fully covered:** navigation/restore (the blocker) gets the
  strongest battery — system-back, background, ×N opens, jump-vs-confirm, the
  R-A top-item rule, the R-C bare-open guard, the R-B suppression. `markFinished`
  gets repo + idempotency + atomicity + no-entry + no-stats-bump + backup
  round-trip. Orientation gets codec + cubit + page-apply (channel mock) +
  legacy decode.
- **Pure-engine coverage unchanged at 100%** (`ProgressEngine`/`SyntheticPages`/
  `ReadingTracker`/`Fb2Parser` are not modified).
- **Two device gates remain device-only** (AC-7B, AC-NF4) — same deferral shape
  as the shipped AC-PERF gate.
- **Net:** the reader's *navigation/exit* paths go from "unit + a few widget
  tests" to a hardened regression wall around the publish blocker; the books repo
  gains two new write-path methods each with full happy/edge/atomic coverage.
