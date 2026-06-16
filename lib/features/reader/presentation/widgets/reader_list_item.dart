import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/fb2/synthetic_pages.dart';
import '../../../../core/text/reading_hyphenator.dart';
import '../../../../core/theme/theme.dart';
import '../reader_selection_tracker.dart';
import 'reader_node_view.dart';
import 'reader_page_break.dart';

/// One row of the reader's `ScrollablePositionedList`: the [Fb2NodeView] for
/// `nodes[index]`, with a [ReaderPageBreak] **prepended** when this node starts
/// a new synthetic page (Task 3 / AC-3).
///
/// **R-F — the 1:1 invariant (do NOT break):** the page-break is rendered
/// **inside this single list item** (a `Column[break, node]`), never as its own
/// list item. That keeps the reader list's `itemCount == nodes.length`, so the
/// position listener's `nodes[index]` addressing (Task 2) and the `initialScroll
/// Index` restore stay valid. Extracted to a named widget so the boundary logic
/// is unit-testable in isolation (TC-DELIM-001..004) without driving a real list.
class ReaderListItem extends StatelessWidget {
  const ReaderListItem({
    required this.nodes,
    required this.index,
    required this.totalChars,
    required this.colors,
    required this.family,
    required this.step,
    required this.binaries,
    required this.palette,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
    this.highlights = const [],
    this.imageCacheWidth = kReaderImageCacheWidth,
    this.selectionTracker,
    this.hyphenator = const NoopReadingHyphenator(),
    super.key,
  });

  /// The full ordered node list (so the boundary check can read `index - 1`).
  final List<Fb2Node> nodes;

  /// The node this item renders.
  final int index;

  /// The book's total readable chars — the SAME value the cubit derives pages
  /// from, so the "Page N" labels match the reader's `p.X / N` (and the page
  /// boundaries align with the synthetic-page engine, not a per-item estimate).
  final int totalChars;

  /// The active reading-canvas palette.
  final ReadingThemeColors colors;

  /// The active font family.
  final ReadingFontFamily family;

  /// The active body size step.
  final ReadingFontSizeStep step;

  /// The active body font weight + line spacing (reader-display-2) — forwarded to
  /// the [Fb2NodeView] so prose renders at the chosen weight/leading. Default to
  /// the pre-v7 values so a caller that omits them is unchanged.
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  /// The document binaries (image bytes) for [Fb2Image] resolution.
  final Map<String, Uint8List> binaries;

  /// The active reading palette — the day/night highlight color source, passed
  /// to the prose [Fb2NodeView] (Epic C / C-S3).
  final ReadingPalette palette;

  /// The book's highlights (Epic C / C-S3), in global-offset order — handed to
  /// the node view as-is. The prose views' [applyHighlights] own the single
  /// per-node [highlightsForNode] filter (plus the allocation-free no-highlight
  /// early return), so this item does NOT pre-slice (that was a redundant second
  /// pass). Empty (the default) → the prose views take the allocation-free path.
  final List<HighlightSpan> highlights;

  /// The lazy-decode `cacheWidth` cap for inline images (the OOM guard, C7).
  final int imageCacheWidth;

  /// The aggregating selection tracker (Epic C / C-S2), or `null` in normal
  /// reading — forwarded to the prose [Fb2NodeView] for per-node capture.
  final ReaderSelectionTracker? selectionTracker;

  /// The body-hyphenation seam (the "text wrapping" feature) — forwarded to the
  /// [Fb2NodeView]. Defaults to the no-op so a test/caller that omits it renders
  /// plain ragged-right unchanged.
  final ReadingHyphenator hyphenator;

  /// Whether [index] is the first node of a NEW synthetic page relative to the
  /// node before it (`index > 0` and the page rose). Index 0 is the book start,
  /// not a boundary crossing (AC-3 / TC-DELIM-004), so it never shows a break.
  bool get _startsNewPage {
    if (index <= 0) return false;
    // The ONE offset↔page mapping (AC-NF5): no new page math here.
    final here = SyntheticPages.pageForOffset(
      nodes[index].charOffset,
      totalChars: totalChars,
    );
    final prev = SyntheticPages.pageForOffset(
      nodes[index - 1].charOffset,
      totalChars: totalChars,
    );
    return here > prev;
  }

  /// Whether `nodes[index]`'s body first-line indent must be **suppressed** —
  /// the book convention that an opening paragraph is NOT indented (Round 2 /
  /// AC-F1). True when this is the **first node**, or the **previous node** is a
  /// heading or an `<empty-line>` separator (an empty-runs [Fb2Paragraph]). It
  /// is computed here because this is the one place with both `nodes[index]`
  /// AND `nodes[index - 1]` in hand. Only the body role consumes it (the node
  /// view ignores it for every other role), so it is safe to pass for any node.
  bool get _suppressIndent {
    if (index <= 0) return true;
    final prev = nodes[index - 1];
    if (prev is Fb2Heading) return true;
    // An <empty-line> is emitted as an empty-runs body paragraph; the paragraph
    // that follows a separator opens a new block, so it reads un-indented too.
    if (prev is Fb2Paragraph && prev.runs.isEmpty) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final node = nodes[index];
    final view = Fb2NodeView(
      node: node,
      colors: colors,
      family: family,
      step: step,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
      binaries: binaries,
      palette: palette,
      // Epic C / C-S3: hand the book's highlights to the node view as-is; its
      // prose views' applyHighlights own the single per-node highlightsForNode
      // filter + the allocation-free no-highlight return (slicing here too would
      // be a redundant second pass).
      highlights: highlights,
      suppressIndent: _suppressIndent,
      imageCacheWidth: imageCacheWidth,
      selectionTracker: selectionTracker,
      hyphenator: hyphenator,
    );

    if (!_startsNewPage) return view;

    final page = SyntheticPages.pageForOffset(
      node.charOffset,
      totalChars: totalChars,
    );
    // R-F: the break lives INSIDE this item (prepended), never as its own list
    // item — so `itemCount == nodes.length` and Task 2's `nodes[index]` holds.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReaderPageBreak(page: page, colors: colors),
        view,
      ],
    );
  }
}
