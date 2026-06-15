// C-S2 / C-CRIT-1 — the placeholder-aware content-offset → model-offset
// translator (`modelOffsetForContentOffset`) + `globalRangeFromNode`, living
// beside `inlineSpan` in `reader_node_view.dart`. Pure (no pump), mirrors
// `synthetic_pages_test.dart` purity.
//
// The SDK's `SelectedContentRange` offset counts `WidgetSpan`s: the first-line
// indent `WidgetSpan(SizedBox)` is 1 CONTENT char but 0 MODEL chars; a sup/sub
// `WidgetSpan(Text)` counts its text length in BOTH spaces; a `TextSpan` counts
// its text length. (All three rules verified empirically against the pinned
// 3.35.7 SDK — see the spike-gate widget test.)
//
//  * TC-C-MAP-001 — plain, no indent: content == model.
//  * TC-C-MAP-002 — indent present: the indent box is 0 model chars.
//  * TC-C-MAP-003 — a sup/sub counts its TEXT LENGTH (1 for '2', 2 for 'th').
//  * TC-C-MAP-004 — multi-run (emphasis/strong) sums TextSpan lengths.
//  * TC-C-MAP-005 — indent + script combined: both rules in one node.
//  * TC-C-MAP-006 — boundary offsets (0 and node end) clamp, never throw.
//  * TC-C-MAP-007 — globalRangeFromNode adds charOffset + orders start <= end.
//  * TC-C-MAP-008 — the translator's placeholder model matches inlineSpan's.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

void main() {
  // ---------------------------------------------------------------------------
  // TC-C-MAP-001 — plain paragraph, no indent, single TextSpan.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-001: plain paragraph, suppressIndent — content-offset == '
      'model-offset', () {
    final runs = [const Fb2InlineRun('the quick brown fox')]; // length 19
    expect(
      modelOffsetForContentOffset(runs, 0, suppressIndent: true),
      0,
    );
    expect(
      modelOffsetForContentOffset(runs, 4, suppressIndent: true),
      4,
    );
    expect(
      modelOffsetForContentOffset(runs, 19, suppressIndent: true),
      19,
    );

    // globalRangeFromNode over (4, 9) → (charOffset+4, charOffset+9).
    final node = Fb2Paragraph(charOffset: 1000, runs: runs);
    final r = globalRangeFromNode(
      node,
      runs,
      const SelectedContentRange(startOffset: 4, endOffset: 9),
      suppressIndent: true,
    );
    expect(r.start, 1004);
    expect(r.end, 1009);
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-002 — first-line indent present: the indent box is 0 model chars.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-002: indent present — the indent WidgetSpan counts 0 model '
      'chars (the C-CRIT-1 make-or-break)', () {
    final runs = [const Fb2InlineRun('the quick brown fox')];
    // The SDK content layout has ONE leading placeholder before 't', so the
    // first letter is content-offset 1, the 5th letter content-offset 5.
    expect(
      modelOffsetForContentOffset(runs, 1, suppressIndent: false),
      0, // first letter 't' → model 0, NOT 1
    );
    expect(
      modelOffsetForContentOffset(runs, 5, suppressIndent: false),
      4, // 5th letter → model 4
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-003 — a sup/sub WidgetSpan counts its TEXT LENGTH model chars.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-003: a sup/sub WidgetSpan counts its text length (1 for "2", '
      '2 for "th")', () {
    // 'H' + '2'(sub) + 'O and more' — model length 1+1+10 = 12. No indent, so
    // content == model (the script counts its text length in BOTH spaces).
    final runs = [
      const Fb2InlineRun('H'),
      const Fb2InlineRun('2', style: Fb2InlineStyle.subscript),
      const Fb2InlineRun('O and more'),
    ];
    // Before the script: 'H' at 0.
    expect(modelOffsetForContentOffset(runs, 0, suppressIndent: true), 0);
    // Inside/after the 1-char script: 'O' (after 'H2') is at model 2.
    expect(modelOffsetForContentOffset(runs, 2, suppressIndent: true), 2);
    expect(modelOffsetForContentOffset(runs, 12, suppressIndent: true), 12);

    // A 2-char superscript 'th' contributes 2 chars: 'H' + 'th'(sup) + 'O…'.
    final runs2 = [
      const Fb2InlineRun('H'),
      const Fb2InlineRun('th', style: Fb2InlineStyle.superscript),
      const Fb2InlineRun('O and more'),
    ];
    // 'O' after 'Hth' is at model 3.
    expect(modelOffsetForContentOffset(runs2, 3, suppressIndent: true), 3);
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-004 — multi-run paragraph (emphasis/strong as TextSpans).
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-004: multi-run paragraph (emphasis/strong TextSpans) sums '
      'lengths', () {
    // 'the ' + 'quick'(emph) + ' ' + 'brown'(strong) + ' fox' — all TextSpans.
    final runs = [
      const Fb2InlineRun('the '),
      const Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
      const Fb2InlineRun(' '),
      const Fb2InlineRun('brown', style: Fb2InlineStyle.strong),
      const Fb2InlineRun(' fox'),
    ];
    for (final c in [4, 9, 10, 15, 19]) {
      expect(
        modelOffsetForContentOffset(runs, c, suppressIndent: true),
        c,
        reason: 'content == model at run boundary $c (no placeholders)',
      );
    }
    // globalRangeFromNode (4, 9) selects exactly 'quick'.
    final node = Fb2Paragraph(charOffset: 0, runs: runs);
    final r = globalRangeFromNode(
      node,
      runs,
      const SelectedContentRange(startOffset: 4, endOffset: 9),
      suppressIndent: true,
    );
    expect(r.start, 4);
    expect(r.end, 9);
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-005 — indent + sup/sub combined: both rules in one node.
  // ---------------------------------------------------------------------------
  test('TC-C-MAP-005: indent + script combined — both placeholder rules apply',
      () {
    // 'E = mc' + '2'(sup) + ' exactly' — model 6+1+8 = 15. With indent, the SDK
    // content layout is: [indent box], 'E = mc', [script '2'], ' exactly' →
    // content length 16. The space before 'exactly' lands at content-offset 8
    // ('E = mc2' = 7 model + 1 indent = content 8) → model 7.
    final runs = [
      const Fb2InlineRun('E = mc'),
      const Fb2InlineRun('2', style: Fb2InlineStyle.superscript),
      const Fb2InlineRun(' exactly'),
    ];
    expect(
      modelOffsetForContentOffset(runs, 8, suppressIndent: false),
      7, // == 'E = mc2'.length
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-006 — boundary content-offsets clamp correctly.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-006: boundary content-offsets (0 and node end) clamp, never '
      'throw', () {
    final runs = [
      const Fb2InlineRun('the '),
      const Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
      const Fb2InlineRun(' '),
      const Fb2InlineRun('brown', style: Fb2InlineStyle.strong),
      const Fb2InlineRun(' fox'),
    ]; // model length 19; indented → content length 20.
    final node = Fb2Paragraph(charOffset: 0, runs: runs);
    final modelLen = node.textLength; // 19

    // Content-offset 0 (ON the indent placeholder) → model 0, never -1.
    expect(modelOffsetForContentOffset(runs, 0, suppressIndent: false), 0);
    // The max content-offset (one past the last char) → model == textLength.
    expect(
      modelOffsetForContentOffset(runs, 20, suppressIndent: false),
      modelLen,
    );
    // An over-large offset still clamps (never > textLength).
    expect(
      modelOffsetForContentOffset(runs, 9999, suppressIndent: false),
      modelLen,
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-007 — globalRangeFromNode adds charOffset and orders start <= end.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-007: globalRangeFromNode adds charOffset + normalizes a '
      'backwards drag', () {
    final runs = [
      const Fb2InlineRun('the '),
      const Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
      const Fb2InlineRun(' '),
      const Fb2InlineRun('brown', style: Fb2InlineStyle.strong),
      const Fb2InlineRun(' fox'),
    ];
    final node = Fb2Paragraph(charOffset: 5000, runs: runs);
    // A backwards drag: end (4) before start (9).
    final r = globalRangeFromNode(
      node,
      runs,
      const SelectedContentRange(startOffset: 9, endOffset: 4),
      suppressIndent: true,
    );
    expect(r.start, 5004);
    expect(r.end, 5009);
    // Same span as a forward drag over the same chars.
    final forward = globalRangeFromNode(
      node,
      runs,
      const SelectedContentRange(startOffset: 4, endOffset: 9),
      suppressIndent: true,
    );
    expect(r.start, forward.start);
    expect(r.end, forward.end);
  });

  // ---------------------------------------------------------------------------
  // TC-C-MAP-008 — the translator walks the SAME span model inlineSpan builds.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-MAP-008: the translator placeholder model matches inlineSpan '
      '(indent 0, script = text length, TextSpan = length)', () {
    final runs = [
      const Fb2InlineRun('E = mc'),
      const Fb2InlineRun('2', style: Fb2InlineStyle.superscript),
      const Fb2InlineRun(' exactly'),
    ];

    // Build the spans inlineSpan emits and count the placeholder/text model
    // contribution of each, mirroring the translator's assumed sequence.
    final body = inlineSpan(
      runs: runs,
      colors: ReadingThemeColors.paper,
      family: ReadingFontFamily.serif,
      step: ReadingFontSizeStep.md,
    ) as TextSpan;

    // The body children: a TextSpan('E = mc'), a script WidgetSpan('2'), a
    // TextSpan(' exactly'). The script WidgetSpan contributes its text length;
    // each TextSpan contributes its text length; an indent WidgetSpan (added by
    // _ParagraphView when !suppressIndent) contributes 0 model chars.
    var modelFromSpans = 0;
    for (final child in body.children!) {
      if (child is WidgetSpan) {
        // A script span wraps a Text whose data is the run text.
        final inner = child.child;
        if (inner is Transform && inner.child is Text) {
          modelFromSpans += (inner.child! as Text).data!.length;
        }
        // (a SizedBox indent placeholder contributes 0 — none here, body span)
      } else if (child is TextSpan && child.text != null) {
        modelFromSpans += child.text!.length;
      }
    }
    // The model length the translator clamps to equals the span-derived length.
    final translatorModelLen =
        modelOffsetForContentOffset(runs, 99999, suppressIndent: true);
    expect(translatorModelLen, modelFromSpans);
    expect(
      translatorModelLen,
      Fb2Paragraph(charOffset: 0, runs: runs).textLength,
    );
  });
}
