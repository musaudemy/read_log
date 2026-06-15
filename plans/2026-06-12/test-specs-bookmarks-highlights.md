# Test Specs — Epic C: Bookmarks & Highlights (`bookmarks-highlights.md`)

> **Mode:** Test-first / contract specs. These are the acceptance contracts the
> `flutter-developer` implements **to**, and the `flutter-tester` realises. They
> define behaviour, not implementation. Tests come first; code second.
>
> **Plan:** `plans/2026-06-12/bookmarks-highlights.md` (AC-C1…AC-C7, AC-NF +
> ADR-C1…C6, stages C-S1/C-S1b/C-S2/C-S3/C-S4). **Highlight editing, typed notes,
> overlap-merge, underline/strike, export, cross-book search are OUT of scope** —
> no TC below specs them. **Highlights over verse/table/footnote/image are
> deferred (C-HIGH-1)** — those nodes can be bookmarked but NOT colored in v1.
> **Toolchain:** `fvm flutter test` (headless), `fvm flutter test
> integration_test` (device-only gates). Tests mirror `lib/` under `test/`.

---

## 0. Conventions every TC below inherits (read once)

These match the existing reader suite (`reader_cubit_test.dart`,
`reader_pop_scope_test.dart`, `reader_offset_mapping_test.dart`,
`app_database_migration_test.dart`, `snapshot_test.dart`) — follow them verbatim
so the new tests drop into the established harness.

- **Mocks** (`test/helpers/mocks.dart`): `MockReaderRepository`,
  `MockReaderSettingsStore`, `MockBookRepository`, `MockReaderControlsStore` +
  `stubbedControlsStore()` (mocktail). Call `setUpAll(registerCommonFallbacks)`
  once. A **new** `MockBookmarksRepository` (mocktail over the
  `BookmarksRepository` interface) is added to `mocks.dart`; if any
  `when(...).thenAnswer(...)` ever passes a `UserBookmark` or `Highlight` via
  `any()`, register fallbacks (`registerFallbackValue(_fallbackUserBookmark)` /
  `registerFallbackValue(_fallbackHighlight)`) in `registerCommonFallbacks`. The
  watch streams (`watchBookmarks`/`watchHighlights`) are simulated with
  test-owned `StreamController`s so live updates + re-subscription are
  deterministic (mirror `settingsCtrl`/`_controlsSub`).
- **Pure layer first** — `modelOffsetForContentOffset`,
  `globalRangeFromNode`, `applyHighlights`, the `Fb2Node.textLength` accessor,
  and `paletteColor(colorId, palette)` are **pure** (no Drift, no
  `DateTime.now()`; `applyHighlights`/`paletteColor` touch only Flutter
  `InlineSpan`/`Color` value types, no pump). Their tests are plain `test(...)`
  with no widget pump (mirrors `synthetic_pages_test.dart`). `UserBookmark` /
  `Highlight` value objects are `Equatable`.
- **Fake clock** — `createdAt` on a bookmark/highlight comes from an **injected
  clock** (`DateTime Function() clock`), never a hidden `DateTime.now()` in cubit
  logic, so list-ordering / last-used-color specs are deterministic (mirror the
  reader cubit's bookmark-throttle clock).
- **Fake parse runner** — never spawn a real isolate headlessly. Use the inline
  `parseRunner: (b, {required timeout}) async => document` / `okRunner` variant
  (see `reader_cubit_test.dart`).
- **Driving the real `ReaderScreen`** in a `testWidgets` — push it as a real
  `MaterialPageRoute` (see `reader_pop_scope_test.dart::pumpReaderRoute` /
  `reader_offset_mapping_test.dart`) so `PopScope`, `Focus`, `HardwareKeyboard`,
  `SelectionArea`, and the new `SelectionListener` per-node wrappers behave as in
  production. Drive **real** system back via `tester.binding.handlePopRoute()`.
- **Selection harness (NEW)** — the S2 spike + selection-mode specs need to
  **programmatically** produce a known selection across ≥2 nodes without a real
  pointer drag. A new `test/helpers/selection_harness.dart` exposes
  `selectRangeAcrossNodes(tester, startNodeKey, startLocal, endNodeKey, endLocal)`
  that synthesizes the selection (drives the `SelectableRegion` /
  `SelectionListenerNotifier` so each node's local `SelectedContentRange` is
  produced), plus `capturedGlobalRange(tester)` reading back the
  `ReaderSelectionTracker`'s aggregated `(startOffset, endOffset, isCollapsed)`
  and `selectedText`. It is the single place the selection mechanics live so the
  spike + the bar specs reuse it.
- **Real DB** for DAO/migration/store/backup specs — `newTestDatabase()`
  (`db_harness.dart`); migration specs follow the `v4_schema.dart` /
  `app_database_migration_test.dart` fixture pattern (hand-rolled prior-version
  DDL on a **temp file**, then open the real `AppDatabase`). A **new**
  `test/helpers/v5_schema.dart` fixture (frozen schemaVersion-5 DDL:
  books/entries/habits/reader_settings/reader_controls, **no** bookmarks/
  highlights) is added.
- **`ReaderLoaded`** gains `bookmarks: List<UserBookmark>` and
  `highlights: List<Highlight>` (both `Equatable` props); a non-loaded state has
  neither. The default reader-cubit builder in existing tests must still
  construct (the bookmarks repo is wired with empty-stream defaults via the new
  mock).

**Key invariants no test may violate:**
1. The offset translator (`modelOffsetForContentOffset`) lives in **exactly one**
   file, **beside `inlineSpan`** (`reader_node_view.dart`) — TC-C-GREP-001. The
   selection capture and the highlight render share that one translator.
2. `Books.bookmarkOffset` / `Books.confirmedOffset` (resume/progress) are **never
   written** by any bookmark/highlight path — TC-C-CUBIT-009 / AC-C7.
3. A bookmark/highlight jump reuses the existing `jumpToOffset` seam
   (`isJump: true`, `_programmaticJump` guard) — it can **never** advance
   confirmed progress — TC-C-CUBIT-008. Epic C adds **no** new progress math
   (AC-NF5 single-clamp/single-recompute greps stay green — TC-C-REG-003).
4. `UserBookmark` is the domain type name (ADR-C3) — **never** `Bookmark`
   (which would conflate with `Books.bookmarkOffset`). Asserted by grep
   TC-C-GREP-002.

---

## Summary tables

### New / edited test files

| Test File | Type | Covers | New TCs |
|---|---|---|---|
| `test/core/fb2/fb2_node_text_length_test.dart` *(new)* | unit | textLength accessor (S3) | 4 |
| `test/features/reader/presentation/widgets/model_offset_mapping_test.dart` *(new)* | unit | C-CRIT-1 placeholder-aware translator | 8 |
| `test/features/reader/presentation/widgets/apply_highlights_test.dart` *(new)* | unit | S3 `applyHighlights` span-split | 9 |
| `test/features/reader/domain/highlight_palette_test.dart` *(new)* | unit | S4 palette / colorId | 3 |
| `test/core/database/bookmarks_dao_test.dart` *(new)* | db | S1 DAO read/write/order/cascade | 5 |
| `test/core/database/app_database_migration_test.dart` | migration | S1 v5→v6 | extend — 3 |
| `test/features/reader/data/bookmarks_repository_test.dart` *(new)* | unit+db | S1 repo row↔domain map | 4 |
| `test/features/reader/presentation/cubit/reader_cubit_bookmarks_test.dart` *(new)* | bloc | S1/S1b/S2/S4 cubit methods | 11 |
| `test/features/reader/presentation/reader_selection_capture_test.dart` *(new)* | widget | **C-S2 SPIKE-GATE** + capture | 5 |
| `test/features/reader/presentation/widgets/reader_selection_bar_test.dart` *(new)* | widget | S2 selection-mode top bar | 6 |
| `test/features/reader/presentation/reader_highlight_render_test.dart` *(new)* | widget | S3 render on open/scroll | 5 |
| `test/features/reader/presentation/widgets/reader_bookmarks_sheet_test.dart` *(new)* | widget | S1b/S4 sheet list/jump/delete | 7 |
| `test/features/reader/presentation/widgets/reader_controls_overlay_test.dart` | widget | S1b/S4 bar buttons | edit — 3 |
| `test/features/backup/data/backup_service_bookmarks_test.dart` *(new)* | db+backup | AC-NF round-trip | 2 |
| `test/core/backup/snapshot_test.dart` | unit+db | AC-NF (TC-R8-SNAP-004) | confirm — 1 |
| `test/core/reader_bookmarks_grep_test.dart` *(new)* | grep | AC-NF single-translator / naming / interface | 3 |
| `test/helpers/mocks.dart` | — | (support) | add `MockBookmarksRepository` + fallbacks |
| `test/helpers/v5_schema.dart` *(new)* | — | (fixture) | frozen v5 DDL |
| `test/helpers/selection_harness.dart` *(new)* | — | (helper) | selection driver + range reader |
| `integration_test/reader_test.dart` | device | AC-NF p95-frame + R-C6 handles | add — 2 |

### Regression suites that MUST stay green (hard gates — AC-NF publish-blocker)

| Suite | Why it gates Epic C |
|---|---|
| `test/features/reader/presentation/reader_pop_scope_test.dart` | exit-commit / system-back path must NOT regress (the selection-mode back branch now exits selection via the **new** bar; bookmarks/highlights add no new commit and don't intercept the system back). |
| `test/features/reader/presentation/reader_offset_mapping_test.dart` | restore / jump / confirmed-monotonic must NOT regress (a bookmark/highlight jump is an `isJump` navigation; it never confirms — same guard as TOC). |
| `test/core/progress/ac_nf5_grep_test.dart` (TC-R9-GREP-001/002) | single clamp / single recompute — Epic C adds **no** new math. |
| `test/features/reader/data/reader_settings_store_test.dart` + Epic A's `reader_controls_dispatch_grep_test.dart` | the cubit interface-seam greps stay green; `BookmarksRepository` is a *third* interface seam, never a concrete import in the cubit. |
| Existing `reader_node_view` / `reader_lazy_build_test.dart` golden+lazy specs | the run-split `applyHighlights` must leave the **no-highlight** path byte-identical (allocation-free early return) so the existing inline-span/lazy specs stay green. |

---

# C-S1 — Data spine: schema v6 + DAOs + domain + repo + cubit wiring

> Files under test: `core/database/tables.dart` (new `Bookmarks` + `Highlights`
> tables), `core/database/app_database.dart` (`schemaVersion 6` + `if (from < 6)`
> step), `core/database/daos/bookmarks_dao.dart` + `highlights_dao.dart`,
> `core/di/locator.dart`, `features/reader/domain/{user_bookmark,highlight,
> bookmarks_repository}.dart`, `features/reader/data/bookmarks_repository_impl.dart`,
> `core/fb2/fb2_document.dart` (`textLength` accessor), `reader_cubit.dart`.
>
> **Contract:** `Bookmarks(id PK, bookId→Books CASCADE, charOffset int, title
> text, createdAt dateTime)`; `Highlights(id PK, bookId→Books CASCADE, startOffset
> int, endOffset int [start<end], colorId int [0..3], snippet text, createdAt
> dateTime)`. DAOs expose `watchForBook(bookId)` (ordered by
> `charOffset`/`startOffset` then `createdAt`), `insert`, `deleteById`. The repo
> maps rows ↔ `UserBookmark`/`Highlight`. v5→v6 is additive + non-destructive.

## TC-C-NODE-001 — `textLength` equals run-text length for prose paragraph/heading

- **Proves:** S3 prelude (a node's char span is well-defined for the render math)
- **File:** `fb2_node_text_length_test.dart`
- **Type:** unit
- **Given:** an `Fb2Paragraph` with runs `['the ', 'quick'(emphasis), ' fox']`
  and an `Fb2Heading` with runs `['Chapter ', 'I'(strong)]`.
- **When:** reading `node.textLength`.
- **Then:** each equals `node.text.length` (the concatenated run text length:
  paragraph → `13`, heading → `9`); it is consistent with the existing
  char-counting that produced `charOffset` (so `[charOffset, charOffset +
  textLength)` is exactly the node's char span).

## TC-C-NODE-002 — `textLength` is 0 for an image node

- **Proves:** S3 (image counts 0 chars — bookmark/highlight math must not shift on it)
- **File:** `fb2_node_text_length_test.dart`
- **Type:** unit
- **Given:** an `Fb2Image` (with and without a caption).
- **When:** reading `textLength`.
- **Then:** `0` in both cases — the caption is decorative chrome, NOT char-counted
  (mirrors the AC-NF2 offset golden: an image stays a 0-char node).

## TC-C-NODE-003 — `textLength` covers verse / table / footnote run-text

- **Proves:** S3 (the non-prose roles have a defined char span so a bookmark over
  them resolves — even though they don't RENDER a highlight, C-HIGH-1)
- **File:** `fb2_node_text_length_test.dart`
- **Type:** unit
- **Given:** an `Fb2Verse` (two stanzas, known lines), an `Fb2Table` (known
  rows/cells), an `Fb2Footnote` (marker + noteText).
- **When:** reading `textLength`.
- **Then:** each equals the same total the char-counter used to advance the next
  node's `charOffset` (assert against the value `Fb2Parser` actually assigned —
  e.g. by parsing a fixture and checking `nodes[i+1].charOffset - nodes[i].charOffset
  == nodes[i].textLength` for every node). *(Pins `textLength` to the ONE
  char-counting definition; a drift here would mis-place every highlight after
  the node.)*

## TC-C-NODE-004 — the node char-span tiles the book with no gap/overlap

- **Proves:** S3 (global span well-formedness — the highlight overlap math relies on it)
- **File:** `fb2_node_text_length_test.dart`
- **Type:** unit
- **Given:** a parsed multi-node fixture (`fb2MultiPage(...)`).
- **When:** walking `nodes` in order.
- **Then:** for every adjacent pair, `nodes[i].charOffset + nodes[i].textLength ==
  nodes[i+1].charOffset` (contiguous, no gap, no overlap); the last node's end ==
  `document.totalChars`. *(So `[node.charOffset, node.charOffset+textLength)`
  partitions `[0, totalChars)` — the precondition for `applyHighlights`'s overlap
  intersection.)*

## TC-C-DAO-001 — `BookmarksDao` insert + `watchForBook` reads back, ordered by offset

- **Proves:** S1 (DAO read/write + ordering)
- **File:** `bookmarks_dao_test.dart`
- **Type:** db (real in-memory Drift via `newTestDatabase()`)
- **Given:** a book row inserted; `bookmarksDao` over the same DB.
- **When:** `insert` three bookmarks at `charOffset` 5000, 100, 2000 (out of
  order), then `watchForBook(bookId).first`.
- **Then:** the read-back list has all three for that book, **ordered by
  `charOffset` ascending** (100, 2000, 5000); each round-trips `title`/`createdAt`
  exactly. A bookmark for a *different* book is NOT returned.

## TC-C-DAO-002 — `HighlightsDao` insert + `watchForBook` ordered; start<end persisted

- **Proves:** S1 (highlights DAO read/write + ordering + the start<end shape)
- **File:** `bookmarks_dao_test.dart`
- **Type:** db
- **Given:** a book row; `highlightsDao`.
- **When:** `insert` highlights `(start:2000,end:2050,colorId:1)`,
  `(start:100,end:140,colorId:0)`, then `watchForBook`.
- **Then:** both returned ordered by `startOffset` ascending; `endOffset`,
  `colorId`, `snippet`, `createdAt` round-trip exactly; `colorId` stays in `0..3`.

## TC-C-DAO-003 — `watchForBook` re-emits on every insert/delete (reactive)

- **Proves:** S1 (live stream — the cubit watches it)
- **File:** `bookmarks_dao_test.dart`
- **Type:** db
- **Given:** subscribe to `bookmarksDao.watchForBook(bookId)`.
- **When:** `insert` one, then `deleteById` it.
- **Then:** the stream emits `[] → [one] → []` in order (collect via
  `emitsInOrder` / a captured list) — a live add/remove drives the sheet + render
  without a re-open.

## TC-C-DAO-004 — `deleteById` removes exactly one row, leaves siblings

- **Proves:** S1 (delete granularity)
- **File:** `bookmarks_dao_test.dart`
- **Type:** db
- **Given:** three bookmarks inserted (ids known).
- **When:** `deleteById(middleId)`.
- **Then:** `watchForBook` yields the other two unchanged; `COUNT(*) == 2`; the
  deleted id is gone. Same assertion repeated for `highlightsDao.deleteById`.

## TC-C-DAO-005 — deleting a Book CASCADE-deletes its bookmarks + highlights

- **Proves:** S1 (the cascade FK — no orphan rows when a book is removed)
- **File:** `bookmarks_dao_test.dart`
- **Type:** db (`PRAGMA foreign_keys = ON` — `newTestDatabase` enables it via `beforeOpen`)
- **Given:** a book with ≥2 bookmarks + ≥2 highlights, and a *second* book with
  its own bookmarks/highlights.
- **When:** delete the first book (`bookDao` delete).
- **Then:** the first book's bookmarks + highlights are gone (`watchForBook`
  empty / `COUNT(*) == 0`); the **second** book's rows are untouched. *(Pins the
  `→ Books cascade` declared in the table — a regression would orphan rows
  forever.)*

## TC-C-MIG-001 — v5→v6 creates `bookmarks` + `highlights`; prior data preserved

- **Proves:** S1 · AC-NF (additive, non-destructive migration)
- **File:** `app_database_migration_test.dart` (extend — add a v5→v6 group,
  follow the `v4_schema.dart` pattern; a **new** `test/helpers/v5_schema.dart`
  fixture is added)
- **Type:** migration (temp-file DB, hand-rolled v5 DDL → open real `AppDatabase`
  at `schemaVersion 6`)
- **Given:** a v5 database file (schemaVersion 5 — books/entries/habits/
  reader_settings/**reader_controls**, **no** bookmarks/highlights), seeded with
  ≥1 book + ≥1 reading entry + a per-book reader_settings row + the
  reader_controls row.
- **When:** constructing the real `AppDatabase` on the same file (triggers
  `onUpgrade(from: 5, to: 6)`).
- **Then:** `bookmarks` and `highlights` tables now **exist** (queryable, no
  throw); the seeded books / entries / habits / reader_settings / reader_controls
  rows are **all intact** (count + key fields unchanged); `PRAGMA foreign_keys`
  still ON; `schemaVersion == 6`. *(Mirror the TC-R1-MIG-* / v4→v5 additive proof.)*

## TC-C-MIG-002 — the migration inserts NO bookmark/highlight rows (empty new tables)

- **Proves:** S1 (the migration only creates tables — no fabricated rows)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** the just-migrated v6 DB from TC-C-MIG-001.
- **When:** `SELECT COUNT(*) FROM bookmarks` and `… FROM highlights` immediately
  post-migration.
- **Then:** both counts are **0** — a fresh upgrade starts with no user bookmarks/
  highlights (they appear only when the user creates them).

## TC-C-MIG-003 — `Books.bookmarkOffset`/`confirmedOffset` survive the migration unchanged

- **Proves:** AC-C7 (the resume/progress columns are untouched by the v6 step)
- **File:** `app_database_migration_test.dart`
- **Type:** migration
- **Given:** a v5 book seeded with a **non-zero** `bookmarkOffset` (e.g. 4200) and
  `confirmedOffset` (e.g. 3000).
- **When:** migrate v5→v6.
- **Then:** that book's `bookmarkOffset == 4200` and `confirmedOffset == 3000`
  post-migration (byte-for-byte) — the multi-bookmark feature is a separate table
  and the v6 migration never writes the single resume/progress offsets.

## TC-C-REPO-001 — repo maps a Drift row → `UserBookmark` value object

- **Proves:** S1 (row↔domain mapping; domain has no Drift import)
- **File:** `bookmarks_repository_test.dart`
- **Type:** unit+db (real DAO over `newTestDatabase()`)
- **Given:** a `bookmarks` row inserted (`charOffset 2000`, `title 'Page 2'`,
  known `createdAt`).
- **When:** `repository.watchBookmarks(bookId).first`.
- **Then:** yields a `UserBookmark(id, bookId, charOffset:2000, title:'Page 2',
  createdAt)` whose fields equal the row; the returned type is the **domain**
  `UserBookmark` (not a Drift `BookmarkRow`).

## TC-C-REPO-002 — repo maps a Drift row → `Highlight` value object

- **Proves:** S1 (highlight row↔domain mapping)
- **File:** `bookmarks_repository_test.dart`
- **Type:** unit+db
- **Given:** a `highlights` row (`start 2000`, `end 2050`, `colorId 2`,
  `snippet 'quick brown'`, `createdAt`).
- **When:** `repository.watchHighlights(bookId).first`.
- **Then:** yields a `Highlight(id, bookId, startOffset:2000, endOffset:2050,
  colorId:2, snippet:'quick brown', createdAt)` whose fields equal the row.

## TC-C-REPO-003 — `addBookmark`/`addHighlight`/`delete*` round-trip through the DAO

- **Proves:** S1 (write path — repo → DAO)
- **File:** `bookmarks_repository_test.dart`
- **Type:** unit+db
- **Given:** the repo over a real DAO; subscribe to `watchBookmarks`/`watchHighlights`.
- **When:** `addBookmark(bookId, charOffset, title)`, then `addHighlight(bookId,
  start, end, colorId, snippet)`, then `deleteBookmark(id)` / `deleteHighlight(id)`.
- **Then:** each add re-emits the new value on the matching watch stream; each
  delete re-emits the list without it. The repo never touches `bookDao` /
  `Books.*` (verify no `Books` write occurs — count/columns unchanged).

## TC-C-REPO-004 — the cubit references the repository INTERFACE, never the impl (grep)

- **Proves:** AC-NF · ADR-C3 (interface seam, mirrors the settings/controls greps)
- **File:** `bookmarks_repository_test.dart` (grep sub-test) **or** folded into
  `reader_bookmarks_grep_test.dart`
- **Type:** grep
- **Given:** the production sources `reader_cubit.dart`, `reader_page.dart`.
- **When:** scanning their imports/usages.
- **Then:** none imports `bookmarks_repository_impl.dart` or names the concrete
  `BookmarksRepositoryImpl` (only `BookmarksRepository`). *(A concrete import in
  the cubit/page fails this — same guard shape as the existing reader-settings/
  controls-store interface tests.)*

---

# C-S1/S1b/S2/S4 — `ReaderCubit` bookmark + highlight wiring (state + methods)

> Files under test: `features/reader/presentation/cubit/reader_cubit.dart`
> (a `bookmarksRepository`; on `open(bookId)` subscribe `watchBookmarks` +
> `watchHighlights` → `ReaderLoaded.bookmarks`/`.highlights`, cancel in `close`;
> methods `bookmarkCurrentPage()`, `bookmarkSelection(range)`, `addHighlight(range,
> colorId)`, `deleteBookmark(id)`, `deleteHighlight(id)`,
> `jumpToBookmark`/`jumpToHighlight`; the derived `lastUsedColor`).
>
> **Contract:** every list method re-emits `ReaderLoaded` with updated
> `bookmarks`/`highlights`; jumps reuse the `jumpToOffset` seam (`isJump:true`,
> `_programmaticJump` guard); `lastUsedColor` is **derived** from the most recent
> highlight (default `0`/yellow when none); no bookmark path writes `Books.*`.

## TC-C-CUBIT-001 — `open` subscribes both watch streams → `ReaderLoaded` carries them

- **Proves:** AC-C1/AC-C2/AC-C6 (the state surface) · S1
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc (`blocTest`; fake parse runner; mock repos; test-owned
  `bookmarksCtrl`/`highlightsCtrl`)
- **Given:** `bookmarksRepository.watchBookmarks(any())` → `bookmarksCtrl.stream`,
  `watchHighlights(any())` → `highlightsCtrl.stream`.
- **When:** `open(book.id)` completes (parse OK); then push `[bm1]` onto
  `bookmarksCtrl` and `[hl1]` onto `highlightsCtrl`.
- **Then:** the resulting `ReaderLoaded` first has `bookmarks: []`/`highlights: []`,
  then re-emits `bookmarks: [bm1]`, then `highlights: [hl1]` — each push is a live
  re-emit (no re-open), state stays `ReaderLoaded`.

## TC-C-CUBIT-002 — `bookmarkCurrentPage()` adds a bookmark at the current offset, label "Page N"

- **Proves:** AC-C1 (page bookmark — offset = current, auto-label)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** the reader open, scrolled so the current char offset → page `N`
  (e.g. offset 3000, pageSize 1500 → page index 2 → "Page 3" per the label
  formula the plan documents).
- **When:** `bookmarkCurrentPage()`.
- **Then:** `bookmarksRepository.addBookmark` is called **once** with
  `charOffset == currentCharOffset` and `title == "Page N"` (the documented
  1-based label); no `Books.*` write; `confirmedOffset`/`bookmarkOffset` of the
  book unchanged.

## TC-C-CUBIT-003 — `bookmarkSelection(range)` stores at the selection START, label = snippet

- **Proves:** AC-C3 (selection bookmark — offset = range.start, label = snippet)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** a captured global range `(startOffset:2000, endOffset:2030,
  selectedText:'the quick brown fox …')`.
- **When:** `bookmarkSelection(range)`.
- **Then:** `addBookmark` is called once with `charOffset == 2000` (the **start**,
  not end) and `title == ` the snippet (the selected text, possibly truncated to a
  documented cap); never the page-N label.

## TC-C-CUBIT-004 — `addHighlight(range, colorId)` persists the highlight with snippet

- **Proves:** AC-C2 (create highlight from a selection)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** a captured range `(start:2000, end:2050, selectedText:'quick brown')`
  and `colorId = 1` (green).
- **When:** `addHighlight(range, 1)`.
- **Then:** `addHighlight` is called once with `startOffset:2000`,
  `endOffset:2050` (start<end), `colorId:1`, `snippet:'quick brown'`; the live
  `highlights` re-emit includes it.

## TC-C-CUBIT-005 — a collapsed / empty selection does NOT create a bookmark or highlight

- **Proves:** AC-C2/C3/C5 (actions act only on a non-empty selection)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** a collapsed range (`startOffset == endOffset`, `isCollapsed:true`).
- **When:** `bookmarkSelection(range)` and `addHighlight(range, 0)`.
- **Then:** neither `addBookmark` nor `addHighlight` is called (a no-op);
  no exception. *(The bar enables these only when non-empty — TC-C-BAR-004 —
  but the cubit also guards.)*

## TC-C-CUBIT-006 — `deleteBookmark(id)` / `deleteHighlight(id)` route to the repo

- **Proves:** AC-C6 (delete)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** the reader open with `bookmarks:[bm1,bm2]`, `highlights:[hl1]`.
- **When:** `deleteBookmark(bm1.id)` then `deleteHighlight(hl1.id)`.
- **Then:** `repository.deleteBookmark(bm1.id)` and `deleteHighlight(hl1.id)` each
  called once; the live re-emit drops the deleted item.

## TC-C-CUBIT-007 — `lastUsedColor` is derived from the most recent highlight (default yellow)

- **Proves:** AC-C2 · ADR-C4 (last-used color derived, no extra column)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** (a) `highlights: []`; (b) `highlights:[hl(colorId:0,createdAt:t1),
  hl(colorId:2,createdAt:t2>t1)]`.
- **When:** reading `state.lastUsedColor` (or the cubit getter the bar consumes).
- **Then:** (a) `0` (yellow default — no highlight yet); (b) `2` (the **most
  recent** by `createdAt`, NOT list-order if they differ) — the derivation reads
  the latest highlight's `colorId`, never a persisted column.

## TC-C-CUBIT-008 — `jumpToBookmark`/`jumpToHighlight` reuse `jumpToOffset` (isJump, never confirms)

- **Proves:** AC-C1/C3/C6 · AC-NF (jump = navigation, confirmed never rises)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** the reader open; a `confirmedOffset` baseline captured; a bookmark at
  `charOffset 6000` (ahead) and one at `1000` (behind).
- **When:** `jumpToBookmark(aheadBm)` then `jumpToBookmark(behindBm)` (and
  `jumpToHighlight(hl)`).
- **Then:** each emits a `jumpRequests` event with the target offset and a
  `ReaderPageChange(isJump:true)`; the `_programmaticJump` guard is set so the
  landing position report does **not** advance confirmed; `confirmedOffset` is
  **unchanged** after the ahead-jump (it never rises from a jump) — identical
  semantics to a TOC jump (cross-ref `reader_offset_mapping_test.dart`
  TC-NAV-JUMP-*).

## TC-C-CUBIT-009 — NO bookmark/highlight path writes `Books.bookmarkOffset`/`confirmedOffset`

- **Proves:** **AC-C7** (the resume/progress columns are inviolate — a regression contract)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc (over a real `BookRepository` spy OR `MockBookRepository`
  asserting no-call)
- **Given:** the reader open with a non-zero seeded `bookmarkOffset`/
  `confirmedOffset` on the `ReaderBook`.
- **When:** exercise the FULL bookmark/highlight surface:
  `bookmarkCurrentPage`, `bookmarkSelection`, `addHighlight`, `deleteBookmark`,
  `deleteHighlight`, `jumpToBookmark`, `jumpToHighlight`.
- **Then:** `bookRepository.updateCurrentPage` / any `Books.*` mutation is **never
  invoked by these calls** (the only writer of `confirmedOffset`/`bookmarkOffset`
  stays the normal scroll/exit-commit path); `verifyNever` on every book-write
  method across the whole sequence. *(The single most important regression gate of
  the epic — bookmarks must never disturb resume/progress.)*

## TC-C-CUBIT-010 — `close()` cancels both bookmark/highlight subscriptions (no leak)

- **Proves:** S1 (lifecycle — mirror `_settingsSub`/`_controlsSub` cancel)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** the reader open with both streams subscribed.
- **When:** `close()` the cubit, then push onto `bookmarksCtrl`/`highlightsCtrl`.
- **Then:** no state is emitted after close (`expectLater(... emitsDone)` /
  no-emission); the controllers can be closed without "stream listened after
  cubit closed" errors — both subs were cancelled in `close`.

## TC-C-CUBIT-011 — opening a SECOND book re-subscribes to that book's streams (no stale/stacked subs)

- **Proves:** S1 (re-subscription hygiene — mirror the settings re-sub pattern)
- **File:** `reader_cubit_bookmarks_test.dart`
- **Type:** bloc
- **Given:** `open(bookA)` with `watchBookmarks(bookA)` → ctrlA; then `open(bookB)`
  with `watchBookmarks(bookB)` → ctrlB.
- **When:** push onto ctrlA **after** the second open.
- **Then:** the post-second-open ctrlA push is **ignored** (the cubit cancelled
  the bookA sub before subscribing bookB); only ctrlB pushes update state. No
  stacking (each open cancels the prior sub first).

---

# C-S2 — Selection capture + the C-CRIT-1 placeholder-aware translator (THE GATE)

> Files under test: a pure `modelOffsetForContentOffset(runs, contentOffset,
> {required suppressIndent})` + `globalRangeFromNode(node, localRange)` living
> **beside `inlineSpan`** in `reader_node_view.dart`; a `ReaderSelectionTracker`
> (presentation) aggregating per-node `SelectionListenerNotifier`s into a global
> `(startOffset, endOffset, isCollapsed)` + reconstructed `selectedText`.
>
> **Contract (C-CRIT-1):** the SDK's `SelectedContentRange` offset counts
> `WidgetSpan`s — the first-line-indent box (`SizedBox` WidgetSpan = **0 model
> chars**) and each sup/sub script (`WidgetSpan` = **its text length** model
> chars) — while a `TextSpan` = **its text length**. The translator walks the
> **same** spans `inlineSpan` builds and converts an SDK content-offset → a local
> model-offset; `+ node.charOffset` gives the global offset.

## TC-C-MAP-001 — plain paragraph, no indent, single TextSpan: content-offset == model-offset

- **Proves:** AC-C4 / C-CRIT-1 (the baseline — no placeholders to skew)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** runs `['the quick brown fox']` (one plain run), `suppressIndent: true`
  (an opening paragraph — no leading indent WidgetSpan).
- **When:** `modelOffsetForContentOffset(runs, contentOffset, suppressIndent:true)`
  for content-offsets `0`, `4`, `19` (end).
- **Then:** returns `0`, `4`, `19` respectively (content == model when there are
  zero WidgetSpans); `globalRangeFromNode(node, (4,9))` → `(node.charOffset+4,
  node.charOffset+9)`.

## TC-C-MAP-002 — first-line indent present: the indent WidgetSpan counts 0 model chars

- **Proves:** **AC-C4 / C-CRIT-1** (the make-or-break — indent box is 0 model chars)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** runs `['the quick brown fox']`, `suppressIndent: false` (a leading
  indent `WidgetSpan(SizedBox)` precedes the body — exactly what `_ParagraphView`
  builds, `reader_node_view.dart:306-313`). The SDK content layout therefore has
  **one** leading placeholder before char `t`.
- **When:** `modelOffsetForContentOffset(runs, contentOffset, suppressIndent:false)`
  for the SDK content-offset that lands on the first letter (content-offset `1`,
  i.e. **after** the indent placeholder) and on the 5th letter (content-offset `5`).
- **Then:** returns model-offset `0` and `4` respectively — the indent placeholder
  is subtracted (0 model chars); selecting the very first letter `t` yields global
  `node.charOffset + 0`, **not** `+1`. *(Pre-fix, treating the indent box as 1
  content char would shift EVERY offset in every indented paragraph by one — the
  primary C-CRIT-1 failure.)*

## TC-C-MAP-003 — a sup/sub WidgetSpan counts its TEXT LENGTH model chars

- **Proves:** **AC-C4 / C-CRIT-1** (sup/sub = its text length, not 1, not 0)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** runs `['H', '2'(subscript), 'O and more']`, `suppressIndent: true`.
  The middle run is a `WidgetSpan` (per `_scriptSpan`) wrapping the text `'2'`
  (length 1 — but a multi-char sup like `'th'` is length 2).
- **When:** `modelOffsetForContentOffset` for content-offsets spanning before /
  inside / after the script run; repeat with a **2-char** superscript `'th'`.
- **Then:** the script `WidgetSpan` contributes **exactly its text length** model
  chars (1 for `'2'`, 2 for `'th'`); a content-offset landing after the script
  maps to a model-offset that has counted those chars (so `'O'` after `'H2'` maps
  to model-offset 2). *(A sup/sub is a WidgetSpan in content space but real,
  char-counted text in model space — it must count its length, unlike the indent
  box.)*

## TC-C-MAP-004 — multi-run paragraph (emphasis/strong/code as TextSpans) sums lengths

- **Proves:** AC-C4 / C-CRIT-1 (the common case — styled runs are TextSpans of their length)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** runs `['the ', 'quick'(emphasis), ' ', 'brown'(strong), ' fox']`,
  `suppressIndent: true` (all TextSpans — emphasis/strong/code render as
  `TextSpan`, not WidgetSpans).
- **When:** `modelOffsetForContentOffset` at content-offsets at each run boundary
  (`4`, `9`, `10`, `15`, `19`).
- **Then:** content-offset == model-offset at each (no placeholders), proving the
  walk accumulates `TextSpan` lengths run-by-run; `globalRangeFromNode(node,
  (4,9))` selects exactly `'quick'`.

## TC-C-MAP-005 — indent + sup/sub combined: both rules apply in one node

- **Proves:** **AC-C4 / C-CRIT-1** (composition — the realistic worst case)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** runs `['E = mc', '2'(superscript), ' exactly']`,
  `suppressIndent: false` (leading indent WidgetSpan **and** a script WidgetSpan
  in the same node).
- **When:** `modelOffsetForContentOffset` for the content-offset landing on the
  space before `exactly`.
- **Then:** the indent contributes **0** model chars and the script contributes
  **1**, so the returned model-offset equals `'E = mc2'.length` (= 7); `+
  node.charOffset` is the correct global offset. *(Both placeholder rules must be
  applied in one walk — getting one right but not the other still corrupts the
  offset.)*

## TC-C-MAP-006 — boundary content-offsets: 0 and node end clamp correctly

- **Proves:** AC-C4 / C-CRIT-1 (edge robustness — start/end of node)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** an indented multi-run node from TC-C-MAP-004 (`suppressIndent:false`).
- **When:** content-offset `0` (the absolute start, AT the indent placeholder) and
  the maximum content-offset (one past the last char).
- **Then:** content-offset `0` → model-offset `0` (start of the model text, the
  indent placeholder maps to the text start, never negative); the max content-
  offset → model-offset `== node.textLength`; never throws, never returns a
  negative or > `textLength` value. *(The selection's start can sit exactly on the
  indent box — it must resolve to model-offset 0, not −1.)*

## TC-C-MAP-007 — `globalRangeFromNode` adds `charOffset` and orders start ≤ end

- **Proves:** AC-C4 (the global composition + normalization)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** a node with `charOffset == 5000`, runs from TC-C-MAP-004, a local
  `SelectedContentRange` whose content-offsets are `(9, 4)` (end before start —
  a backwards drag).
- **When:** `globalRangeFromNode(node, range)`.
- **Then:** returns a normalized `(startOffset:5004, endOffset:5009)` (start ≤ end,
  both `+ charOffset`); a backwards drag yields the same span as a forward one
  over the same chars.

## TC-C-MAP-008 — the translator is the SAME walk `inlineSpan` builds (no drift)

- **Proves:** **AC-C4 / C-CRIT-1** · AC-NF (the two helpers can never diverge)
- **File:** `model_offset_mapping_test.dart`
- **Type:** unit
- **Given:** a node's runs + `suppressIndent` flag.
- **When:** building `inlineSpan(...)` and counting its placeholder span sequence
  (indent box + each sup/sub) versus the placeholder sequence
  `modelOffsetForContentOffset` walks.
- **Then:** the placeholder positions/lengths the translator assumes match the
  spans `inlineSpan` actually emits exactly (same count, same per-span model-char
  contribution: indent 0, script = text length, TextSpan = length). *(This is the
  behavioural half of the single-source grep TC-C-GREP-001 — proves the render and
  the capture share one span model.)*

---

# C-S2 SPIKE-GATE — selection across ≥2 nodes captures the correct GLOBAL range

> **THIS GATE BLOCKS ALL C-S2 UI WORK.** Per the plan, no selection-mode bar / no
> selection-bar tests are built until this is green. It proves the per-node
> `SelectionListener` → global-range mapping works against the real installed
> 3.35.7 SDK over a lazy `ScrollablePositionedList`, end-to-end (capture, not the
> pure translator alone).
>
> Files under test: `reader_node_view.dart` (each node's `Text.rich` wrapped in a
> `SelectionListener` tied to a per-node `SelectionListenerNotifier`),
> `ReaderSelectionTracker` (aggregates per-node notifiers → global range +
> reconstructed text), `reader_page.dart` `SelectionArea` (selection mode).

## TC-C-SPIKE-001 — a known selection spanning ≥2 nodes yields exact global (start,end) [GATE]

- **Proves:** **AC-C4** · R-C1 / R-C7 (the crux — placeholder-aware, multi-node)
- **File:** `reader_selection_capture_test.dart`
- **Type:** widget (real `ReaderScreen` route, selection mode on; the new
  `selection_harness.dart`)
- **Given:** a multi-node fixture where node `i` ends at a known global offset and
  node `i+1` starts there (`fb2MultiPage`); both indented prose paragraphs (so the
  indent WidgetSpan is present and MUST be skipped). Known target: from
  model-offset `Xi` in node `i` to model-offset `Yj` in node `i+1`.
- **When:** `selectRangeAcrossNodes(tester, nodeKey(i), localStart, nodeKey(i+1),
  localEnd)`, then `capturedGlobalRange(tester)`.
- **Then:** the captured global `startOffset == nodes[i].charOffset + Xi` and
  `endOffset == nodes[i+1].charOffset + Yj` **exactly** — the node with a range
  and the **smallest** charOffset gives the start, the **largest** gives the end;
  the indent placeholders in both nodes are skipped (placeholder-aware). `isCollapsed
  == false`. *(If this fails, the whole selection feature is unbuildable — it is
  the make-or-break gate.)*

## TC-C-SPIKE-002 — lazy-SPL-safe: off-screen nodes do NOT shift the captured range [GATE]

- **Proves:** **AC-C4** · R-C1 (lazy-list independence — no global content accumulation)
- **File:** `reader_selection_capture_test.dart`
- **Type:** widget
- **Given:** a long book (so most nodes are NEVER built by the lazy
  `ScrollablePositionedList`); scroll to the middle; select a known range there.
- **When:** capture the global range; then scroll up/down (building/disposing
  other nodes) and re-read.
- **Then:** the captured `(start,end)` is computed from the selected nodes' own
  `charOffset` and is **identical** regardless of how many off-screen nodes exist
  or were ever built — each node maps independently (no global content-offset
  accumulation across the list). *(A substring-search or list-wide-content-offset
  approach would silently depend on which nodes were built — this rejects it.)*

## TC-C-SPIKE-003 — a REPEATED phrase maps to the ACTUAL selected instance, not a guess [GATE]

- **Proves:** **AC-C4** (repeat-phrase-proof — the explicit AC-C4 clause)
- **File:** `reader_selection_capture_test.dart`
- **Type:** widget
- **Given:** a fixture where the identical phrase (e.g. `'the end'`) appears in
  node 2 (global ~1500) and node 9 (global ~6000).
- **When:** select the phrase in the **second** occurrence (node 9) via the harness.
- **Then:** the captured global range is at node 9's offset (~6000), NOT node 2's
  (~1500) — the offset comes from the actual selected node's `charOffset` + local
  range, **never** a `text.indexOf(phrase)` substring guess that would resolve to
  the first match.

## TC-C-SPIKE-004 — the reconstructed `selectedText` matches the node model (not the clipboard)

- **Proves:** AC-C4/C5 (selected text rebuilt from the node runs, for the copy /
  snippet)
- **File:** `reader_selection_capture_test.dart`
- **Type:** widget
- **Given:** a selection spanning two nodes including a styled run (emphasis) and
  the first-line indent of the second node.
- **When:** read `tracker.selectedText`.
- **Then:** it equals the concatenated MODEL text of the selected span (run text
  across the nodes), with the indent placeholder contributing **no** character
  (it is a `SizedBox`, not whitespace) — proving the text is reconstructed from
  the `Fb2InlineRun` model, not scraped from the clipboard or a whitespace indent.

## TC-C-SPIKE-005 — a single-node, single-run selection captures correctly (the simple case)

- **Proves:** AC-C4 (the common single-node selection — regression floor)
- **File:** `reader_selection_capture_test.dart`
- **Type:** widget
- **Given:** select `'quick'` within one indented prose paragraph (node with
  `charOffset 3000`, `'quick'` at local model-offset 4..9).
- **When:** capture.
- **Then:** global `(3004, 3009)`; the indent WidgetSpan skipped; exactly that one
  node reports a range (the others report none).

---

# C-S2 — Selection-mode top bar (replaces `_SelectingTextBar`)

> Files under test: `reader_page.dart` — the `_SelectingTextBar` (`~1345`) is
> **replaced** by a real selection-mode top bar `← back · [copy] · [highlight ▾] ·
> [add-bookmark]`; `SelectionArea(contextMenuBuilder: (_,__) =>
> const SizedBox.shrink())` (`~1062`) suppresses the floating toolbar.
>
> **Contract:** back exits selection mode; copy puts the reconstructed selected
> text on the clipboard; highlight → `addHighlight(range, lastUsedColor)` + a
> 4-swatch row; add-bookmark → `bookmarkSelection(range)`; actions are enabled
> ONLY when the tracked selection is non-empty; the default floating selection
> toolbar never appears; the drag selection handles still work (R-C6 — device).

## TC-C-BAR-001 — the selection-mode bar shows back · copy · highlight · add-bookmark

- **Proves:** AC-C5 (the bar surface; the slim `_SelectingTextBar` is gone)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget (real route, `selectionMode == true`)
- **Given:** the reader in selection mode.
- **When:** inspecting the bar by key:
  `Key('reader_selection_back')`, `Key('reader_selection_copy')`,
  `Key('reader_selection_highlight')`, `Key('reader_selection_bookmark')`.
- **Then:** each is `findsOneWidget`; the old `Key('reader_selecting_bar')`
  (`_SelectingTextBar`) is **absent** (`findsNothing`).

## TC-C-BAR-002 — back exits selection mode (returns to reading)

- **Proves:** AC-C5 (back = exit selection)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget
- **Given:** the reader in selection mode with an active selection.
- **When:** tap `Key('reader_selection_back')`.
- **Then:** `state.selectionMode == false` (back to reading mode); the selection
  is cleared; this does **not** run the exit-commit / pop path (cross-ref
  `reader_pop_scope_test.dart` — exiting selection is NOT leaving the reader).

## TC-C-BAR-003 — copy puts the reconstructed selected text on the clipboard

- **Proves:** AC-C5 (copy from our bar; the floating menu's copy is replaced)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget (mock the `Clipboard` platform channel —
  `SystemChannels.platform` `Clipboard.setData` handler captures the value)
- **Given:** a captured selection with known `selectedText` (from the harness).
- **When:** tap `Key('reader_selection_copy')`.
- **Then:** `Clipboard.setData` is invoked once with the **reconstructed** node-
  model text (TC-C-SPIKE-004's value), not an empty / whitespace-indent string.

## TC-C-BAR-004 — actions are DISABLED on an empty selection, enabled when non-empty

- **Proves:** AC-C5 (act only on the current non-empty selection)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget
- **Given:** selection mode entered but nothing selected yet (collapsed).
- **When:** inspect the copy/highlight/add-bookmark buttons; then make a selection.
- **Then:** with no selection the three action buttons are disabled (no `onTap`
  effect — tapping copy/highlight/bookmark does nothing, `verifyNever` on the
  cubit); once a non-empty selection exists they enable and tapping fires the
  matching cubit method.

## TC-C-BAR-005 — highlight applies last-used color + a 4-swatch row recolors

- **Proves:** AC-C2/C5 · ADR-C4 (tap = last-used; swatches switch)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget (cubit over mock repo; `lastUsedColor` seeded)
- **Given:** a non-empty selection; `lastUsedColor == 2` (blue) seeded via a prior
  highlight in state.
- **When:** tap `Key('reader_selection_highlight')`; then open the swatch row and
  pick yellow (colorId 0).
- **Then:** the first tap calls `addHighlight(range, 2)` (the last-used color);
  picking a swatch calls `addHighlight(range, 0)` (or recolors per the design) —
  the swatch row exposes **exactly 4** colors (yellow/green/blue/pink, colorId
  0..3, asserted present).

## TC-C-BAR-006 — the default floating selection toolbar is suppressed

- **Proves:** **AC-C5** · R-C5 (no floating menu — actions live on the bar)
- **File:** `reader_selection_bar_test.dart`
- **Type:** widget
- **Given:** the reader in selection mode; make a selection that would normally
  pop the platform `AdaptiveTextSelectionToolbar`.
- **When:** pump after the selection.
- **Then:** no `AdaptiveTextSelectionToolbar` / context-menu widget is in the tree
  (`find.byType(AdaptiveTextSelectionToolbar)` → `findsNothing`), because
  `SelectionArea.contextMenuBuilder` returns `SizedBox.shrink()`. *(The drag
  selection-handle survival is the on-device gate TC-C-DEVICE-002 — the headless
  test can only assert the menu absence.)*

---

# C-S3 — Highlight rendering (`applyHighlights`; prose roles only — C-HIGH-1)

> Files under test: a pure `applyHighlights(runs, nodeBase, highlights) → List<
> InlineSpan>` beside `inlineSpan` in `reader_node_view.dart`. For each rendered
> **prose** node (body/heading/cite/epigraph/subtitle/textAuthor), it walks the
> runs, splits any run straddling a highlight boundary, and sets
> `backgroundColor: paletteColor(colorId, palette)` on the inside pieces — leaving
> emphasis/strong/code styles + the sup/sub + first-line-indent `WidgetSpan`s
> intact. **Allocation-free no-highlight path:** zero overlap → return the existing
> `inlineSpan` output unchanged.
>
> **Contract:** highlights RENDER only on prose roles; verse/table/footnote/image
> never render a colored highlight (but can be bookmarked). `nodeBase ==
> node.charOffset`; an overlap is `[h.start, h.end) ∩ [nodeBase, nodeBase +
> textLength)`.

## TC-C-HL-001 — no overlapping highlight → identical spans (allocation-free early return)

- **Proves:** AC-C2 · R-C3 (zero per-frame cost for a book with no highlights)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** a prose node's runs + an empty `highlights` list (and, separately,
  highlights that all fall **outside** `[nodeBase, nodeBase+textLength)`).
- **When:** `applyHighlights(runs, nodeBase, highlights)`.
- **Then:** the returned spans are **identical** to plain `inlineSpan(runs,...)`
  (same structure, no `backgroundColor` anywhere) — and the early-return path is
  taken (assert `identical(...)` on the span the no-highlight branch returns, OR
  that no new `TextSpan` allocation/split occurred). *(A book with zero highlights
  pays ZERO added cost.)*

## TC-C-HL-002 — a highlight fully inside one run sets backgroundColor on the inside piece

- **Proves:** AC-C2 (the basic single-run highlight)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** one run `'the quick brown fox'` at `nodeBase 0`; a highlight
  `(start:4, end:9, colorId:0)` (over `'quick'`).
- **When:** `applyHighlights`.
- **Then:** the run splits into three pieces `'the '` / `'quick'` / `' brown fox'`;
  only the middle carries `backgroundColor == paletteColor(0, palette)`; the outer
  pieces carry no background; concatenated text is unchanged.

## TC-C-HL-003 — a highlight straddling a run boundary splits both runs

- **Proves:** AC-C2 · R-C2 (run-straddling split)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** runs `['the ', 'quick'(emphasis), ' brown fox']`; a highlight
  `(start:2, end:9, colorId:1)` (covers `'e quick'` — crosses into the emphasis run).
- **When:** `applyHighlights`.
- **Then:** the plain run splits at 2, the emphasis run is fully inside the
  highlight; the highlighted pieces carry `backgroundColor` **and** the emphasis
  piece **keeps its italic style** (background composes with emphasis); the
  un-highlighted tail keeps no background.

## TC-C-HL-004 — a highlight spanning multiple runs colors all covered runs

- **Proves:** AC-C2 (multi-run highlight composes with emphasis/strong/code)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** runs `['a ', 'bold'(strong), ' and ', 'code'(code), ' end']`; a
  highlight `(start:2, end:13, colorId:2)` (covers `'bold and code'`).
- **When:** `applyHighlights`.
- **Then:** the strong run, the plain `' and '` run, and the code run each carry
  `backgroundColor == paletteColor(2,palette)` while **retaining** their own
  strong/plain/code styles; the leading `'a '` and trailing `' end'` carry none.

## TC-C-HL-005 — a full-node highlight colors every run; partial-overlap clips to the node

- **Proves:** AC-C2 (full-node + partial-overlap clamping)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** a node `[nodeBase 1000, textLength 20)`; (a) a highlight exactly
  `(1000, 1020)`; (b) a highlight `(990, 1010)` that starts BEFORE the node and
  ends inside it.
- **When:** `applyHighlights`.
- **Then:** (a) every run carries the background; (b) only `[1000, 1010)` local →
  `[0,10)` is colored (the overlap clipped to `[nodeBase, nodeBase+textLength)` —
  the part of the highlight in the **previous** node is this node's concern not
  at all). No negative/out-of-range index; concatenated text unchanged.

## TC-C-HL-006 — overlapping highlights / adjacency: deterministic, no double-paint crash

- **Proves:** AC-C2 (robustness — v1 has no merge, but must not crash)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** two highlights on one node that touch/overlap: `(0,10,colorId:0)` and
  `(5,15,colorId:1)`.
- **When:** `applyHighlights`.
- **Then:** the result is deterministic and total (every char gets at most the
  documented winning color — e.g. later/most-recent wins, per the design),
  splits are well-formed, no exception, concatenated text unchanged. *(Overlap
  MERGE is out of scope — this only pins "doesn't crash / deterministic".)*

## TC-C-HL-007 — the sup/sub + first-line-indent WidgetSpans are left untouched

- **Proves:** AC-C2 · R-C2 (don't disturb placeholders — they aren't TextSpans)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** an indented node `['E = mc', '2'(superscript), ' done']` with a
  highlight covering the script region.
- **When:** `applyHighlights`.
- **Then:** the leading indent `WidgetSpan(SizedBox)` and the `_scriptSpan`
  `WidgetSpan` are **structurally unchanged** (still `WidgetSpan`s, same child) —
  `backgroundColor` is applied only on adjacent `TextSpan` pieces, never by
  rewriting a `WidgetSpan` (a `WidgetSpan` can't carry a text background; touching
  it would break the baseline-shift/justify layout).

## TC-C-HL-008 — verse/table/footnote/image nodes render NO highlight (C-HIGH-1)

- **Proves:** AC-C2 · C-HIGH-1 (prose-only render; non-prose can be bookmarked but not colored)
- **File:** `apply_highlights_test.dart`
- **Type:** unit
- **Given:** an `Fb2Verse` / `Fb2Table` / `Fb2Footnote` / `Fb2Image` node with a
  highlight whose offsets fall inside that node's char span.
- **When:** rendering that node's view (the dispatch in `reader_node_view`).
- **Then:** **no** `backgroundColor` is applied for these roles (the highlight
  render is confined to the prose-paragraph/heading path) — the node renders
  exactly as it does today. *(The bookmark over the same range is still allowed —
  see TC-C-CUBIT-003; only the colored RENDER is deferred for non-prose.)*

## TC-C-HL-009 — `applyHighlights` lives beside `inlineSpan` and shares the translator (grep cross-ref)

- **Proves:** AC-NF (single render/capture span model — cross-ref TC-C-GREP-001)
- **File:** `apply_highlights_test.dart` (behavioural) + `reader_bookmarks_grep_test.dart`
- **Type:** unit + grep
- **Given:** the production `reader_node_view.dart`.
- **When:** building a highlighted node and comparing its placeholder span
  sequence to `modelOffsetForContentOffset`'s assumed sequence.
- **Then:** both use the same indent-0 / script-length / TextSpan-length model
  (so a highlight's split boundaries align with the offsets the capture produced
  — render and capture can never disagree).

---

# C-S3 — Highlight render integration (load on open + re-render on scroll)

> Files under test: `reader_node_view.dart` consuming `state.highlights`,
> `reader_page.dart` passing the node's overlapping highlights into the item
> builder. Highlights load on open and re-render (span rebuild only) on scroll.

## TC-C-RENDER-001 — a persisted highlight renders as a colored background on open

- **Proves:** AC-C2 (persist → render on reopen)
- **File:** `reader_highlight_render_test.dart`
- **Type:** widget (real route; `highlights:[hl over a known on-screen node]`
  seeded via the watch stream)
- **Given:** the reader open at a page whose node has a highlight `(start,end,
  colorId)`.
- **When:** pump the screen.
- **Then:** the highlighted span renders with `backgroundColor ==
  paletteColor(colorId, palette)` (find the `RichText`/`Text.rich` for that node
  and assert a `TextSpan` child carries the expected background); the rest of the
  node carries none.

## TC-C-RENDER-002 — adding a highlight live re-renders without a re-open

- **Proves:** AC-C2 (live render on the watch re-emit)
- **File:** `reader_highlight_render_test.dart`
- **Type:** widget
- **Given:** the reader open, the target node visible, no highlight yet.
- **When:** push a new highlight onto the `highlightsCtrl` (simulating
  `addHighlight`) and `pump()`.
- **Then:** the target node now shows the colored background (the span rebuilt
  from the re-emitted `state.highlights`) — no route push / re-open needed.

## TC-C-RENDER-003 — a highlight survives a scroll away and back (lazy rebuild)

- **Proves:** AC-C2 · R-C3 (re-render on scroll is a pure span rebuild)
- **File:** `reader_highlight_render_test.dart`
- **Type:** widget
- **Given:** a highlight on a node; the reader scrolled so the node leaves the
  lazy window then returns.
- **When:** scroll away (node disposed) then back (node rebuilt).
- **Then:** the node re-renders with its highlight intact (the builder recomputes
  the overlap from `state.highlights` for the on-screen node each build) — the
  highlight is not lost when the node is recycled.

## TC-C-RENDER-004 — a book with ZERO highlights renders byte-identically to pre-epic

- **Proves:** AC-NF · R-C3 (the no-highlight allocation-free path holds at the widget level)
- **File:** `reader_highlight_render_test.dart`
- **Type:** widget (regression-style)
- **Given:** the reader open with `highlights: []`.
- **When:** pump and inspect a prose node's span tree.
- **Then:** the span tree matches the pre-epic `inlineSpan` output (no
  `backgroundColor` introduced anywhere) — the existing `reader_node_view` /
  `reader_lazy_build_test.dart` golden expectations still hold (cross-ref: those
  suites must stay green).

## TC-C-RENDER-005 — a highlight over a styled run renders background + style together

- **Proves:** AC-C2 (mixed inline styles still render correctly — the explicit AC-C2 clause)
- **File:** `reader_highlight_render_test.dart`
- **Type:** widget
- **Given:** the reader open; a node with an emphasis run that is highlighted.
- **When:** pump.
- **Then:** the emphasis piece renders **both** italic **and** the highlight
  `backgroundColor` (the style + background compose); a non-highlighted emphasis
  run elsewhere stays italic with no background.

---

# C-S1b/S4 — Bookmarks sheet + reading-bar buttons + palette

> Files under test: `features/reader/presentation/widgets/reader_bookmarks_sheet.dart`
> (mirror `showReaderTocSheet` — two sections: Bookmarks + Highlights; tap →
> close + `jumpToOffset`; swipe/trailing-delete; combined empty state),
> `reader_controls_overlay.dart` (a **bookmarks** icon opening the sheet + a
> **create-bookmark** icon → `bookmarkCurrentPage()`),
> `features/reader/domain/highlight_palette.dart` (`HighlightColor` enum +
> `paletteColor(colorId, palette)`).

## TC-C-PAL-001 — the palette has exactly 4 colors (yellow/green/blue/pink), colorId 0..3

- **Proves:** AC-C2 · ADR-C4 (4-color fixed palette)
- **File:** `highlight_palette_test.dart`
- **Type:** unit
- **Given:** the `HighlightColor` enum / palette.
- **When:** reading its values.
- **Then:** exactly **4** entries indexed `0..3`; names map to yellow(0)/green(1)/
  blue(2)/pink(3) (the documented order — the swatch row + color dots + last-used
  derivation all depend on this index order).

## TC-C-PAL-002 — `paletteColor(colorId, palette)` is day/night aware (single color source)

- **Proves:** AC-C2 · ADR-C2 (one color source, theme-aware)
- **File:** `highlight_palette_test.dart`
- **Type:** unit
- **Given:** a day `ReadingThemeColors` and a night one.
- **When:** `paletteColor(colorId, dayPalette)` vs `paletteColor(colorId,
  nightPalette)` for each `colorId 0..3`.
- **Then:** each returns a tokens-backed color (from `reading_theme.dart`, never a
  raw literal); the day and night variants differ for the same colorId (the
  highlight stays legible on a dark background). It is the **single** source the
  swatch row, the color dots, AND the render all call.

## TC-C-PAL-003 — an out-of-range colorId clamps/falls back safely (never throws)

- **Proves:** AC-C2 (robustness — a corrupt/forward colorId can't crash the render)
- **File:** `highlight_palette_test.dart`
- **Type:** unit
- **Given:** `colorId == -1`, `4`, `99`.
- **When:** `paletteColor`.
- **Then:** returns a defined fallback color (e.g. clamps to 0..3 / yellow), never
  throws — a backup from a future build with a 5th color degrades, not crashes.

## TC-C-SHEET-001 — the sheet lists bookmarks + highlights in two sections

- **Proves:** AC-C6 (the sheet surface)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget (pump the sheet over a cubit with seeded
  `bookmarks`/`highlights`, mirror the TOC-sheet pump)
- **Given:** state with 2 bookmarks (labels "Page 2", "the quick…") and 2
  highlights (snippets + color dots, colorId 0 and 2).
- **When:** open the sheet.
- **Then:** a **Bookmarks** section lists the 2 bookmark labels; a **Highlights**
  section lists the 2 snippets each with a color **dot** rendered via
  `paletteColor` (assert the dot color matches the colorId); both sections present.

## TC-C-SHEET-002 — tapping a bookmark closes the sheet and jumps to its offset

- **Proves:** AC-C1/C3/C6 (tap-to-jump)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget
- **Given:** the sheet open; a bookmark at `charOffset 6000`.
- **When:** tap that bookmark row.
- **Then:** the sheet closes (`Navigator.pop`) and `cubit.jumpToBookmark` (→
  `jumpToOffset(6000)`) is called once; a `jumpRequests` event for 6000 is emitted
  (cross-ref TC-C-CUBIT-008 — the jump never advances confirmed).

## TC-C-SHEET-003 — tapping a highlight jumps to its start offset

- **Proves:** AC-C6 (highlight jump)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget
- **Given:** a highlight `(start:2000,end:2050)` in the sheet.
- **When:** tap it.
- **Then:** the sheet closes and `jumpToHighlight` (→ `jumpToOffset(2000)`, the
  **start**) is called once.

## TC-C-SHEET-004 — swipe-to-delete removes a bookmark / highlight

- **Proves:** AC-C6 (swipe delete)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget (`Dismissible` swipe via `tester.drag` / `fling`)
- **Given:** the sheet with 2 bookmarks + 1 highlight.
- **When:** swipe-dismiss the first bookmark, then the highlight.
- **Then:** `cubit.deleteBookmark(bm1.id)` then `deleteHighlight(hl1.id)` each
  called once; the live re-emit drops the row from the list (the sheet rebuilds
  from `state.bookmarks`/`.highlights`).

## TC-C-SHEET-005 — empty state shows when there are no bookmarks AND no highlights

- **Proves:** AC-C6 (combined empty state)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget
- **Given:** state with `bookmarks: []` and `highlights: []`.
- **When:** open the sheet.
- **Then:** a single combined empty-state message is shown (e.g. "No bookmarks or
  highlights yet"); no section list rows; no crash.

## TC-C-SHEET-006 — the sheet rebuilds live when a bookmark is added/removed underneath it

- **Proves:** AC-C6 (live sheet — watch-driven)
- **File:** `reader_bookmarks_sheet_test.dart`
- **Type:** widget
- **Given:** the sheet open with 1 bookmark.
- **When:** push a second bookmark onto the watch stream while the sheet is open.
- **Then:** the sheet shows 2 rows without re-opening (it reads `state.bookmarks`).

## TC-C-SHEET-007 — the sheet is reached ONLY via the dedicated bookmarks button (owner's choice)

- **Proves:** AC-C6 (the dedicated-button entry path)
- **File:** `reader_bookmarks_sheet_test.dart` + `reader_controls_overlay_test.dart`
- **Type:** widget
- **Given:** the reading-mode overlay visible.
- **When:** tap `Key('reader_action_bookmarks')` on the bar.
- **Then:** the bookmarks sheet opens; no OTHER affordance (e.g. the TOC sheet,
  the settings sheet) contains a bookmarks list (the sheet is its own dedicated
  surface).

## TC-C-OVL-001 — the reading bar adds a bookmarks button and a create-bookmark button

- **Proves:** AC-C1/C6 (the two new bar icons — S4)
- **File:** `reader_controls_overlay_test.dart` (edit — add expectations)
- **Type:** widget
- **Given:** the overlay visible (existing `pumpOverlay`).
- **When:** search for `Key('reader_action_bookmarks')` and
  `Key('reader_action_add_bookmark')`.
- **Then:** both `findsOneWidget`; tapping bookmarks opens the sheet; tapping
  add-bookmark calls `cubit.bookmarkCurrentPage()` once. The existing Epic-A bar
  actions (back/day-night/TOC/settings) are still present (no capability lost).

## TC-C-OVL-002 — create-bookmark shows a brief confirmation, does not leave reading

- **Proves:** AC-C1 (the "bookmark this page" affordance — non-disruptive)
- **File:** `reader_controls_overlay_test.dart`
- **Type:** widget
- **Given:** the overlay visible.
- **When:** tap `Key('reader_action_add_bookmark')`.
- **Then:** `bookmarkCurrentPage()` runs; a brief confirmation (SnackBar/toast) is
  shown; the reader stays on the page (no navigation, no exit-commit) — adding a
  page bookmark is a low-friction in-place action.

## TC-C-OVL-003 — narrow width: the new bar buttons spill into the overflow without dropping

- **Proves:** AC-C6 (responsive — mirror Epic A's TC-A-BAR-005)
- **File:** `reader_controls_overlay_test.dart`
- **Type:** widget (narrow `MediaQuery`)
- **Given:** the overlay at a narrow width with the new bookmarks/add-bookmark
  icons added.
- **When:** the bar can't fit all actions inline.
- **Then:** an overflow (⋮) hosts the spill-over (bookmarks/add-bookmark still
  reachable) — no action silently dropped.

---

# Backup / schema-coverage (AC-NF)

> Files under test: `core/backup/snapshot.dart` (generic — auto-includes the new
> `bookmarks` + `highlights` tables), `features/backup/data/backup_service.dart`
> (export/import). **No denylist entry** for the new tables (user bookmarks/
> highlights ARE worth restoring, unlike device-local reminders).

## TC-C-BACKUP-001 — export→import round-trips bookmarks + highlights

- **Proves:** **AC-NF** (backup fidelity for the new tables)
- **File:** `backup_service_bookmarks_test.dart`
- **Type:** db + backup (real `BackupService` over `newTestDatabase()` +
  `BookFileStore` over a temp dir — follow `backup_service_v3_test.dart` /
  `fb2_golden_flow_test.dart` step 8 wiring)
- **Given:** a DB seeded with a book + ≥2 bookmarks + ≥2 highlights (non-default
  offsets/colors/snippets/titles).
- **When:** `service.exportToBytes()` → wipe → `service.importFromBytes(zip)`.
- **Then:** the restored `bookmarks` and `highlights` rows equal the seeded ones
  exactly (every column: offsets, colorId, snippet, title, createdAt) — generic
  snapshot ⇒ no backup-code change needed.

## TC-C-BACKUP-002 — a CASCADE on a restored book still holds (FK intact post-import)

- **Proves:** AC-NF (the cascade FK survives the restore — no orphan/broken FK)
- **File:** `backup_service_bookmarks_test.dart`
- **Type:** db + backup
- **Given:** export from a DB with a book + its bookmarks/highlights; import into a
  fresh DB.
- **When:** after import, delete the restored book.
- **Then:** its bookmarks/highlights cascade-delete (the FK + `ON DELETE CASCADE`
  were recreated by the schema, not just the rows) — `COUNT(*) == 0` for both;
  a second book's rows (if any) untouched.

## TC-C-SNAP-004 — schema-coverage guard stays green: new tables auto-included, NO denylist

- **Proves:** **AC-NF** (TC-R8-SNAP-004 keeps passing with the new tables)
- **File:** `test/core/backup/snapshot_test.dart` (confirm — the existing guard
  iterates `db.allTables` against `DatabaseSnapshot.denylistedColumns`)
- **Type:** unit+db
- **Given:** the real `AppDatabase` at schemaVersion 6 (includes `bookmarks` +
  `highlights`), seeded sparsely so the dump has a row for each.
- **When:** running the existing TC-R8-SNAP-004 assertion (every live column of
  every `db.allTables` table is either snapshotted or denylisted).
- **Then:** it passes with **no** new denylist entry — every `bookmarks` /
  `highlights` column flows through the generic snapshot automatically. *(If a
  column were silently dropped this fails — exactly the guard we want.)*

---

# Grep / single-source gates (AC-NF · ADR-C1/C3)

## TC-C-GREP-001 — exactly ONE placeholder-aware offset translator (beside `inlineSpan`)

- **Proves:** **AC-NF** · C-CRIT-1 (the single translator — render + capture share it)
- **File:** `test/core/reader_bookmarks_grep_test.dart` (new; follow the
  `ac_nf5_grep_test.dart` source-reading pattern)
- **Type:** grep
- **Given:** all `.dart` files under `lib/` (excluding `*.g.dart`).
- **When:** counting files defining `modelOffsetForContentOffset(` and
  `applyHighlights(`.
- **Then:** each is **defined in exactly one** file, and that file is
  `lib/features/reader/presentation/widgets/reader_node_view.dart` (beside
  `inlineSpan`). No second copy of the content→model offset walk exists in
  `reader_page.dart`, the tracker, or the cubit. *(A duplicated translator would
  let capture and render drift — the C-CRIT-1 failure mode.)*

## TC-C-GREP-002 — the domain type is `UserBookmark`, never `Bookmark` (no conflation)

- **Proves:** **AC-NF** · ADR-C3 (the resume-offset can never be conflated with the multi-bookmark feature)
- **File:** `test/core/reader_bookmarks_grep_test.dart`
- **Type:** grep
- **Given:** all `.dart` files under `lib/features/reader/` and the new domain/data
  bookmark files (excluding `*.g.dart` Drift `BookmarkRow` generated names).
- **When:** scanning for a hand-written domain class named exactly `Bookmark`
  (the value object), and for `UserBookmark`.
- **Then:** the domain value type is `UserBookmark` (present); there is **no**
  domain class `Bookmark` (the only `Bookmark*` token allowed is the Drift-
  generated `BookmarkRow`/`BookmarksCompanion` and the `Books.bookmarkOffset`
  column) — so the resume offset and the user-bookmark feature stay textually
  distinct.

## TC-C-GREP-003 — cubit/page reference the `BookmarksRepository` INTERFACE only

- **Proves:** AC-NF · ADR-C3 (interface seam — no concrete repo import leaks)
- **File:** `test/core/reader_bookmarks_grep_test.dart`
- **Type:** grep
- **Given:** `reader_cubit.dart`, `reader_page.dart`.
- **When:** scanning imports.
- **Then:** neither imports `bookmarks_repository_impl.dart`; they reference only
  `BookmarksRepository` (cross-ref TC-C-REPO-004).

---

# Regression hard gates (AC-NF — publish-blocker)

> Epic C must add **no** regression to restore / jump / exit-commit. These existing
> suites MUST be re-run and stay green; they are cited verbatim as the AC-NF gate.

## TC-C-REG-001 — restore / jump / confirmed-monotonic suite stays green

- **Proves:** **AC-NF** (no regression to restore/jump)
- **File:** `test/features/reader/presentation/reader_offset_mapping_test.dart`
  (existing — re-run, no edit expected)
- **Type:** widget (regression)
- **Given:** Epic C landed (bookmark/highlight jumps, the new selection bar, the
  per-node `SelectionListener` wrappers).
- **When:** running the full `reader_offset_mapping` suite (TC-NAV-CORRUPT-*,
  TC-NAV-JUMP-*, TC-NAV-RESTORE-*).
- **Then:** all green — a `jumpToBookmark`/`jumpToHighlight` is an `isJump`
  navigation (the `_programmaticJump` guard fires, confirmed never advances), the
  top-visible-item rule is unchanged, and wrapping each node's `Text.rich` in a
  `SelectionListener` did not change the restore/jump confirmed semantics.

## TC-C-REG-002 — exit-commit / system-back PopScope suite stays green

- **Proves:** **AC-NF** (no regression to exit-commit; the selection-mode back now exits via the new bar)
- **File:** `test/features/reader/presentation/reader_pop_scope_test.dart`
  (existing — re-run; may need a minor edit where the old `_SelectingTextBar` /
  selection-mode back branch is asserted, since the bar was replaced)
- **Type:** widget (regression)
- **Given:** Epic C landed (the slim selecting bar replaced by the selection-mode
  top bar; bookmarks/highlights add no commit).
- **When:** running the full PopScope suite (system-back commit, throwing write,
  race, selection-mode back branch).
- **Then:** all green — `updateCurrentPage` still runs exactly once on the commit
  path, the resume bookmark still flushes, and the selection bar's back exits
  selection (does NOT pop the route / commit). Bookmark/highlight paths add **no**
  new commit and never intercept the system back.

## TC-C-REG-003 — single-clamp / single-recompute greps stay green (no new math)

- **Proves:** **AC-NF** (Epic C adds no progress math — AC-NF5 intact)
- **File:** `test/core/progress/ac_nf5_grep_test.dart` (TC-R9-GREP-001/002,
  existing — re-run)
- **Type:** grep (regression)
- **Given:** Epic C landed.
- **When:** running the AC-NF5 grep suite.
- **Then:** still exactly one `max(0,` clamp and one `recomputeBook` walk — the
  bookmark/highlight/selection paths introduce **no** page-delta or recompute math
  (a jump reuses the existing `jumpToOffset` seam; an offset→page uses the
  existing `SyntheticPages` mapping).

## TC-C-REG-004 — interface-seam greps (settings/controls/bookmarks) all stay green

- **Proves:** AC-NF (the third interface seam doesn't break the existing two)
- **File:** existing `reader_settings_store_test.dart` grep + Epic A's
  `reader_controls_dispatch_grep_test.dart` (re-run) + new TC-C-GREP-003
- **Type:** grep (regression)
- **Given:** Epic C landed.
- **When:** running all three interface-seam greps.
- **Then:** the cubit imports none of `reader_settings_store_impl.dart`,
  `reader_controls_store_impl.dart`, `bookmarks_repository_impl.dart` — only the
  three interfaces.

## Gate G-C1 (AC-NF) — analyze + format + full suite green

- **Type:** CI gate (not a test)
- **Procedure:** `fvm flutter analyze` → **0 issues**; `dart format
  --set-exit-if-changed .` → idempotent; `fvm flutter test` → **all green** (the
  existing suite + the new Epic-C TCs; the **edited** `reader_controls_overlay_test`
  and `reader_pop_scope_test` must compile and pass). Regenerate Drift first
  (`fvm dart run build_runner build --delete-conflicting-outputs`) — the v6 tables
  add generated companions.

## Gate G-C2 (AC-NF) — `pubspec.lock` pin guard (no new dep)

- **Type:** Eng gate (not a test)
- **Procedure:** Epic C adds **no native plugin** (bookmarks/highlights are Drift
  rows; selection uses the in-SDK `SelectionListener`/`SelectedContentRange`;
  rendering is `TextStyle.backgroundColor`). Assert the `analyzer` / `test` /
  `test_api` / `drift` / `drift_dev` version lines in `pubspec.lock` are
  **UNCHANGED** (the analyzer-7 pin holds).

---

# Device gates (AC-NF — excluded from headless `flutter test`)

## TC-C-DEVICE-001 — p95 frame < 16 ms with a HIGH-highlight-density fixture

- **Proves:** **AC-NF** · R-C3 (no device p95-frame regression from highlight render)
- **File:** `integration_test/reader_test.dart` (add a high-highlight-density
  variant of the existing AC-PERF fling-scroll gate)
- **Type:** device (emulator/phone — deferred device gate, like AC-PERF)
- **Given:** the real app, a >5 MB book opened with MANY highlights (e.g. a
  highlight on most visible paragraphs across the fling range), real isolate parse.
- **When:** fling-scroll through the highlighted region.
- **Then:** **p95 frame < 16 ms** — the run-split `applyHighlights` keeps the
  per-frame cost a pure span rebuild (no allocation storm); a book with zero
  highlights pays zero added cost (the allocation-free early return — cross-ref
  TC-C-HL-001 / TC-C-RENDER-004). *(Deferred like the MVP AC-NF6 / Epic-A device
  gate — CI has no emulator.)*

## TC-C-DEVICE-002 — drag selection HANDLES survive the floating-menu suppression (R-C6)

- **Proves:** **AC-C5** · R-C6 (suppressing `contextMenuBuilder` must NOT kill the grow/shrink handles)
- **File:** `integration_test/reader_test.dart` (add)
- **Type:** device (emulator/phone — owner-confirmed on-device)
- **Given:** the real app in selection mode (default floating toolbar suppressed
  via `contextMenuBuilder → SizedBox.shrink()`).
- **When:** make a selection and try to drag the selection handles (the grow/
  shrink dots) to extend/shrink the range.
- **Then:** the drag handles are **present and draggable** (they come from
  `SelectableRegion`, not `contextMenuBuilder`) and the selection grows/shrinks;
  the captured global range updates accordingly. *(If the handles vanish on a
  given OEM skin, selection is unusable and we keep a minimal menu — the
  reviewer-flagged silent-break risk. This gate decides "selection done".)*

---

# AC → TC coverage matrix (every AC mapped)

| AC | TCs |
|----|-----|
| **AC-C1** ("bookmark this page" → offset, label "Page N", appears in sheet, tap jumps back) | TC-C-CUBIT-002 · TC-C-CUBIT-008 · TC-C-DAO-001 · TC-C-OVL-001/002 · TC-C-SHEET-001/002 |
| **AC-C2** (highlight selection w/ last-used color, swatches switch, persists + renders bg on reopen/scroll, mixed inline styles render right) | TC-C-CUBIT-004/007 · TC-C-BAR-005 · TC-C-HL-001..009 · TC-C-RENDER-001..005 · TC-C-PAL-001/002/003 · TC-C-DAO-002 |
| **AC-C3** (selection bookmark at selection START, label = snippet, jumps back) | TC-C-CUBIT-003 · TC-C-CUBIT-008 · TC-C-SHEET-002 |
| **AC-C4** (selection → correct GLOBAL offsets via modern API + node charOffset; repeated phrase → actual instance) | TC-C-MAP-001..008 · TC-C-SPIKE-001/002/003/004/005 · TC-C-NODE-001..004 |
| **AC-C5** (selection-mode top bar: back exits, copy → clipboard, highlight + add-bookmark on current selection, default floating toolbar absent) | TC-C-BAR-001..006 · TC-C-CUBIT-005 · TC-C-SPIKE-004 · TC-C-DEVICE-002 (handles) |
| **AC-C6** (bookmarks sheet from dedicated button: lists bookmarks + highlights, jump on tap, swipe delete, empty state) | TC-C-SHEET-001..007 · TC-C-OVL-001/003 · TC-C-CUBIT-006 · TC-C-DAO-003/004 |
| **AC-C7** (`Books.bookmarkOffset`/`confirmedOffset` untouched; bookmarks are a separate table) | **TC-C-CUBIT-009** · TC-C-MIG-003 · TC-C-REPO-003 · TC-C-DAO-005 (separate cascade table) |
| **AC-NF** (analyze 0 · format idempotent · suite green · v5→v6 fixture-verified · backup round-trips new tables / SNAP-004 green · single-translator + interface + naming greps · NO regression to restore/jump/exit-commit · no device p95 regression) | Gate G-C1/G-C2 · TC-C-MIG-001/002 · TC-C-BACKUP-001/002 · TC-C-SNAP-004 · TC-C-GREP-001/002/003 · TC-C-REG-001/002/003/004 · TC-C-DEVICE-001 |

### Stage → key TCs (build order)

| Stage | Key TCs (must be green before the next stage) |
|---|---|
| **C-S1** (data spine) | TC-C-NODE-001..004 · TC-C-DAO-001..005 · TC-C-MIG-001/002/003 · TC-C-REPO-001..004 · TC-C-CUBIT-001/006/009/010/011 |
| **C-S1b** (page bookmarks ship) | TC-C-CUBIT-002/008 · TC-C-OVL-001/002 · TC-C-SHEET-001/002/004/005/006/007 |
| **C-S2** (selection) — **gated** | **TC-C-MAP-001..008 + TC-C-SPIKE-001/002/003 (GATE) FIRST**, then TC-C-SPIKE-004/005 · TC-C-CUBIT-003/004/005/007 · TC-C-BAR-001..006 |
| **C-S3** (highlight render) | TC-C-HL-001..009 · TC-C-RENDER-001..005 |
| **C-S4** (highlights in sheet + palette) | TC-C-PAL-001/002/003 · TC-C-SHEET-001/003 · TC-C-BAR-005 · TC-C-OVL-003 |
| **AC-NF / publish** | TC-C-BACKUP-001/002 · TC-C-SNAP-004 · TC-C-GREP-001/002/003 · TC-C-REG-001..004 · Gate G-C1/G-C2 · TC-C-DEVICE-001/002 |

### Review-flagged / high-risk item → TC (explicit traceability)

| Risk / item | TC(s) |
|---|---|
| **C-CRIT-1** placeholder-aware offset mapping (indent=0, sup/sub=length, TextSpan=length, + charOffset) | TC-C-MAP-001..008 (esp. 002 indent, 003 sup/sub, 005 combined, 008 same-as-inlineSpan) |
| **C-S2 SPIKE-GATE** (≥2-node known selection → exact global offsets, lazy-SPL-safe, repeat-phrase-proof) — BLOCKS all S2 UI | **TC-C-SPIKE-001/002/003** (gate) · TC-C-SPIKE-004/005 |
| Highlight render (`applyHighlights`: no-overlap early-return, partial/straddle/multi/full/none, composes w/ emphasis-strong-code, placeholders untouched, prose-only) | TC-C-HL-001..009 |
| Schema v6 migration (v5→v6 creates tables, cascade-FK, schemaVersion==6) + new `v5_schema.dart` fixture | TC-C-MIG-001/002/003 · TC-C-DAO-005 |
| Backup round-trips new tables; SNAP-004 stays green (no denylist) | TC-C-BACKUP-001/002 · TC-C-SNAP-004 |
| Cubit/state (bookmarkCurrentPage/Selection, addHighlight, delete*, jump → isJump never-confirms, watch → state, last-used color derived, AC-C7 untouched) | TC-C-CUBIT-001..011 |
| Selection-mode top bar (back exits, copy from model, highlight/add-bookmark on selection, default toolbar suppressed, R-C6 handles = device) | TC-C-BAR-001..006 · TC-C-DEVICE-002 |
| AC-NF gates (analyze/format/suite, publish-blocker pop_scope + offset-mapping, dispatch/clamp greps, device p95 w/ high-density highlights) | Gate G-C1/G-C2 · TC-C-REG-001/002/003/004 · TC-C-DEVICE-001 |

---

# New fixtures / helpers needed

| Artifact | Path | Purpose |
|---|---|---|
| `v5_schema.dart` *(new)* | `test/helpers/v5_schema.dart` | Frozen **schemaVersion-5** DDL (books/entries/habits/reader_settings/reader_controls — **no** bookmarks/highlights) + a `buildV5DatabaseFile(...)` seeder, mirroring `v4_schema.dart`. Drives the v5→v6 migration group (TC-C-MIG-*). |
| `selection_harness.dart` *(new)* | `test/helpers/selection_harness.dart` | The single place selection mechanics live: `selectRangeAcrossNodes(tester, startNodeKey, startLocal, endNodeKey, endLocal)` drives the `SelectableRegion`/per-node `SelectionListenerNotifier` to produce a known selection; `capturedGlobalRange(tester)` reads back the `ReaderSelectionTracker`'s `(startOffset,endOffset,isCollapsed)` + `selectedText`. Used by the spike + the selection-bar specs. |
| `MockBookmarksRepository` + fallbacks | `test/helpers/mocks.dart` (edit) | mocktail over the `BookmarksRepository` interface (`watchBookmarks`/`watchHighlights` simulated with test-owned `StreamController`s; `addBookmark`/`addHighlight`/`deleteBookmark`/`deleteHighlight` stubbed). Add `registerFallbackValue` for a fallback `UserBookmark` + `Highlight` in `registerCommonFallbacks`. A `stubbedBookmarksRepository()` helper (empty streams) so the existing reader cubit/widget tests construct a `ReaderCubit` in one line. |
| Highlight-dense FB2 fixture | `test/helpers/fb2_fixtures.dart` (extend) / `integration_test` asset | A fixture (or a programmatic highlight set over `fb2MultiPage`) with many highlights across a fling range — feeds the AC-NF device p95 gate (TC-C-DEVICE-001) and the multi-run render specs. |
| Repeated-phrase FB2 fixture | `test/helpers/fb2_fixtures.dart` (extend) | A fixture where an identical phrase appears in ≥2 nodes at known global offsets — drives the repeat-phrase spike (TC-C-SPIKE-003). |

---

# Test placement rationale

- **Pure offset/render/palette helpers** (`modelOffsetForContentOffset`,
  `applyHighlights`, `paletteColor`, `Fb2Node.textLength`) →
  `test/features/reader/presentation/widgets/` + `test/features/reader/domain/` +
  `test/core/fb2/` — plain `test(...)`, no pump (mirrors `synthetic_pages_test.dart`
  purity; the translator/`applyHighlights` live beside `inlineSpan` so they sit
  with `reader_node_view`'s widget folder).
- **Tables / DAOs / migration** → `test/core/database/` (next to
  `app_database_migration_test.dart` + the DAO tests).
- **Repo (row↔domain)** → `test/features/reader/data/` (home of the reader data
  layer tests).
- **Cubit** → `test/features/reader/presentation/cubit/` (next to
  `reader_cubit_test.dart`; `blocTest` over mock repos).
- **Selection capture / selection-bar / highlight render** →
  `test/features/reader/presentation/` (+ `widgets/`) — route-level widget tests
  driving the real `ReaderScreen` (`reader_pop_scope_test.dart` /
  `reader_offset_mapping_test.dart` pattern) via `selection_harness.dart`.
- **Bookmarks sheet / overlay buttons** →
  `test/features/reader/presentation/widgets/` (focused widget, mirror the TOC /
  overlay specs).
- **Backup round-trip** → `test/features/backup/data/` + the schema-coverage
  confirm in `test/core/backup/snapshot_test.dart`.
- **Greps** → `test/core/` (epic-level ship gate, like `ac_nf5_grep_test.dart`).
- **Device gates** (p95 with highlight density, selection-handle survival) →
  `integration_test/` (excluded from headless `flutter test`).
