# Reader + Tracking + Library fixes (post-merge feedback) — 2026-06-16

Status: done (1058 tests green · analyze 0 · format idempotent). On-device eyeball
still pending: hyphen glyphs visible at soft-hyphen breaks + general feel of the tuning.
Owner: musa
Scope: bug-fix + UX-tuning batch on the freshly-merged `main` (reader hyphenation,
goals/analytics tracking, library). This is a fix cycle, not a greenfield feature —
the heavyweight CEO/Eng plan review is intentionally skipped as disproportionate;
each item below is a localized change with tests.

## The feedback (verbatim intent)

1. **Hyphenation leaves a big right-side gap on EVERY body line** (confirmed across
   all 3 screenshots; smaller type just hides it). 
2. **Book opens laggy / freezes with "junk" on first render**, faster once warmed.
   → open the reader immediately with a loading indicator until fully loaded.
3. **Tracking UI** weird:
   a. Day (calendar): day-number and count too close; make the **count bigger,
      bold, distinct color**; **mark today** distinctly; **don't show 0 on future
      days**.
   b. Week: title like "May 1, May 2 …"; **bar color = the book's color**; multiple
      books → different colors, **stacked per-book** by pages read.
   c. Month: **always Jan→Dec** (full calendar year) regardless of current month;
      each month title is **just the month** (no year); main header is the **year**
      (not "Jul 2025 – Jun 2026").
4. Tuning:
   - **Page length +~52%** (a book showing 329 pp should show ~216, matching other
     apps) → `SyntheticPages.pageSize` 1500 → **2285**.
   - **Halve every reading margin** step.
   - **Slow volume-key scroll a bit more.**
   - **Bookshelf 3 per row** (was 2) + **remove author** from the tile.

## Root cause — #1 + #2 are the SAME cause

Every plain body paragraph now runs `hyphenatorx.wrap()` (a custom greedy
line-breaker) **synchronously inside `LayoutBuilder` during layout**:
- It fills lines poorly (measures per-syllable, breaks early) → the **right gap**.
- It does expensive per-syllable `TextPainter` measurement on the UI thread for
  every visible paragraph on the first loaded frame → the **freeze + junk**; the LRU
  warms up → "faster after warm-up".
- We also switched body to **ragged-right**, which inherently leaves a ragged edge.

### Fix (one change kills both)
Switch the body to **`TextAlign.justify` + cheap soft-hyphen injection**:
- `ReadingHyphenator.hyphenate(text) → text` inserts invisible `U+00AD` break
  opportunities (hyphenatorx `hyphenateText`, pattern work only — **no TextPainter**,
  width-independent, cached per `(lang,text)`).
- The node view hands the soft-hyphenated string to a plain `Text.rich`
  (**no `LayoutBuilder`, no custom wrap**) and lets **Flutter's own layout engine**
  break + **justify** each line edge-to-edge. Justify + hyphenation = full lines,
  no rivers (rivers came from justify *without* break points).
- Gate is unchanged (plain / no-selection / no-highlight only), so the char-offset
  model is untouched; `U+00AD` only ever exists on the non-selectable path.
- On-device confirm: hyphens visible at the break (SkParagraph renders the glyph at
  a soft-hyphen break). Even if a device didn't paint the glyph, the **gap fix still
  holds** — that's the user's actual complaint.

## Work items

### A. Reader (#1, #2, #4 page/margin/scroll)
- `core/text/reading_hyphenator.dart`: replace `wrapHyphenated(text,style,width)`
  with `hyphenate(text)` (soft-hyphen inject; cache per lang|text). Keep script
  routing + min length.
- `reader_node_view.dart` `_ParagraphView._buildHyphenated`: drop `LayoutBuilder` +
  width math; `Text.rich(hyphenator.hyphenate(text))` with the indent WidgetSpan,
  `textAlign: kBodyTextAlign`.
- `reading_theme.dart`: `kBodyTextAlign` → `TextAlign.justify`.
- `synthetic_pages.dart`: `pageSize` 1500 → **2285** (offsets unaffected; only the
  page label changes — update the ~16 page-count test assertions).
- `reader_page.dart` `readingMarginFraction`: halve (0.04/0.10/0.18 → 0.02/0.05/0.09).
- `reader_action_dispatcher.dart`: `_scrollSpeedFactor` 0.70 → **0.55** (0.9×0.55 =
  0.495 — "a bit more" slowing). Update the AC-comment + any test asserting 0.63.
- #2 already shows `_LoadingCanvas` while parsing; the freeze was the wrap — removing
  it restores an instant loaded frame. Verify the loading→loaded path is snappy.

### B. Tracking (#3)
- a. `month_calendar_view.dart` `_DayCell`: bigger/bold/accent **count**; **today**
  cell gets a distinct ring/fill; **future days render blank** (no count). Cubit:
  series already zero-fills — gate the count by `date <= today` in the cell (no data
  change; presentation rule like the tri-state mark).
- b. Week: per-book **stacked** bars. New repo method
  `stackedByBucket(period, anchor)` → per-bucket list of `(bookId, pages)`; a
  deterministic **book color** (palette indexed by a stable per-book key) inside the
  statistics layer (no Book schema change). Week label → start-of-week date.
- c. Month: window the Month view to the **calendar year of the anchor** (Jan→Dec);
  month label = month name only; header = the **year**. Touches `DateRange`
  month-window + `PeriodLabels`.

### C. Library (#4)
- `bookshelf_page.dart` `_CoverGrid`: `maxCrossAxisExtent` 180 → ~**120** (3-up);
  nudge `childAspectRatio` for the shorter tile.
- `book_cover_card.dart`: remove the author block. Update the 2 card tests.

## Tests
Update existing assertions (page counts ×16 files, scroll fraction, card author,
line-spacing/justify), add: `hyphenate` soft-hyphen unit tests; calendar future-blank
+ today-marker render; week stacked-bar render + per-book color determinism; month
Jan→Dec window + year header.

## Out of scope / deferred
Real per-book color *stored on Book* (using a derived palette instead); the
"X pages to go" nudge; weekly/monthly goal logic.
