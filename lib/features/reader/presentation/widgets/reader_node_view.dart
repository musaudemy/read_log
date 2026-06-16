import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContentRange;

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/text/reading_hyphenator.dart';
import '../../../../core/theme/theme.dart';
import '../reader_selection_tracker.dart';

/// Renders one [Fb2Node] of the reading canvas in the active reading palette +
/// type scale (design-spec B.1 / Part C + fb2-rich-formatting Round 1). A single
/// dispatcher so the lazy `ScrollablePositionedList.builder` builds **one** of
/// these per visible node (the AC-PERF lazy-build invariant) and the switch over
/// the sealed [Fb2Node] is exhaustive (no "unknown node" gap).
///
/// Structural roles ([Fb2BlockRole]) are dispatched here: a paragraph routes to
/// the body / cite / epigraph / text-author / subtitle / scene-break view by its
/// role, so a `<cite>`/`<epigraph>`/`<text-author>` reads book-like (an indented
/// italic quote, a right-aligned attribution) instead of plain left text.
///
/// Tokens-only: every color comes from [ReadingThemeColors] and every text
/// style from [ReadingTextStyles]; gaps/padding/insets from [AppSpacing] /
/// [ReadingTokens]. No raw color/size literals.
class Fb2NodeView extends StatelessWidget {
  const Fb2NodeView({
    required this.node,
    required this.colors,
    required this.family,
    required this.step,
    required this.binaries,
    required this.palette,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
    this.highlights = const [],
    this.suppressIndent = false,
    this.imageCacheWidth = kReaderImageCacheWidth,
    this.selectionTracker,
    this.hyphenator = const NoopReadingHyphenator(),
    super.key,
  });

  /// The node to render.
  final Fb2Node node;

  /// This node's overlapping highlights (Epic C / C-S3), already filtered by
  /// [ReaderListItem] to those touching `[node.charOffset, +textLength)`.
  /// Empty (the default) for a book with no highlights → the prose views take
  /// the allocation-free no-highlight path (zero added per-frame cost). Only
  /// **prose** roles (body/heading/cite/epigraph/subtitle) render a colored
  /// background; verse/table/footnote/image/text-author never do (C-HIGH-1).
  final List<HighlightSpan> highlights;

  /// The active reading palette — the day/night source for the highlight
  /// background color (`HighlightPalette.paletteColor(colorId, palette)`).
  final ReadingPalette palette;

  /// The aggregating selection tracker (Epic C / C-S2). When non-null (the
  /// reader is in selection mode), each **prose** node's `Text.rich` is wrapped
  /// in a per-node `SelectionListener` registered with this tracker, so its
  /// local SDK content range maps to a global char range via [node]'s
  /// `charOffset` + the C-CRIT-1 translator. `null` in normal reading (no
  /// capture overhead) and for non-prose roles (verse/table/footnote/image are
  /// NOT captured for highlight in v1 — C-HIGH-1).
  final ReaderSelectionTracker? selectionTracker;

  /// The active reading-canvas palette.
  final ReadingThemeColors colors;

  /// The active font family.
  final ReadingFontFamily family;

  /// The active body size step.
  final ReadingFontSizeStep step;

  /// The active body font weight (reader-display-2) — the base weight prose
  /// renders at; threaded into [ReadingTextStyles.resolve]. Defaults to
  /// [ReadingTokens.defaultFontWeight] so callers that omit it render as pre-v7.
  final ReadingFontWeight fontWeight;

  /// The active line spacing (reader-display-2) — the body prose line-height.
  /// Defaults to [ReadingTokens.defaultLineSpacing].
  final ReadingLineSpacing lineSpacing;

  /// The document binaries (image bytes) for [Fb2Image] resolution.
  final Map<String, Uint8List> binaries;

  /// Whether to suppress this node's body first-line indent (Round 2 / AC-F1).
  /// Set by [ReaderListItem] for the first body paragraph after a heading or an
  /// `<empty-line>` separator, and for the very first node — the book
  /// convention that an opening paragraph is NOT indented. Only the `body` role
  /// reads it; every other role ignores it.
  final bool suppressIndent;

  /// The lazy-decode `cacheWidth` cap for inline images (the OOM guard, C7).
  final int imageCacheWidth;

  /// The reader body-hyphenation seam (the "text wrapping" feature). A render-only
  /// dependency resolved from `getIt` at the reader page and threaded down; it is
  /// **never** stored in `ReaderState`. Defaults to the no-op (identity) so the
  /// many node-widget tests that omit it render plain ragged-right unchanged. Only
  /// a **plain** body paragraph with no overlapping highlight and no active
  /// selection consults it (see [_ParagraphView]).
  final ReadingHyphenator hyphenator;

  @override
  Widget build(BuildContext context) {
    switch (node) {
      case Fb2Paragraph p:
        // Round 1: the structural role picks the view (body paragraphs are
        // unchanged — Round 2 owns body typography).
        switch (p.role) {
          case Fb2BlockRole.body:
            return _ParagraphView(
              node: p,
              runs: p.runs,
              colors: colors,
              family: family,
              step: step,
              fontWeight: fontWeight,
              lineSpacing: lineSpacing,
              suppressIndent: suppressIndent,
              selectionTracker: selectionTracker,
              highlights: highlights,
              palette: palette,
              hyphenator: hyphenator,
            );
          case Fb2BlockRole.cite:
          case Fb2BlockRole.epigraph:
            return _QuoteView(
              node: p,
              runs: p.runs,
              colors: colors,
              family: family,
              step: step,
              fontWeight: fontWeight,
              lineSpacing: lineSpacing,
              selectionTracker: selectionTracker,
              highlights: highlights,
              palette: palette,
            );
          case Fb2BlockRole.textAuthor:
            // A `<text-author>` line is rendered with a non-counted `'— '`
            // em-dash chrome prefix (its content offsets are skewed +2 vs the
            // model). Per C-HIGH-1 that chrome is exactly why this role is NOT a
            // selection-capture target in v1 — it renders as a plain (still
            // visually selectable) `Text.rich`, never registered with the
            // tracker. So it carries no `selectionTracker`.
            return _TextAuthorView(
              runs: p.runs,
              colors: colors,
              family: family,
              step: step,
              fontWeight: fontWeight,
              lineSpacing: lineSpacing,
            );
          case Fb2BlockRole.subtitle:
            return _SubtitleView(
              node: p,
              runs: p.runs,
              colors: colors,
              family: family,
              step: step,
              selectionTracker: selectionTracker,
              highlights: highlights,
              palette: palette,
            );
          case Fb2BlockRole.sceneBreak:
            return _SceneBreakView(colors: colors);
        }
      case Fb2Heading h:
        return _HeadingView(
          node: h,
          runs: h.runs,
          level: h.level,
          colors: colors,
          family: family,
          step: step,
          selectionTracker: selectionTracker,
          highlights: highlights,
          palette: palette,
        );
      case Fb2Image img:
        return ReaderImageView(
          binaryId: img.binaryId,
          caption: img.caption,
          binaries: binaries,
          colors: colors,
          family: family,
          step: step,
          cacheWidth: imageCacheWidth,
        );
      case Fb2Verse v:
        return _VerseView(
          stanzas: v.stanzas,
          colors: colors,
          family: family,
          step: step,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        );
      case Fb2Table t:
        return _TableView(
          rows: t.rows,
          colors: colors,
          family: family,
          step: step,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        );
      case Fb2Footnote f:
        return _FootnoteView(
          footnote: f,
          colors: colors,
          family: family,
          step: step,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        );
    }
  }
}

/// The default lazy-decode width cap for reader images (logical-ish px). Bounds
/// the decoded bitmap so a huge embedded image can't blow memory (Eng C7 /
/// AC-PERF). A named token, not a magic literal.
const int kReaderImageCacheWidth = 1080;

// ---------------------------------------------------------------------------
// Inline runs → TextSpans
// ---------------------------------------------------------------------------

/// Builds an [InlineSpan] tree from inline [runs], styling emphasis/strong/code/
/// strikethrough via [ReadingTextStyles] and rendering `<sup>`/`<sub>` as a
/// **true baseline-shifted** smaller run (a bare [TextStyle] cannot raise the
/// baseline — sup/sub use a [WidgetSpan] with a [Transform.translate]). So
/// italics/bold/sup/sub/code/strike all survive distinctly (never flattened —
/// AC-R7 / AC-F8).
InlineSpan inlineSpan({
  required List<Fb2InlineRun> runs,
  required ReadingThemeColors colors,
  required ReadingFontFamily family,
  required ReadingFontSizeStep step,
  ReadingFontWeight fontWeight = ReadingTokens.defaultFontWeight,
  ReadingLineSpacing lineSpacing = ReadingTokens.defaultLineSpacing,
}) {
  final styler = _RunStyler(
    colors: colors,
    family: family,
    step: step,
    fontWeight: fontWeight,
    lineSpacing: lineSpacing,
  );
  return TextSpan(children: _runSpans(runs, styler));
}

/// The per-run style resolver for a prose run list — the SINGLE source of the
/// emphasis/strong/code/strike/sup/sub style mapping (used by both [inlineSpan]
/// and [applyHighlights] so the two can never paint a run differently).
class _RunStyler {
  _RunStyler({
    required this.colors,
    required this.family,
    required this.step,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  /// The body base weight (reader-display-2) threaded into every prose-role
  /// resolve so body/emphasis/code render at the chosen weight and `<strong>`
  /// derives its (still-bolder) weight from it.
  final ReadingFontWeight fontWeight;

  /// The body line spacing (reader-display-2) threaded into every prose-role
  /// resolve so the chosen leading applies to body/emphasis/strong/code.
  final ReadingLineSpacing lineSpacing;

  TextStyle bodyStyle() => ReadingTextStyles.resolve(
        family: family,
        step: step,
        role: ReadingTextRole.body,
        fontWeight: fontWeight,
        lineSpacing: lineSpacing,
      ).copyWith(color: colors.readingText);

  /// The composed [TextStyle] for an inline [s] (NOT sup/sub — those are
  /// [WidgetSpan]s built by [_scriptSpan], not a flat style).
  TextStyle styleFor(Fb2InlineStyle s) {
    switch (s) {
      case Fb2InlineStyle.emphasis:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.emphasis,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        ).copyWith(color: colors.readingText);
      case Fb2InlineStyle.strong:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.strong,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        ).copyWith(color: colors.readingText);
      case Fb2InlineStyle.code:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.code,
          fontWeight: fontWeight,
          lineSpacing: lineSpacing,
        ).copyWith(color: colors.readingText);
      case Fb2InlineStyle.strikethrough:
        return bodyStyle().copyWith(decoration: TextDecoration.lineThrough);
      case Fb2InlineStyle.superscript:
      case Fb2InlineStyle.subscript:
      case Fb2InlineStyle.plain:
        return bodyStyle();
    }
  }
}

/// The ONE run-walk → spans truth: maps an ordered [runs] list to inline spans,
/// emitting a [_scriptSpan] `WidgetSpan` for each sup/sub run and a [TextSpan]
/// (carrying the run's resolved style) for every other run. [inlineSpan] and
/// [applyHighlights] both build on this walk (the latter additionally splits a
/// TextSpan run at highlight boundaries) — so the run model never drifts between
/// the render and the C-CRIT-1 capture (TC-C-MAP-008 / TC-C-HL-009).
List<InlineSpan> _runSpans(List<Fb2InlineRun> runs, _RunStyler styler) => [
      for (final run in runs)
        if (run.style == Fb2InlineStyle.superscript ||
            run.style == Fb2InlineStyle.subscript)
          _scriptSpan(
            text: run.text,
            isSuper: run.style == Fb2InlineStyle.superscript,
            base: styler.bodyStyle(),
          )
        else
          TextSpan(text: run.text, style: styler.styleFor(run.style)),
    ];

// ---------------------------------------------------------------------------
// C-S3 — highlight rendering (`applyHighlights`; prose roles only — C-HIGH-1)
// ---------------------------------------------------------------------------

/// A node-local view of a persisted highlight — just the `[startOffset,
/// endOffset)` GLOBAL char span + the palette `colorId` (Epic C / C-S3). The
/// prose views map the domain `Highlight` onto this so [applyHighlights] stays
/// decoupled from the data layer (it only needs offsets + a colorId), and the
/// pure unit tests don't carry the full domain object.
@immutable
class HighlightSpan {
  const HighlightSpan({
    required this.startOffset,
    required this.endOffset,
    required this.colorId,
  });

  /// Inclusive global start char offset.
  final int startOffset;

  /// Exclusive global end char offset.
  final int endOffset;

  /// The 4-color palette index (`0..3`) — resolved to a render color via
  /// [HighlightPalette.paletteColor].
  final int colorId;
}

/// Returns the subset of [highlights] that OVERLAP this node's char span
/// `[nodeBase, nodeBase + nodeTextLength)` (Epic C / C-S3) — the small pure
/// filter the prose views run before [applyHighlights] so a node only considers
/// the highlights that touch it (a long book's far-away highlights are ignored).
/// An overlap is `h.startOffset < nodeEnd && h.endOffset > nodeBase` (a touching
/// boundary, `h.end == nodeBase`, does NOT overlap — the span is half-open).
List<HighlightSpan> highlightsForNode(
  List<HighlightSpan> highlights,
  int nodeBase,
  int nodeTextLength,
) {
  if (highlights.isEmpty || nodeTextLength <= 0) return const [];
  final nodeEnd = nodeBase + nodeTextLength;
  return [
    for (final h in highlights)
      if (h.startOffset < nodeEnd && h.endOffset > nodeBase) h,
  ];
}

/// Renders [runs] with the [highlights] painted as a colored background (Epic C
/// / C-S3 — prose roles only, C-HIGH-1). It walks the SAME run sequence
/// [inlineSpan]/[_runSpans] build, and for any **TextSpan** run text that falls
/// within a highlight's local span it **splits** the run and sets
/// `backgroundColor: HighlightPalette.paletteColor(colorId, palette)` on the
/// inside piece — composing with the run's own emphasis/strong/code/strike
/// style. The sup/sub + first-line-indent [WidgetSpan]s are left **structurally
/// untouched** (a WidgetSpan can't carry a text background, and a highlight
/// boundary lands between/around them, never inside one — TC-C-HL-007).
///
/// **Allocation-free no-highlight path (the R-C3 guarantee):** when no highlight
/// overlaps `[nodeBase, nodeBase + nodeTextLength)`, it returns the existing
/// span unchanged — if [baseSpan] is supplied it returns that exact object
/// (identity, zero rebuild); otherwise it builds the plain [inlineSpan] output.
/// So a book with zero highlights pays ZERO added per-frame cost.
///
/// Offsets are in **model space**: a highlight's node-local range is
/// `[clamp(h.startOffset - nodeBase, 0, nodeTextLength), clamp(h.endOffset -
/// nodeBase, 0, nodeTextLength))`. Overlapping highlights don't merge in v1 —
/// the LATER highlight in [highlights] wins a contested char (deterministic,
/// TC-C-HL-006); list order is the persisted `startOffset` order.
InlineSpan applyHighlights({
  required List<Fb2InlineRun> runs,
  required ReadingThemeColors colors,
  required ReadingFontFamily family,
  required ReadingFontSizeStep step,
  required int nodeBase,
  required int nodeTextLength,
  required List<HighlightSpan> highlights,
  required ReadingPalette palette,
  ReadingFontWeight fontWeight = ReadingTokens.defaultFontWeight,
  ReadingLineSpacing lineSpacing = ReadingTokens.defaultLineSpacing,
  InlineSpan? baseSpan,
}) {
  final styler = _RunStyler(
    colors: colors,
    family: family,
    step: step,
    fontWeight: fontWeight,
    lineSpacing: lineSpacing,
  );

  // The allocation-free early return: no highlight touches this node → the plain
  // span, the same object the caller already built when supplied.
  final overlapping = highlightsForNode(highlights, nodeBase, nodeTextLength);
  if (overlapping.isEmpty) {
    return baseSpan ?? TextSpan(children: _runSpans(runs, styler));
  }

  final segments = _segmentsFor(overlapping, nodeBase, nodeTextLength, palette);

  // Walk the runs in model order. A sup/sub run is emitted unchanged (its
  // WidgetSpan can't carry a background — TC-C-HL-007). A text run is sliced at
  // every highlight boundary inside it via [_splitRun], the inside pieces
  // gaining the winning highlight color while keeping the run's own style.
  final children = <InlineSpan>[];
  var cursor = 0; // local model offset at the start of the current run
  for (final run in runs) {
    final runStart = cursor;
    cursor += run.text.length;

    if (run.style == Fb2InlineStyle.superscript ||
        run.style == Fb2InlineStyle.subscript) {
      children.add(
        _scriptSpan(
          text: run.text,
          isSuper: run.style == Fb2InlineStyle.superscript,
          base: styler.bodyStyle(),
        ),
      );
      continue;
    }
    _splitRun(
      children,
      run.text,
      runStart,
      styler.styleFor(run.style),
      segments,
    );
  }

  return TextSpan(children: children);
}

/// Renders [runs] in a SINGLE [style] (the cite/epigraph/subtitle/heading views,
/// which deliberately apply one role style to every run) with [highlights]
/// painted as a colored background (Epic C / C-S3 — prose roles, C-HIGH-1). Same
/// allocation-free no-highlight contract as [applyHighlights]: zero overlap →
/// the supplied [baseSpan] (identity) or a freshly built uniform span.
///
/// These roles carry no first-line-indent placeholder and no sup/sub runs (they
/// build plain `TextSpan`s today), so the split is a pure run-text slice with no
/// WidgetSpan to preserve.
InlineSpan applyHighlightsUniform({
  required List<Fb2InlineRun> runs,
  required TextStyle style,
  required int nodeBase,
  required int nodeTextLength,
  required List<HighlightSpan> highlights,
  required ReadingPalette palette,
  InlineSpan? baseSpan,
}) {
  final overlapping = highlightsForNode(highlights, nodeBase, nodeTextLength);
  if (overlapping.isEmpty) {
    return baseSpan ??
        TextSpan(
          children: [
            for (final run in runs) TextSpan(text: run.text, style: style),
          ],
        );
  }

  final segments = _segmentsFor(overlapping, nodeBase, nodeTextLength, palette);
  final children = <InlineSpan>[];
  var cursor = 0;
  for (final run in runs) {
    final runStart = cursor;
    cursor += run.text.length;
    _splitRun(children, run.text, runStart, style, segments);
  }
  return TextSpan(children: children);
}

/// Resolves the overlapping [highlights] to node-LOCAL `[start, end)` segments
/// (clamped to the node's model span) + their day/night render color. Later list
/// entries win contested chars (most-recent highlight, TC-C-HL-006).
List<_HlSegment> _segmentsFor(
  List<HighlightSpan> highlights,
  int nodeBase,
  int nodeTextLength,
  ReadingPalette palette,
) =>
    [
      for (final h in highlights)
        _HlSegment(
          start: (h.startOffset - nodeBase).clamp(0, nodeTextLength),
          end: (h.endOffset - nodeBase).clamp(0, nodeTextLength),
          color: HighlightPalette.paletteColor(h.colorId, palette),
        ),
    ];

/// Splits one run's [text] (starting at node-local [runStart]) at every
/// highlight-color boundary in [segments], appending each piece to [out] as a
/// [TextSpan] carrying [runStyle] (plus the winning `backgroundColor` on a
/// covered piece). A piece never crosses a color change, so adjacent
/// same-color highlights coalesce visually and an un-covered piece keeps the
/// bare run style.
void _splitRun(
  List<InlineSpan> out,
  String text,
  int runStart,
  TextStyle runStyle,
  List<_HlSegment> segments,
) {
  final runLen = text.length;
  if (runLen == 0) {
    out.add(TextSpan(text: text, style: runStyle));
    return;
  }
  var sliceStart = 0;
  Color? sliceColor = _colorAt(segments, runStart);
  for (var i = 1; i <= runLen; i++) {
    final colorHere = i < runLen ? _colorAt(segments, runStart + i) : null;
    if (i == runLen || colorHere != sliceColor) {
      out.add(
        TextSpan(
          text: text.substring(sliceStart, i),
          style: sliceColor == null
              ? runStyle
              : runStyle.copyWith(backgroundColor: sliceColor),
        ),
      );
      sliceStart = i;
      sliceColor = colorHere;
    }
  }
}

/// One resolved node-local highlight segment: `[start, end)` (model chars) +
/// the day/night render [color]. Later segments win a contested char.
class _HlSegment {
  const _HlSegment({
    required this.start,
    required this.end,
    required this.color,
  });

  final int start;
  final int end;
  final Color color;
}

/// The winning highlight color at node-local model offset [local], or `null`
/// when no segment covers it. The LAST covering segment wins (most-recent
/// highlight — deterministic overlap, TC-C-HL-006).
Color? _colorAt(List<_HlSegment> segments, int local) {
  Color? winner;
  for (final s in segments) {
    if (local >= s.start && local < s.end) winner = s.color;
  }
  return winner;
}

// ---------------------------------------------------------------------------
// C-CRIT-1 — placeholder-aware content-offset → model-offset translation
// ---------------------------------------------------------------------------

/// Translates an SDK selection **content offset** into a node-local **model**
/// char offset (Epic C / C-CRIT-1). Lives **beside [inlineSpan]** so the two can
/// never drift: it walks the SAME span sequence [inlineSpan] builds, where the
/// SDK's `SelectedContentRange` counts a `WidgetSpan` as a placeholder but our
/// model does not always.
///
/// **The skew (verified empirically against the pinned 3.35.7 SDK):**
///  * the leading **first-line-indent** `WidgetSpan(SizedBox)` (present iff
///    [suppressIndent] is `false`) is **1 content char but 0 model chars** — a
///    selection that starts at the very first letter reports content-offset `1`,
///    not `0`, so we must subtract that one placeholder;
///  * a **sup/sub** `WidgetSpan(Text)` ([_scriptSpan]) counts **its text length**
///    in BOTH content and model space (its child `Text` is a real selectable), so
///    it needs no adjustment;
///  * a plain/styled `TextSpan` counts **its text length** in both spaces.
///
/// So with the indent present, the model offset is `content - 1` (the indent
/// placeholder subtracted), floored at 0 and clamped to the node's
/// [Fb2Node.textLength]; without it, the model offset is `content` (clamped).
/// This is a node-local content↔model clamp — NOT the progress day-delta clamp
/// (`ProgressEngine.pagesReadForDay`, the one AC-NF5 source). The `runs` are
/// accepted so the result is always clamped to the real model length
/// (`runs.fold(text.length)`), never returning a negative or out-of-range offset
/// (TC-C-MAP-006). It is the SINGLE translator both the selection capture
/// ([globalRangeFromNode]) and — in C-S3 — the highlight render reuse
/// (TC-C-GREP-001).
int modelOffsetForContentOffset(
  List<Fb2InlineRun> runs,
  int contentOffset, {
  required bool suppressIndent,
}) {
  final modelLength = _runsModelLength(runs);
  // The leading indent WidgetSpan occupies content position 0 (1 content char,
  // 0 model chars). Everything at/after it shifts back by one; content-offset 0
  // (sitting ON the indent placeholder) resolves to the text start (model 0).
  final raw = suppressIndent ? contentOffset : contentOffset - 1;
  if (raw <= 0) return 0;
  return raw >= modelLength ? modelLength : raw;
}

/// Builds a normalized GLOBAL char range from a node and a node-local SDK
/// content [range] (Epic C / AC-C4): translates both content offsets to model
/// offsets via [modelOffsetForContentOffset], adds the node's [Fb2Node.charOffset],
/// and orders `start <= end` (a backwards drag yields the same span as a forward
/// one over the same chars — TC-C-MAP-007).
({int start, int end}) globalRangeFromNode(
  Fb2Node node,
  List<Fb2InlineRun> runs,
  SelectedContentRange range, {
  required bool suppressIndent,
}) {
  final a = node.charOffset +
      modelOffsetForContentOffset(
        runs,
        range.startOffset,
        suppressIndent: suppressIndent,
      );
  final b = node.charOffset +
      modelOffsetForContentOffset(
        runs,
        range.endOffset,
        suppressIndent: suppressIndent,
      );
  return a <= b ? (start: a, end: b) : (start: b, end: a);
}

/// The summed model-text length of [runs] — the node's char span length in the
/// **model** (matches `Fb2Node.textLength` for a run-backed node). The single
/// clamp ceiling for [modelOffsetForContentOffset].
int _runsModelLength(List<Fb2InlineRun> runs) {
  var total = 0;
  for (final run in runs) {
    total += run.text.length;
  }
  return total;
}

/// A true super/subscript span: the text rendered at [ReadingTokens.
/// scriptSizeFactor] of the surrounding size and shifted off the baseline by
/// [ReadingTokens.scriptBaselineShiftFactor] of the font size (a [TextStyle]
/// alone cannot raise the baseline). [isSuper] raises; otherwise lowers.
WidgetSpan _scriptSpan({
  required String text,
  required bool isSuper,
  required TextStyle base,
}) {
  // Reading styles always carry a non-null fontSize (the resolver sets it).
  final fontSize = base.fontSize!;
  final scriptStyle = base.copyWith(
    fontSize: fontSize * ReadingTokens.scriptSizeFactor,
    height: 1,
  );
  final dy =
      fontSize * ReadingTokens.scriptBaselineShiftFactor * (isSuper ? -1 : 1);
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: Transform.translate(
      offset: Offset(0, dy),
      child: Text(text, style: scriptStyle),
    ),
  );
}

// ---------------------------------------------------------------------------
// Selection-aware prose text (Epic C / C-S2 — per-node selection capture)
// ---------------------------------------------------------------------------

/// A `Text.rich` for a **prose** node that, when [selectionTracker] is non-null
/// (the reader is in selection mode), wraps itself in a per-node
/// `SelectionListener` and registers with the tracker so its LOCAL SDK
/// `SelectedContentRange` maps to a GLOBAL char range (Epic C / C-S2 / AC-C4).
///
/// When [selectionTracker] is `null` (normal reading), it is a **plain**
/// `Text.rich` — byte-identical to the pre-Epic-C render, so the no-selection
/// path pays zero added cost and the existing inline-span/lazy specs stay green.
///
/// The per-node `SelectionListenerNotifier` is owned here (created in
/// [State.initState], disposed in [State.dispose]); registration uses [node] as
/// the stable key (each `Fb2Node` is a distinct instance) so the tracker can
/// drop the node when this view is disposed (scrolled out of the lazy window) —
/// which is exactly why capture is **lazy-`ScrollablePositionedList`-safe**.
class _SelectableProseText extends StatefulWidget {
  const _SelectableProseText({
    required this.node,
    required this.runs,
    required this.span,
    required this.suppressIndent,
    required this.selectionTracker,
    this.textAlign,
  });

  /// The node identity (the stable tracker registration key + the `charOffset`
  /// the local→global mapping anchors on).
  final Fb2Node node;

  /// The node's model runs (for the translator + text reconstruction).
  final List<Fb2InlineRun> runs;

  /// The already-built inline span (with any first-line indent placeholder).
  final InlineSpan span;

  /// Whether this node's span carries a leading first-line-indent placeholder
  /// (only the body role with no suppression does) — the C-CRIT-1 input.
  final bool suppressIndent;

  /// The aggregating tracker, or `null` in normal reading (plain `Text.rich`).
  final ReaderSelectionTracker? selectionTracker;

  /// Optional text alignment (body justifies; defaults to start otherwise).
  final TextAlign? textAlign;

  @override
  State<_SelectableProseText> createState() => _SelectableProseTextState();
}

class _SelectableProseTextState extends State<_SelectableProseText> {
  SelectionListenerNotifier? _notifier;

  @override
  void initState() {
    super.initState();
    _maybeRegister();
  }

  @override
  void didUpdateWidget(_SelectableProseText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Selection mode toggled, or the node re-flowed (font/size change): refresh
    // the registration inputs (or attach/detach the notifier).
    if (oldWidget.selectionTracker != widget.selectionTracker) {
      _unregister();
      _notifier?.dispose();
      _notifier = null;
      _maybeRegister();
    } else if (widget.selectionTracker != null && _notifier != null) {
      widget.selectionTracker!.register(
        key: widget.node,
        notifier: _notifier!,
        node: widget.node,
        runs: widget.runs,
        suppressIndent: widget.suppressIndent,
      );
    }
  }

  void _maybeRegister() {
    final tracker = widget.selectionTracker;
    if (tracker == null) return;
    final notifier = _notifier ??= SelectionListenerNotifier();
    tracker.register(
      key: widget.node,
      notifier: notifier,
      node: widget.node,
      runs: widget.runs,
      suppressIndent: widget.suppressIndent,
    );
  }

  void _unregister() => widget.selectionTracker?.unregister(widget.node);

  @override
  void dispose() {
    _unregister();
    _notifier?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Text.rich(widget.span, textAlign: widget.textAlign);
    final tracker = widget.selectionTracker;
    if (tracker == null || _notifier == null) return text;
    return SelectionListener(
      selectionNotifier: _notifier!,
      child: text,
    );
  }
}

// ---------------------------------------------------------------------------
// Paragraph (body) — book typography: justify + tuned leading + first-line
// indent (fb2-rich-formatting Round 2 / AC-F1).
// ---------------------------------------------------------------------------

/// An ordinary body paragraph rendered with **book typography** (Round 2):
///  * **alignment** — the single [kBodyTextAlign] knob (default justify;
///    one-line-flippable to ragged-right if it reads poorly — AC-F1/F1b);
///  * **line-height** — the tuned per-step body leading, applied by the body
///    [ReadingTextStyles] (`bodySizeSteps[step].height`);
///  * **first-line indent** — a leading [WidgetSpan]+[SizedBox] sized
///    `bodyFontSize * bodyFirstLineIndentEm`, **suppressed** (no indent) for an
///    opening paragraph ([suppressIndent] — set by [ReaderListItem] after a
///    heading / `<empty-line>` / at the book start).
///
/// **Why a [WidgetSpan]+[SizedBox] and not a leading whitespace [TextSpan]:** a
/// whitespace span is selectable text, so it leaks a phantom leading character
/// into a `SelectionArea` copy (AC-NF3). A [SizedBox] placeholder carries no
/// selectable text — the `SelectableRegion` copy skips it — so the copied text
/// is exactly the paragraph runs, artifact-free (proven by TC-FMT-SELECT-001).
class _ParagraphView extends StatelessWidget {
  const _ParagraphView({
    required this.node,
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
    required this.palette,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
    this.highlights = const [],
    this.suppressIndent = false,
    this.selectionTracker,
    this.hyphenator = const NoopReadingHyphenator(),
  });

  final Fb2Node node;
  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  /// The active body font weight + line spacing (reader-display-2), threaded into
  /// the body style + highlight split so the prose renders at the chosen weight/
  /// leading.
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  /// The body-hyphenation seam (the "text wrapping" feature). Consulted ONLY on
  /// the gated plain/no-highlight/no-selection path (see [build]); the no-op
  /// default leaves every other call site rendering plain ragged-right.
  final ReadingHyphenator hyphenator;

  /// This node's overlapping highlights (Epic C / C-S3); empty → the
  /// allocation-free no-highlight path.
  final List<HighlightSpan> highlights;

  /// The active reading palette (the day/night highlight color source).
  final ReadingPalette palette;

  /// Whether to drop the first-line indent (an opening paragraph — AC-F1).
  final bool suppressIndent;

  /// The selection tracker (Epic C / C-S2), or `null` in normal reading.
  final ReaderSelectionTracker? selectionTracker;

  @override
  Widget build(BuildContext context) {
    // An empty paragraph (from <empty-line>) keeps vertical rhythm.
    if (runs.isEmpty) {
      return const SizedBox(height: AppSpacing.lg);
    }

    // The "text wrapping" gate — offset-safe BY CONSTRUCTION. Hyphenate ONLY a
    // plain body paragraph that (a) has no active selection capture and (b) has
    // no overlapping highlight. On exactly that path there is no offset consumer:
    // no `SelectionListener` registration (C-CRIT-1) and no highlight run-split
    // (C-S3). So inserting REAL hyphens + line breaks at RENDER time cannot desync
    // the char-offset model — `.text` / `node.textLength` are never touched, and
    // the selection/highlight paths below render byte-identically to before. A
    // styled run, any highlight, or selection mode all fall through to the
    // unchanged `Text.rich` path.
    final isPlain = runs.every((r) => r.style == Fb2InlineStyle.plain);
    final hasHighlight =
        highlightsForNode(highlights, node.charOffset, node.textLength)
            .isNotEmpty;
    if (isPlain && selectionTracker == null && !hasHighlight) {
      return _buildHyphenated();
    }

    // Epic C / C-S3: paint any overlapping highlight as a colored background by
    // splitting the runs (allocation-free early return when none overlaps, so a
    // book with no highlights renders byte-identically to pre-epic — TC-C-HL-001
    // / TC-C-RENDER-004). The highlight split happens on the BODY span, BEFORE
    // the indent WidgetSpan is prepended (the indent box is left untouched).
    final body = applyHighlights(
      runs: runs,
      colors: colors,
      family: family,
      step: step,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
      nodeBase: node.charOffset,
      nodeTextLength: node.textLength,
      highlights: highlights,
      palette: palette,
    );

    // The first-line indent: a leading fixed-width box, sized em-relative to the
    // active body font size so it scales with the chosen step. Suppressed for an
    // opening paragraph (book convention). The body style carries the tuned
    // line-height via the step's `height`, so leading is already applied.
    final InlineSpan span;
    if (suppressIndent) {
      span = body;
    } else {
      final bodySize = ReadingTextStyles.resolve(
        family: family,
        step: step,
        role: ReadingTextRole.body,
      ).fontSize!;
      final indent = bodySize * ReadingTokens.bodyFirstLineIndentEm;
      span = TextSpan(
        children: [
          // Selection-safe indent (AC-NF3): a non-textual placeholder the
          // SelectionArea copy skips — never a leading whitespace run.
          WidgetSpan(child: SizedBox(width: indent)),
          body,
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      // Task 1 / AC-1A: a plain `Text.rich` (NOT `SelectableText.rich`). A
      // SelectableText installs its own tap/long-press gesture recognizer that
      // competed with the canvas tap-to-reveal (the "several taps to reveal"
      // bug). Selection is now opt-in: the reader wraps the list in a
      // `SelectionArea` only in selection mode (AC-1B), so in normal mode the
      // tap is free for the overlay. Epic C / C-S2: in selection mode the text
      // is wrapped in a per-node `SelectionListener` (via [_SelectableProseText])
      // so its local range maps to a global char offset (the indent placeholder
      // is the C-CRIT-1 `suppressIndent` input).
      child: _SelectableProseText(
        node: node,
        runs: runs,
        span: span,
        suppressIndent: suppressIndent,
        selectionTracker: selectionTracker,
        textAlign: kBodyTextAlign,
      ),
    );
  }

  /// Renders a **plain** body paragraph ragged-right with real-hyphen word
  /// breaking (the "text wrapping" feature). A [LayoutBuilder] supplies the
  /// laid-out column width to the [ReadingHyphenator], which returns a `\n`-broken,
  /// `-`-hyphenated string fitted to it (or the text unchanged when not ready /
  /// when it already fits). The string is fitted to `width − indent` so the
  /// first-line indent never pushes the opening line past the column edge.
  ///
  /// The model text (`.text`) is never mutated — hyphenation is render-only, and
  /// this branch is reached only when no selection/highlight reads node offsets,
  /// so the char-offset invariants are untouched. There is no `SelectionListener`
  /// here (selection mode takes the other branch), so a plain [Text.rich] suffices.
  Widget _buildHyphenated() {
    final bodyStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.body,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingText);
    final text = runs.map((r) => r.text).join();
    final indent = suppressIndent
        ? 0.0
        : bodyStyle.fontSize! * ReadingTokens.bodyFirstLineIndentEm;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wrapped = hyphenator.wrapHyphenated(
            text,
            bodyStyle,
            constraints.maxWidth - indent,
          );
          return Text.rich(
            TextSpan(
              children: [
                // The selection-safe first-line indent (a non-textual box —
                // mirrors the other branch). Suppressed for an opening paragraph.
                if (!suppressIndent) WidgetSpan(child: SizedBox(width: indent)),
                TextSpan(text: wrapped, style: bodyStyle),
              ],
            ),
            textAlign: kBodyTextAlign,
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Quote (cite / epigraph) — indented italic with a per-node left rule
// ---------------------------------------------------------------------------

/// A cite/epigraph quote line (AC-F2/F4): an indented italic line with a
/// **per-node** left rule. The rule is rendered per item (not one container
/// around the whole block) — consecutive quote nodes read as a continuous
/// bordered block while keeping the flat 1-node-per-paragraph navigation
/// invariant (each quote `<p>` stays its own top-level node).
class _QuoteView extends StatelessWidget {
  const _QuoteView({
    required this.node,
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
    required this.palette,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
    this.highlights = const [],
    this.selectionTracker,
  });

  final Fb2Node node;
  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;
  final List<HighlightSpan> highlights;
  final ReadingPalette palette;
  final ReaderSelectionTracker? selectionTracker;

  @override
  Widget build(BuildContext context) {
    if (runs.isEmpty) return const SizedBox(height: AppSpacing.sm);
    final quoteStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.quote,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingText);
    return _BlockQuoteContainer(
      colors: colors,
      // A quote line has NO first-line-indent placeholder, so suppressIndent is
      // true (content-offset == model-offset for it). Epic C / C-S3: a single-
      // style run-split paints any overlapping highlight (allocation-free when
      // none overlaps).
      child: _SelectableProseText(
        node: node,
        runs: runs,
        span: applyHighlightsUniform(
          runs: runs,
          style: quoteStyle,
          nodeBase: node.charOffset,
          nodeTextLength: node.textLength,
          highlights: highlights,
          palette: palette,
        ),
        suppressIndent: true,
        selectionTracker: selectionTracker,
      ),
    );
  }
}

/// The shared per-node quote chrome: a left inset + a left rule hairline +
/// trailing gap (used by both cite and epigraph roles — AC-F2/F4). Kept tokens-
/// only so the quote look is defined once.
class _BlockQuoteContainer extends StatelessWidget {
  const _BlockQuoteContainer({required this.colors, required this.child});

  final ReadingThemeColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: ReadingTokens.quoteIndent,
        bottom: AppSpacing.sm,
      ),
      child: Container(
        padding: const EdgeInsets.only(left: ReadingTokens.quoteRuleGap),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: colors.readingDivider,
              width: ReadingTokens.quoteRuleWidth,
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Text-author — right-aligned within the reading column, italic, em-dash
// ---------------------------------------------------------------------------

/// A `<text-author>` attribution (AC-F3): right-aligned within the reading
/// column (the `ReadingMargin` padding is applied by the list, so aligning right
/// here lands at the text-column edge, not the screen edge), italic, prefixed
/// with an em-dash — the conventional "— Author" attribution. This is the fix
/// for the owner's "letter on the right half" rendering as plain left text.
class _TextAuthorView extends StatelessWidget {
  const _TextAuthorView({
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  @override
  Widget build(BuildContext context) {
    final style = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.attribution,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingTextSecondary);
    final text = runs.map((r) => r.text).join();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Text.rich(
        // The em-dash is decorative chrome (not part of the counted content).
        TextSpan(text: '— $text', style: style),
        textAlign: TextAlign.right,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Subtitle — centered sub-heading
// ---------------------------------------------------------------------------

/// A `<subtitle>` centered sub-heading (AC-F5).
class _SubtitleView extends StatelessWidget {
  const _SubtitleView({
    required this.node,
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
    required this.palette,
    this.highlights = const [],
    this.selectionTracker,
  });

  final Fb2Node node;
  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final List<HighlightSpan> highlights;
  final ReadingPalette palette;
  final ReaderSelectionTracker? selectionTracker;

  @override
  Widget build(BuildContext context) {
    final style = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.subtitle,
    ).copyWith(color: colors.readingText);
    return Padding(
      padding: const EdgeInsets.only(
        top: AppSpacing.lg,
        bottom: AppSpacing.md,
      ),
      child: _SelectableProseText(
        node: node,
        runs: runs,
        // Epic C / C-S3: highlight split over the single subtitle style.
        span: applyHighlightsUniform(
          runs: runs,
          style: style,
          nodeBase: node.charOffset,
          nodeTextLength: node.textLength,
          highlights: highlights,
          palette: palette,
        ),
        suppressIndent: true,
        selectionTracker: selectionTracker,
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scene break — centered ornament
// ---------------------------------------------------------------------------

/// A scene-break ornament (AC-F5): a centered, spaced asterism. The source text
/// was asterisks-only; we render a consistent ornament rather than the raw
/// characters so every scene break reads the same.
class _SceneBreakView extends StatelessWidget {
  const _SceneBreakView({required this.colors});

  final ReadingThemeColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Center(
        child: Text(
          '⁂', // asterism — the conventional scene-break ornament
          style: TextStyle(
            color: colors.readingTextSecondary,
            fontSize: ReadingTokens.sceneBreakOrnamentSize,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Heading — centered, level hierarchy
// ---------------------------------------------------------------------------

class _HeadingView extends StatelessWidget {
  const _HeadingView({
    required this.node,
    required this.runs,
    required this.level,
    required this.colors,
    required this.family,
    required this.step,
    required this.palette,
    this.highlights = const [],
    this.selectionTracker,
  });

  final Fb2Node node;
  final List<Fb2InlineRun> runs;
  final int level;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final List<HighlightSpan> highlights;
  final ReadingPalette palette;
  final ReaderSelectionTracker? selectionTracker;

  @override
  Widget build(BuildContext context) {
    final base = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.title,
    ).copyWith(color: colors.readingText);
    // Level hierarchy (AC-F6): a deeper section title renders a notch smaller so
    // Book One > Chapter I reads as a hierarchy. Clamped so it never drops below
    // the body size.
    final shrink = ((level - 1) * ReadingTokens.headingLevelShrink)
        .clamp(0.0, ReadingTokens.headingShrinkCap);
    final style = base.copyWith(fontSize: base.fontSize! - shrink);
    // Top-level titles get more opening air than nested ones.
    final topPad = level <= 1 ? AppSpacing.xl : AppSpacing.lg;
    return Padding(
      padding: EdgeInsets.only(top: topPad, bottom: AppSpacing.md),
      // Task 1 / AC-1A: `Text.rich`, not `SelectableText.rich` (see paragraph).
      // Epic C / C-S3: highlight split over the single heading style.
      child: _SelectableProseText(
        node: node,
        runs: runs,
        span: applyHighlightsUniform(
          runs: runs,
          style: style,
          nodeBase: node.charOffset,
          nodeTextLength: node.textLength,
          highlights: highlights,
          palette: palette,
        ),
        suppressIndent: true,
        selectionTracker: selectionTracker,
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Image (lazy decode + cacheWidth cap — the OOM guard) — centered + capped
// ---------------------------------------------------------------------------

/// An inline FB2 image, decoded **lazily** with a bounded [cacheWidth] (Eng C7 /
/// AC-PERF), rendered **centered** and **height-capped** so a large image never
/// dominates a page (AC-F11), with an optional [caption] line below it. Built
/// only when its node scrolls on-screen (the `ScrollablePositionedList.builder`
/// guarantee); a missing/undecodable binary degrades to a captioned placeholder
/// (never a broken-image glyph — AC-CONTENT-LEGIBLE / design-spec E.1).
class ReaderImageView extends StatelessWidget {
  const ReaderImageView({
    required this.binaryId,
    required this.binaries,
    required this.colors,
    required this.family,
    required this.step,
    this.caption,
    this.cacheWidth = kReaderImageCacheWidth,
    super.key,
  });

  final String binaryId;
  final Map<String, Uint8List> binaries;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  /// The optional caption (`<image>` title/alt), rendered under the image.
  final String? caption;

  /// The decode width cap passed to [Image.memory] — bounds the rasterised
  /// bitmap regardless of the source image's pixel size.
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final bytes = binaries[binaryId];
    final captionStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
    ).copyWith(color: colors.readingTextSecondary);
    final maxHeight = MediaQuery.sizeOf(context).height *
        ReadingTokens.imageMaxHeightFraction;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: bytes == null
                  ? _placeholder(captionStyle)
                  : Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      // The lazy-decode OOM guard: cap the decoded width (C7).
                      cacheWidth: cacheWidth,
                      // A decode failure degrades to the captioned placeholder.
                      errorBuilder: (context, error, stack) =>
                          _placeholder(captionStyle),
                    ),
            ),
          ),
          if (caption != null && caption!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                caption!,
                style: captionStyle,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  Widget _placeholder(TextStyle captionStyle) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text('[image]', style: captionStyle),
        ),
      );
}

// ---------------------------------------------------------------------------
// Verse (stanza-grouped, centered)
// ---------------------------------------------------------------------------

/// A `<poem>` rendered with **stanza grouping** (AC-F7): lines within a stanza
/// are tight; a larger gap separates stanzas. Verse is centered as a block and
/// indented, the conventional poetry treatment.
class _VerseView extends StatelessWidget {
  const _VerseView({
    required this.stanzas,
    required this.colors,
    required this.family,
    required this.step,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  final List<Fb2VerseStanza> stanzas;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var s = 0; s < stanzas.length; s++) ...[
            if (s > 0) const SizedBox(height: AppSpacing.md),
            for (final line in stanzas[s].lines)
              // Task 1 / AC-1A: `Text.rich`, not `SelectableText.rich`.
              Text.rich(
                inlineSpan(
                  runs: line,
                  colors: colors,
                  family: family,
                  step: step,
                  fontWeight: fontWeight,
                  lineSpacing: lineSpacing,
                ),
                textAlign: TextAlign.center,
              ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Table (linearised, legible degradation)
// ---------------------------------------------------------------------------

class _TableView extends StatelessWidget {
  const _TableView({
    required this.rows,
    required this.colors,
    required this.family,
    required this.step,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  final List<List<String>> rows;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  @override
  Widget build(BuildContext context) {
    final bodyStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.body,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingText);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Table(
        border: TableBorder.all(color: colors.readingDivider),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        children: [
          for (final row in rows)
            TableRow(
              children: [
                for (final cell in row)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Text(cell, style: bodyStyle),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Footnote marker (reachable, styled — popup deferred to Phase-2)
// ---------------------------------------------------------------------------

class _FootnoteView extends StatelessWidget {
  const _FootnoteView({
    required this.footnote,
    required this.colors,
    required this.family,
    required this.step,
    this.fontWeight = ReadingTokens.defaultFontWeight,
    this.lineSpacing = ReadingTokens.defaultLineSpacing,
  });

  final Fb2Footnote footnote;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final ReadingFontWeight fontWeight;
  final ReadingLineSpacing lineSpacing;

  @override
  Widget build(BuildContext context) {
    final markerStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingLink, fontWeight: FontWeight.w700);
    final noteStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
      fontWeight: fontWeight,
      lineSpacing: lineSpacing,
    ).copyWith(color: colors.readingTextSecondary);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      // Task 1 / AC-1A: `Text.rich`, not `SelectableText.rich`.
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '${footnote.marker} ', style: markerStyle),
            if (footnote.noteText.isNotEmpty)
              TextSpan(text: footnote.noteText, style: noteStyle),
          ],
        ),
      ),
    );
  }
}
