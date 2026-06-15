---
name: bookmarks-highlights
status: done
created: 2026-06-12
reviews: CEO ship-with-cuts · Eng approve-with-changes (both folded in: C-CRIT-1 placeholder-aware mapping, prose-only highlights, S1b reorder, v6/Habits-v7, UserBookmark naming, handle-survival gate)
epic: C
owner: musa
schema: v5 → v6 (Bookmarks + Highlights tables) — cascades Habits epic to v7
---

# ReadLog — Epic C: Bookmarks & Highlights

> User-created **bookmarks** (page + selection) and colored **highlights**, plus a proper
> **selection-mode top bar** and a **bookmarks button/sheet**. Owner decisions (2026-06-12):
> a **dedicated bookmarks button** → its own list sheet · **4 colors** (yellow/green/blue/pink),
> tap = last-used · **no notes in v1** (auto-label by page / selected snippet).

## Context (grounded in the code + verified SDK)
- **Char-offset model is ready.** Every `Fb2Node` carries `charOffset` (global char where the node
  starts); images count 0 chars; nodes are a flat ordered concatenation (`fb2_document.dart`). A
  position within a node's text → global offset = `node.charOffset + localTextIndex`. Offsets are
  device/reflow-independent (the same model that backs resume + synthetic pages).
- **Selection→offset is CLEAN (verified in the installed 3.35.7 SDK, not assumed):**
  `lib/src/widgets/selectable_region.dart` ships `SelectionListener` (3497),
  `SelectionListenerNotifier` (3602) with `SelectionDetails get selection` (3609) →
  `SelectedContentRange? get range` (3592) with `startOffset`/`endOffset`, plus
  `SelectableRegionSelectionStatus` and `contextMenuBuilder`. `Text.rich` computes a local
  `SelectedContentRange` (`text.dart:_calculateLocalRange`). So a node's `Text.rich` (wrapped by a
  `SelectionListener`) reports the **local** selected range within that node → mapped to a global
  range via the node's `charOffset`. **No clipboard/substring-search hack.**
- **Highlight rendering is straightforward.** `reader_node_view.dart inlineSpan()` (157–212) already
  builds **one `TextSpan` per `Fb2InlineRun`** (inline styles pre-split; super/sub are `WidgetSpan`s).
  `TextStyle.backgroundColor` paints a box behind text → split a run at highlight boundaries and set
  `backgroundColor` on the inside piece; composes with existing emphasis/strong/code styles.
- **Integration points (mapped):** schema at **v5**, additive `if (from < 6)` migration + a
  `BookmarksDao`/`HighlightsDao` (mirror `ReaderControlsDao` reg in DI). `ReaderCubit` already has the
  watch-stream pattern (`_settingsSub`/`_controlsSub`) and an imperative **jump** seam
  (`jumpToOffset` → `_jumpRequests` → `_onJumpRequest`, with the `_programmaticJump` guard) — bookmarks
  reuse it. The existing single **`Books.bookmarkOffset`** (resume position) is SEPARATE from this
  multi-bookmark feature — do not conflate. The TOC sheet (`reader_toc_sheet.dart`) is the template
  for the new bookmarks sheet. The top bar (`reader_controls_overlay.dart`) is where the bookmarks +
  create-bookmark buttons go. Generic backup snapshot auto-covers new tables (no backup code change;
  schema-coverage guard stays green).

## Goals
1. **G1 — Bookmarks (page + selection):** a top-bar **"bookmark this page"** button stores a bookmark
   at the current offset (auto-label = page N); a **selection bookmark** stores one at the selection
   start (auto-label = the selected snippet). A **dedicated bookmarks button** opens a sheet listing
   them (+ highlights), tap-to-jump, swipe-to-delete.
2. **G2 — Highlights (4 colors):** in selection mode, **highlight** the selection with a color
   (yellow/green/blue/pink); tap = last-used color, a swatch row switches. Highlights persist and
   **render as a colored background** behind the text on every open/scroll. Listed + jump/delete in
   the bookmarks sheet.
3. **G3 — Selection-mode top bar:** replace the slim "selecting…" affordance with a real top bar:
   **back (exit selection)** · **copy** · **highlight (color)** · **add-bookmark** — proper icons.
   Suppress the default floating selection toolbar (the actions live on the bar, per owner).
4. **G4 — Clean offset capture:** the selection's global char-range is captured via the modern
   `SelectionListener`/`SelectedContentRange` API + node `charOffset` mapping (robust, repeat-phrase-
   proof, lazy-list-safe).

## Non-Goals
- Notes/labels you type (v1 auto-labels only) — fast follow.
- Cross-book / cloud / sharing of highlights; exporting highlights.
- Editing a highlight's range after creation (delete + re-create).
- Highlight overlap merging / underline/strikethrough styles (background color only, v1).
- **Highlights over verse/table/footnote/image nodes** — those can be bookmarked but not colored in
  v1 (C-HIGH-1; render confined to prose roles).
- Touching `Books.bookmarkOffset`/`confirmedOffset` (resume/progress) — untouched.

## Design

### S1 — Data spine (schema v6 + repo + cubit wiring)
- **Tables (tables.dart), migration v5→v6 (app_database.dart, bump `schemaVersion` 6, `if (from < 6)
  { createTable(bookmarks); createTable(highlights); }`):**
  - `Bookmarks`: `id` PK, `bookId` int → Books cascade, `charOffset` int, `title` text (auto-label),
    `createdAt` dateTime.
  - `Highlights`: `id` PK, `bookId` int → Books cascade, `startOffset` int, `endOffset` int (start <
    end), `colorId` int (0..3 — the palette index), `snippet` text (the highlighted text, for the
    list label), `createdAt` dateTime.
- **DAOs** (`bookmarks_dao.dart`, `highlights_dao.dart` — or one accessor over both): `watchForBook`,
  `insert`, `deleteById`, ordered by `charOffset`/`createdAt`. Register in DI mirroring
  `ReaderControlsDao`.
- **Domain + repo:** `Bookmark` / `Highlight` value objects + a `BookmarksRepository` (interface in
  domain, impl in data) wrapping the DAOs (maps rows ↔ domain). Interface-typed into `ReaderCubit`
  (the AC-R19 grep — no concrete import in the cubit).
- **ReaderCubit:** add `bookmarksRepository`; on `open(bookId)` subscribe `watchForBook` →
  `ReaderLoaded.bookmarks: List<Bookmark>` + `highlights: List<Highlight>` (re-emit on change, cancel
  in `close`). Methods: `bookmarkCurrentPage()` (offset = currentCharOffset, title = "Page N"),
  `bookmarkSelection(range)` (offset = range.start, title = snippet), `addHighlight(range, colorId)`,
  `deleteBookmark(id)` / `deleteHighlight(id)`, `jumpToBookmark`/`jumpToHighlight` →
  `jumpToOffset(offset)` (reuses the jump seam + guard). **Last-used color = the most recent
  highlight's `colorId`** (derived from the list; default 0/yellow if none) — NO new column.

### S2 — Selection capture + selection-mode top bar (the hard part)
- **Capture:** wrap each node's `Text.rich` (in `reader_node_view.dart`) in a `SelectionListener`
  tied to a per-node `SelectionListenerNotifier`, OR a single listener whose range is resolved against
  the built window — **recommend per-node** (each node's `charOffset` + its local
  `SelectedContentRange` → global; the node with a range and the smallest charOffset gives the global
  start, the largest gives the end). A small `ReaderSelectionTracker` (presentation) aggregates the
  per-node notifiers → the current global `(startOffset, endOffset, isCollapsed)` + the selected text
  (reconstructed from the node model, not the clipboard). This is **lazy-SPL-safe** because each node
  maps independently via its own `charOffset` (no global content-offset accumulation).
- **C-CRIT-1 — placeholder-aware offset translation (MUST):** the SDK's `SelectedContentRange` is an
  offset into the rendered **content**, which COUNTS `WidgetSpan`s — i.e. the first-line-indent box
  (0 model chars) and each sup/sub script (its text's model chars) — so the SDK content-offset ≠ our
  model char-offset. A pure helper `modelOffsetForContentOffset(runs, contentOffset, {suppressIndent})`
  living **beside `inlineSpan`** (so the two can never drift) walks the SAME spans `inlineSpan` builds
  (indent WidgetSpan = 0 model chars, sup/sub WidgetSpan = its text length, TextSpan = its length),
  converts content-offset → local model-offset, then adds `node.charOffset`. Unit-tested against
  indent + sup/sub + plain cases. (Reviewers proved the skew in `text.dart:_calculateLocalRange` /
  `rendering/paragraph.dart` — placeholder-inclusive `contentLength`.) `globalRangeFromNode(node,
  local)` builds on this single translator.
- **Selection-mode top bar** (replace `_SelectingTextBar`): `← back (exitSelectionMode) · [copy] ·
  [highlight ▾] · [add-bookmark]`. Actions enabled only when the tracked selection is non-empty.
  `copy` → `Clipboard.setData(selectedText)`. `highlight` → `addHighlight(range, lastUsedColor)` + a
  swatch row (4 colors) to switch/recolor. `add-bookmark` → `bookmarkSelection(range)`. After an
  action, optionally clear the selection / stay in mode (owner-tunable).
- **Suppress the default toolbar:** set `SelectionArea(contextMenuBuilder: (_, __) =>
  const SizedBox.shrink())` so the floating menu never appears (actions are on our bar).

### S3 — Highlight rendering (prose roles only — C-HIGH-1)
- Add a `textLength` accessor to the sealed `Fb2Node` (paragraph/heading = run-text length; image = 0;
  verse/table/footnote = their run-text length) so a node's char span is well-defined. **In v1,
  highlights RENDER only on prose paragraph roles** (body/heading/cite/epigraph/subtitle/text-author);
  selecting into verse/table/footnote/image can still create a **bookmark** but not a colored highlight
  (deferred — Non-Goals). This confines the run-split change to the views already touched and dodges
  the non-counted-chrome chars (the `'— '` attribution prefix, footnote markers).
- For each rendered prose node, compute the highlight segments overlapping `[node.charOffset,
  node.charOffset + node.textLength)`; in `inlineSpan()`, walk the runs and **split** any run that
  straddles a highlight boundary, setting `backgroundColor: paletteColor(colorId, palette)` (theme-
  aware, tokens) on the inside pieces. Compose with existing inline styles (emphasis/strong/code) and
  leave the sup/sub + first-line-indent `WidgetSpan`s untouched. A pure helper `applyHighlights(runs,
  nodeBase, highlights) → spans` is unit-tested (no overlap, partial overlap, run-straddling, multi-run,
  full-node, none). **Allocation-free no-highlight path:** when no highlight overlaps the node,
  `applyHighlights` early-returns the existing `inlineSpan` output unchanged — a book with zero
  highlights pays ZERO added per-frame cost. Highlights load on open + re-render on scroll (span
  rebuild only). Re-run the device p95-frame gate (`integration_test/reader_test.dart`) with a
  high-highlight-density fixture before publish (R-C3).

### S4 — Bookmarks sheet + bar buttons + palette
- **Top bar (reading mode):** add a **bookmarks** icon (opens the sheet) and a **create-bookmark**
  icon (`bookmarkCurrentPage()`, brief confirmation). (Reserve was noted in the polish round.)
- **Bookmarks sheet** (`reader_bookmarks_sheet.dart`, mirror `showReaderTocSheet`): two sections —
  **Bookmarks** and **Highlights** — each a list (label = page / snippet; a color dot for highlights),
  tap → close sheet + `jumpToOffset`, swipe/trailing-delete → `deleteBookmark`/`deleteHighlight`.
  Empty state. Reached only via the dedicated bookmarks button (owner's choice).
- **Palette:** a `HighlightColor` enum (4 entries) with theme-aware render colors (tokens in
  `reading_theme.dart`); the swatch row + the color dots use it. `paletteColor(colorId, palette)` is
  the single color source (day/night aware).

## Tasks / stages (reordered — value/risk, CEO)
| Stage | Tasks |
|-------|-------|
| C-S1 | Schema **v6** (Bookmarks+Highlights) + DAOs + domain (`UserBookmark`/`Highlight`) + `BookmarksRepository` + DI + cubit wiring (streams/state/methods, incl. `textLength`) + migration & repo & cubit tests |
| C-S1b | **Page bookmarks ship after S1** — the reading-bar create/bookmarks buttons + the bookmarks sheet (bookmarks-only) + jump/delete. NO selection dependency → a complete, low-risk feature on-device after one stage. |
| C-S2 | **Spike-gate FIRST:** a widget test selecting a known range across ≥2 nodes asserting the captured global offsets (placeholder-aware) — no selection-bar UI until it's green. Then: selection capture (`SelectionListener` → global range via node `charOffset` + the C-CRIT-1 translator) + `ReaderSelectionTracker` + selection-mode top bar (copy/highlight/add-bookmark, suppress default menu) + tests |
| C-S3 | Highlight rendering (prose roles; `applyHighlights` span-split + backgroundColor in `inlineSpan`, allocation-free no-highlight path) + load/render + tests |
| C-S4 | Highlights into the sheet (2 sections, combined empty-state) + the 4-color palette/last-used + jump/delete wiring + tests |

## Acceptance Criteria
| ID | Criterion |
|----|-----------|
| AC-C1 | "Bookmark this page" stores a bookmark at the current offset (label "Page N"); it appears in the sheet; tapping it jumps back to that page. |
| AC-C2 | In selection mode, "highlight" colors the selection (last-used color; swatches switch); the highlight persists and renders as a colored background on reopen/scroll; mixed inline styles still render correctly. |
| AC-C3 | A selection bookmark stores at the selection start (label = snippet) and jumps back there. |
| AC-C4 | The selection range maps to the correct global char-offsets via the modern selection API + node charOffset — proven by a test selecting a known run and asserting the offsets; repeated phrases map to the actual selected instance (not a substring guess). |
| AC-C5 | Selection-mode top bar: back exits selection; copy puts the selected text on the clipboard; highlight + add-bookmark act on the current selection; the default floating toolbar does NOT appear. |
| AC-C6 | The bookmarks sheet (opened from the dedicated bar button) lists bookmarks + highlights, jumps on tap, deletes on swipe; empty state shows. |
| AC-C7 | `Books.bookmarkOffset`/`confirmedOffset` (resume/progress) are untouched; bookmarks are a separate table. |
| AC-NF | analyze 0 · format idempotent · full suite green · v5→v6 migration fixture-verified · backup round-trips the new tables (schema-coverage guard green) · publish-blocker (pop_scope/offset-mapping) + dispatch/clamp grep gates green · no device p95-frame regression from highlight rendering. |

## Risks
- **R-C1 (selection mapping — primary):** the per-node `SelectionListener` → global-range mapping is
  the crux. Validate early with a widget test that programmatically selects a known range and asserts
  the captured global offsets; confirm it's lazy-SPL-safe (off-screen nodes don't shift it) and
  handles a selection spanning ≥2 nodes (first node → start, last node → end). **Eng review: validate
  the single-vs-per-node listener choice against the actual API.** Fallback if per-node proves
  unwieldy: one `SelectionListener` over the list + resolve the content offset against the built-node
  window (`itemPositions`), still no substring search.
- **R-C2 (highlight render correctness):** splitting runs at highlight boundaries must compose with
  emphasis/strong/code and not disturb super/sub `WidgetSpan`s or the first-line-indent/justify
  layout. Cover with `applyHighlights` unit tests + a golden-ish widget check.
- **R-C3 (perf):** re-rendering highlights on scroll over a big book — keep it a pure span rebuild
  (no per-frame allocation storms); re-use the device p95-frame gate.
- **R-C4 (schema coordination):** v6 here cascades the planned Habits epic from v6 → **v7**. Update
  `habits-simplification.md` (B3a/AC-B3a/ADR-B2) + its test-specs to v7 **when Habits runs** (Habits
  isn't built yet, so just renumber then — order: Bookmarks lands first at v6).
- **R-C5 (selection toolbar suppression):** suppressing `contextMenuBuilder` must not break normal
  reading (selection mode is opt-in) or the copy affordance (our bar's copy replaces it).
- **R-C6 (selection handles — on-device gate):** suppressing the floating menu must NOT also kill the
  drag selection handles (the grow/shrink dots) — those come from `SelectableRegion` and should
  survive `contextMenuBuilder` suppression. **Owner confirms on-device**; if they vanish, selection is
  unusable and we keep a minimal menu. (Reviewer-flagged silent-break risk.)
- **R-C7 (placeholder offset skew = C-CRIT-1):** addressed by the single placeholder-aware translator
  (S2); proven by the spike test before any UI is built.

## ADRs
- **ADR-C1** Selection→offset via the modern `SelectionListener`/`SelectedContentRange` API + node
  `charOffset` mapping (NOT clipboard/substring). Verified present in the pinned 3.35.7 SDK.
- **ADR-C2** Highlights = persisted `(bookId, start, end, colorId, snippet)`, rendered via
  `TextStyle.backgroundColor` span-splitting in the existing `inlineSpan()` (one color source,
  day/night-aware).
- **ADR-C3** User **Bookmarks** (multi, navigation markers) are a NEW table, fully separate from the
  single `Books.bookmarkOffset` resume position. The domain type is named **`UserBookmark`** (NOT
  `Bookmark`) so it can never be conflated with the resume offset in code.
- **ADR-C4** 4-color fixed palette; **last-used color is derived** from the most recent highlight (no
  extra column). No typed notes in v1 (auto-labels).
- **ADR-C5** Selection actions live on a **selection-mode top bar** (back/copy/highlight/add-bookmark);
  the default floating selection toolbar is suppressed.
- **ADR-C6** Schema **v6**; backup auto-covers (generic snapshot); Habits epic → v7 (renumber on run).

## Out of scope (→ future)
Typed notes + highlight editing · highlight export/share · underline/strikethrough styles · overlap
merge · cross-book highlight search.
