// C-S3 — the pure `applyHighlights` span-split (prose roles only — C-HIGH-1),
// living beside `inlineSpan` in `reader_node_view.dart`. Pure (no pump), mirrors
// `model_offset_mapping_test.dart` / `synthetic_pages_test.dart` purity.
//
// `applyHighlights` walks the SAME run sequence `inlineSpan` builds: it splits
// any run text that falls within a highlight's local span and sets
// `backgroundColor: paletteColor(colorId, palette)` on the inside piece, while
// leaving the sup/sub + first-line-indent `WidgetSpan`s structurally untouched.
//
//  * TC-C-HL-001 — no overlap → identical span (allocation-free early return).
//  * TC-C-HL-002 — a highlight inside one run sets backgroundColor on the inside.
//  * TC-C-HL-003 — a highlight straddling a run boundary splits both runs.
//  * TC-C-HL-004 — a highlight over multiple runs colors all, keeps each style.
//  * TC-C-HL-005 — a full-node highlight colors every run; partial clips to node.
//  * TC-C-HL-006 — overlapping highlights are deterministic, never crash.
//  * TC-C-HL-007 — sup/sub + indent WidgetSpans are left untouched.
//  * TC-C-HL-008 — verse/table/footnote/image render NO highlight (C-HIGH-1).
//  * TC-C-HL-009 — applyHighlights shares the same span model as inlineSpan.
//  * TC-C-HL-010 — a highlight over ONLY a script (sup/sub) run paints no
//    background and leaves the WidgetSpan structurally untouched.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

/// A small Highlight-like local record (the pure helper only needs offsets +
/// colorId, so the unit tests don't carry the full domain object).
HighlightSpan _hl(int start, int end, int colorId) =>
    HighlightSpan(startOffset: start, endOffset: end, colorId: colorId);

const _palette = ReadingPalette.paper;

/// Recursively collects every leaf `TextSpan` (text != null) of [span], in order.
List<TextSpan> _textLeaves(InlineSpan span) {
  final out = <TextSpan>[];
  void walk(InlineSpan s) {
    if (s is TextSpan) {
      if (s.text != null) out.add(s);
      for (final c in s.children ?? const <InlineSpan>[]) {
        walk(c);
      }
    }
  }

  walk(span);
  return out;
}

/// The concatenated visible text of every leaf TextSpan (ignores WidgetSpans).
String _flatText(InlineSpan span) =>
    _textLeaves(span).map((s) => s.text).join();

void main() {
  // The base spans for a run list — what a body paragraph (no indent) builds.
  InlineSpan baseSpan(List<Fb2InlineRun> runs) => inlineSpan(
        runs: runs,
        colors: ReadingThemeColors.paper,
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
      );

  InlineSpan withHighlights(
    List<Fb2InlineRun> runs,
    int nodeBase,
    List<HighlightSpan> highlights,
  ) =>
      applyHighlights(
        runs: runs,
        colors: ReadingThemeColors.paper,
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        nodeBase: nodeBase,
        nodeTextLength: _len(runs),
        highlights: highlights,
        palette: _palette,
      );

  // ---------------------------------------------------------------------------
  // TC-C-HL-001 — no overlap → identical span (allocation-free early return).
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-001: no overlapping highlight → the existing inlineSpan output '
      'unchanged (allocation-free)', () {
    final runs = [const Fb2InlineRun('the quick brown fox')]; // [0,19)

    // (a) an empty highlight list.
    final empty = applyHighlights(
      runs: runs,
      colors: ReadingThemeColors.paper,
      family: ReadingFontFamily.serif,
      step: ReadingFontSizeStep.md,
      nodeBase: 0,
      nodeTextLength: 19,
      highlights: const [],
      palette: _palette,
    );
    expect(_flatText(empty), 'the quick brown fox');
    // No backgroundColor anywhere.
    expect(
      _textLeaves(empty).any((s) => s.style?.backgroundColor != null),
      isFalse,
    );

    // (b) highlights entirely OUTSIDE [nodeBase, nodeBase+textLength).
    final node = Fb2Paragraph(charOffset: 1000, runs: runs); // span [1000,1019)
    final outside = applyHighlights(
      runs: runs,
      colors: ReadingThemeColors.paper,
      family: ReadingFontFamily.serif,
      step: ReadingFontSizeStep.md,
      nodeBase: node.charOffset,
      nodeTextLength: node.textLength,
      highlights: [_hl(100, 200, 0), _hl(2000, 2050, 1)],
      palette: _palette,
    );
    expect(
      _textLeaves(outside).any((s) => s.style?.backgroundColor != null),
      isFalse,
    );

    // The no-highlight branch returns the SAME object the plain builder makes
    // (identity — zero per-frame allocation for a book with no highlights).
    final plain = baseSpan(runs);
    final none = applyHighlights(
      runs: runs,
      colors: ReadingThemeColors.paper,
      family: ReadingFontFamily.serif,
      step: ReadingFontSizeStep.md,
      nodeBase: 0,
      nodeTextLength: 19,
      highlights: const [],
      palette: _palette,
      baseSpan: plain,
    );
    expect(identical(none, plain), isTrue);
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-002 — a highlight fully inside one run.
  // ---------------------------------------------------------------------------
  test('TC-C-HL-002: a highlight inside one run colors only the inside piece',
      () {
    final runs = [const Fb2InlineRun('the quick brown fox')];
    // highlight 'quick' = local [4, 9).
    final span = withHighlights(runs, 0, [_hl(4, 9, 0)]);

    final leaves = _textLeaves(span);
    expect(leaves.map((s) => s.text).join(), 'the quick brown fox');
    // The 'quick' piece carries the background; the others don't.
    final colored = leaves.where((s) => s.style?.backgroundColor != null);
    expect(colored.map((s) => s.text), ['quick']);
    expect(
      colored.single.style!.backgroundColor,
      HighlightPalette.paletteColor(0, _palette),
    );
    // The outer pieces carry no background.
    expect(
      leaves
          .where((s) => s.style?.backgroundColor == null)
          .map((s) => s.text)
          .join(),
      'the  brown fox',
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-003 — a highlight straddling a run boundary splits both runs.
  // ---------------------------------------------------------------------------
  test('TC-C-HL-003: a highlight straddling a run boundary splits both runs',
      () {
    final runs = [
      const Fb2InlineRun('the '), // [0,4)
      const Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis), // [4,9)
      const Fb2InlineRun(' brown fox'), // [9,19)
    ];
    // highlight covers 'e quick' = local [2, 9).
    final span = withHighlights(runs, 0, [_hl(2, 9, 1)]);

    final leaves = _textLeaves(span);
    expect(leaves.map((s) => s.text).join(), 'the quick brown fox');

    final bg = HighlightPalette.paletteColor(1, _palette);
    final colored =
        leaves.where((s) => s.style?.backgroundColor == bg).toList();
    // Highlighted pieces: 'e ' (from the plain run) + 'quick' (the emphasis run).
    expect(colored.map((s) => s.text).join(), 'e quick');
    // The emphasis piece KEEPS its italic style AND gains the background.
    final emph = colored.firstWhere((s) => s.text == 'quick');
    expect(emph.style!.fontStyle, FontStyle.italic);
    // The un-highlighted tail keeps no background.
    final tail = leaves.firstWhere((s) => s.text == ' brown fox');
    expect(tail.style?.backgroundColor, isNull);
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-004 — a highlight over multiple runs colors all, keeps each style.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-004: a highlight spanning multiple runs colors all, retains each '
      'style', () {
    final runs = [
      const Fb2InlineRun('a '), // [0,2)
      const Fb2InlineRun('bold', style: Fb2InlineStyle.strong), // [2,6)
      const Fb2InlineRun(' and '), // [6,11)
      const Fb2InlineRun('code', style: Fb2InlineStyle.code), // [11,15)
      const Fb2InlineRun(' end'), // [15,19)
    ];
    // highlight 'bold and code' = local [2, 15).
    final span = withHighlights(runs, 0, [_hl(2, 15, 2)]);

    final bg = HighlightPalette.paletteColor(2, _palette);
    final leaves = _textLeaves(span);
    expect(leaves.map((s) => s.text).join(), 'a bold and code end');

    final colored =
        leaves.where((s) => s.style?.backgroundColor == bg).toList();
    expect(colored.map((s) => s.text).join(), 'bold and code');
    // 'bold' retains bold; 'code' retains the monospace family.
    final bold = colored.firstWhere((s) => s.text == 'bold');
    expect(bold.style!.fontWeight, FontWeight.w700);
    final code = colored.firstWhere((s) => s.text == 'code');
    expect(code.style!.fontFamily, ReadingTokens.monoFamily);
    // The leading 'a ' and trailing ' end' carry no background.
    expect(
      leaves.firstWhere((s) => s.text == 'a ').style?.backgroundColor,
      isNull,
    );
    expect(
      leaves.firstWhere((s) => s.text == ' end').style?.backgroundColor,
      isNull,
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-005 — full-node highlight colors every run; partial clips to node.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-005: a full-node highlight colors every run; a partial overlap '
      'clips to the node span', () {
    // Node [1000, 1020): runs 'the quick brown fox.' (20 chars).
    final runs = [const Fb2InlineRun('the quick brown fox.')];
    const base = 1000;

    // (a) exactly the node span [1000, 1020).
    final full = withHighlights(runs, base, [_hl(1000, 1020, 0)]);
    final fullLeaves = _textLeaves(full);
    expect(fullLeaves.map((s) => s.text).join(), 'the quick brown fox.');
    expect(
      fullLeaves.every((s) => s.style?.backgroundColor != null),
      isTrue,
    );

    // (b) a highlight starting BEFORE the node and ending inside it: (990,1010)
    // → local [0,10) is colored, [10,20) is not.
    final partial = withHighlights(runs, base, [_hl(990, 1010, 0)]);
    final bg = HighlightPalette.paletteColor(0, _palette);
    final leaves = _textLeaves(partial);
    expect(leaves.map((s) => s.text).join(), 'the quick brown fox.');
    final colored =
        leaves.where((s) => s.style?.backgroundColor == bg).map((s) => s.text);
    expect(colored.join(), 'the quick '); // local [0,10)
    final uncolored = leaves
        .where((s) => s.style?.backgroundColor == null)
        .map((s) => s.text);
    expect(uncolored.join(), 'brown fox.'); // local [10,20)
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-006 — overlapping highlights: deterministic, no crash.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-006: overlapping highlights are deterministic and never crash '
      '(no merge in v1)', () {
    final runs = [const Fb2InlineRun('0123456789ABCDE')]; // 15 chars
    // (0,10,colorId 0) and (5,15,colorId 1) overlap on [5,10).
    final span = withHighlights(runs, 0, [_hl(0, 10, 0), _hl(5, 15, 1)]);

    final leaves = _textLeaves(span);
    // Text is preserved exactly (no chars dropped/duplicated).
    expect(leaves.map((s) => s.text).join(), '0123456789ABCDE');
    // Every char in [0,15) carries SOME highlight background (both cover it all).
    expect(
      leaves.every((s) => s.style?.backgroundColor != null),
      isTrue,
      reason: 'every char is covered by at least one highlight',
    );
    // Deterministic: the overlap [5,10) resolves to the later highlight's color
    // (colorId 1), the documented "most-recent wins" rule.
    final overlapPiece = leaves.firstWhere((s) => s.text!.contains('5'));
    expect(
      overlapPiece.style!.backgroundColor,
      HighlightPalette.paletteColor(1, _palette),
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-007 — sup/sub + indent WidgetSpans are left untouched.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-007: the sup/sub + first-line-indent WidgetSpans are structurally '
      'untouched', () {
    final runs = [
      const Fb2InlineRun('E = mc'), // [0,6)
      const Fb2InlineRun('2', style: Fb2InlineStyle.superscript), // [6,7)
      const Fb2InlineRun(' done'), // [7,12)
    ];
    // A highlight covering the script region [5, 8).
    final span = withHighlights(runs, 0, [_hl(5, 8, 3)]);

    // Collect every WidgetSpan in the result — none must be rewritten into a
    // TextSpan-with-background; the script WidgetSpan survives as a WidgetSpan.
    final widgetSpans = <WidgetSpan>[];
    void walk(InlineSpan s) {
      if (s is WidgetSpan) widgetSpans.add(s);
      if (s is TextSpan) {
        for (final c in s.children ?? const <InlineSpan>[]) {
          walk(c);
        }
      }
    }

    walk(span);
    // The single script WidgetSpan ('2') is still present and unmodified.
    expect(widgetSpans.length, 1);
    final inner = widgetSpans.single.child;
    expect(inner, isA<Transform>());
    // Its child Text still holds '2' (the script content is intact).
    expect(((inner as Transform).child as Text).data, '2');
    // The background is applied only to adjacent TextSpan pieces ('E = mc' part
    // + ' done' part), never on the WidgetSpan.
    final coloredTexts = _textLeaves(span)
        .where((s) => s.style?.backgroundColor != null)
        .map((s) => s.text)
        .toList();
    // The highlight [5,8): 'c' (local 5..6) before the script '2' (local 6, a
    // skipped WidgetSpan), then ' ' (local 7..8) after it.
    expect(coloredTexts.join(), 'c ');
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-009 — applyHighlights shares the same span model as inlineSpan.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-009: the highlighted span flat-text equals inlineSpan flat-text '
      '(same run model — no drift from the translator)', () {
    final runs = [
      const Fb2InlineRun('the '),
      const Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
      const Fb2InlineRun(' brown '),
      const Fb2InlineRun('2', style: Fb2InlineStyle.superscript),
      const Fb2InlineRun(' fox'),
    ];
    final plain = baseSpan(runs);
    final highlighted = withHighlights(runs, 0, [_hl(0, 100, 0)]);
    // Both produce the same visible text (the WidgetSpan script '2' contributes
    // no leaf-text in either, exactly the model the translator walks).
    expect(_flatText(highlighted), _flatText(plain));
    expect(_flatText(plain), 'the quick brown  fox');
  });

  // ---------------------------------------------------------------------------
  // TC-C-HL-010 — a highlight covering ONLY a sup/sub WidgetSpan run paints NO
  // background (a WidgetSpan can't carry one) and leaves the script run intact.
  // ---------------------------------------------------------------------------
  test(
      'TC-C-HL-010: a highlight over ONLY a script (sup/sub) run paints no '
      'background and leaves the WidgetSpan structurally untouched', () {
    final runs = [
      const Fb2InlineRun('E = mc'), // [0,6)
      const Fb2InlineRun('2', style: Fb2InlineStyle.superscript), // [6,7)
      const Fb2InlineRun(' done'), // [7,12)
    ];
    // A highlight covering EXACTLY the script run's local span [6, 7) — it
    // touches no surrounding text run, only the WidgetSpan.
    final span = withHighlights(runs, 0, [_hl(6, 7, 2)]);

    // (a) No leaf TextSpan carries a background — a WidgetSpan can't take one, and
    // no text run overlaps the highlight, so the whole node renders un-highlighted.
    expect(
      _textLeaves(span).any((s) => s.style?.backgroundColor != null),
      isFalse,
      reason: 'a script-only highlight paints no text background',
    );

    // (b) The visible text is preserved exactly (the script WidgetSpan still
    // contributes no leaf text, matching the plain inlineSpan model).
    expect(_flatText(span), 'E = mc done');

    // (c) The single script WidgetSpan ('2') survives structurally untouched —
    // still a WidgetSpan(Transform(Text)) holding '2', never rewritten into a
    // TextSpan-with-background.
    final widgetSpans = <WidgetSpan>[];
    void walk(InlineSpan s) {
      if (s is WidgetSpan) widgetSpans.add(s);
      if (s is TextSpan) {
        for (final c in s.children ?? const <InlineSpan>[]) {
          walk(c);
        }
      }
    }

    walk(span);
    expect(widgetSpans.length, 1);
    final inner = widgetSpans.single.child;
    expect(inner, isA<Transform>());
    expect(((inner as Transform).child as Text).data, '2');
  });
}

/// The summed run text length (the node's model span length) — local mirror of
/// the production `_runsModelLength`, kept tiny here for the test inputs.
int _len(List<Fb2InlineRun> runs) {
  var total = 0;
  for (final r in runs) {
    total += r.text.length;
  }
  return total;
}
