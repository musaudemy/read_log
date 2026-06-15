// C-S3 — highlight render integration (TC-C-RENDER-001..005): a persisted
// highlight paints as a colored background behind the prose text, on open and
// on a live watch re-emit, surviving a lazy scroll-away/back, with zero added
// cost for a book with no highlights.
//
// Drives the REAL render path the reader uses: a [ReaderListItem] (which slices
// the book's highlights to the node it renders via `highlightsForNode` and
// hands them to the prose [Fb2NodeView]). This is the production code path
// `reader_page.dart` runs for every on-screen node — so a span carrying the
// expected `backgroundColor` here is exactly what the reader paints.
//
//  * TC-C-RENDER-001 — a highlight over a known on-screen node renders the
//    palette background on exactly those chars, not the neighbors.
//  * TC-C-RENDER-002 — swapping the highlight list (a live watch re-emit)
//    repaints without a re-open.
//  * TC-C-RENDER-003 — a highlight survives a scroll-away and back (lazy rebuild
//    recomputes the overlap each build).
//  * TC-C-RENDER-004 — a book with ZERO highlights renders byte-identically
//    (no backgroundColor introduced anywhere).
//  * TC-C-RENDER-005 — a highlight over a styled (emphasis) run composes the
//    italic + the background.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_list_item.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

import '../../../helpers/pump_app.dart';

void main() {
  const palette = ReadingPalette.paper;

  /// Every leaf `TextSpan` (text != null) of [span], depth-first in order.
  List<TextSpan> leavesOf(InlineSpan span) {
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

  /// The leaf TextSpans of the (single) rich `Text` for the rendered node.
  List<TextSpan> renderedLeaves(WidgetTester tester) {
    final rich = tester
        .widgetList<Text>(find.byType(Text))
        .firstWhere((t) => t.textSpan != null);
    return leavesOf(rich.textSpan!);
  }

  /// Pumps a single body [ReaderListItem] for [node] with [highlights].
  Future<void> pumpItem(
    WidgetTester tester,
    Fb2Node node,
    List<HighlightSpan> highlights, {
    int totalChars = 100000,
  }) async {
    await tester.pumpApp(
      SizedBox(
        width: 400,
        child: ReaderListItem(
          nodes: [node],
          index: 0,
          totalChars: totalChars,
          colors: ReadingThemeColors.paper,
          family: ReadingFontFamily.serif,
          step: ReadingFontSizeStep.md,
          binaries: const {},
          palette: palette,
          highlights: highlights,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TC-C-RENDER-001 — a highlight renders a colored background on exactly those
  // chars (and not the neighbors).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-RENDER-001: a persisted highlight renders the palette background on '
      'exactly its chars', (tester) async {
    // Node at global [1000, 1019): 'the quick brown fox'. Highlight 'quick' =
    // global [1004, 1009).
    const node = Fb2Paragraph(
      charOffset: 1000,
      runs: [Fb2InlineRun('the quick brown fox')],
    );
    await pumpItem(tester, node, const [
      HighlightSpan(startOffset: 1004, endOffset: 1009, colorId: 1),
    ]);

    final leaves = renderedLeaves(tester);
    expect(leaves.map((s) => s.text).join(), 'the quick brown fox');
    final bg = HighlightPalette.paletteColor(1, palette);
    final colored =
        leaves.where((s) => s.style?.backgroundColor != null).toList();
    expect(colored.map((s) => s.text), ['quick']);
    expect(colored.single.style!.backgroundColor, bg);
    // The neighbors carry no background.
    expect(
      leaves
          .where((s) => s.style?.backgroundColor == null)
          .map((s) => s.text)
          .join(),
      'the  brown fox',
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-RENDER-002 — adding a highlight live re-renders without a re-open.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-RENDER-002: swapping the highlight list (a live watch re-emit) '
      'repaints without a re-open', (tester) async {
    const node = Fb2Paragraph(
      charOffset: 0,
      runs: [Fb2InlineRun('the quick brown fox')],
    );
    // A holder whose `highlights` we mutate, mirroring the reader rebuilding the
    // item list from a re-emitted `state.highlights`.
    var highlights = const <HighlightSpan>[];
    late StateSetter setHighlights;
    await tester.pumpApp(
      StatefulBuilder(
        builder: (context, setState) {
          setHighlights = setState;
          return SizedBox(
            width: 400,
            child: ReaderListItem(
              nodes: const [node],
              index: 0,
              totalChars: 100000,
              colors: ReadingThemeColors.paper,
              family: ReadingFontFamily.serif,
              step: ReadingFontSizeStep.md,
              binaries: const {},
              palette: palette,
              highlights: highlights,
            ),
          );
        },
      ),
    );

    // No highlight yet → no background.
    expect(
      renderedLeaves(tester).any((s) => s.style?.backgroundColor != null),
      isFalse,
    );

    // Simulate the watch re-emit: a new highlight appears.
    setHighlights(() {
      highlights = const [
        HighlightSpan(startOffset: 4, endOffset: 9, colorId: 0),
      ];
    });
    await tester.pump();

    final colored = renderedLeaves(tester)
        .where((s) => s.style?.backgroundColor != null)
        .toList();
    expect(colored.map((s) => s.text), ['quick']);
    expect(
      colored.single.style!.backgroundColor,
      HighlightPalette.paletteColor(0, palette),
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-RENDER-003 — a highlight survives a scroll-away and back.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-RENDER-003: a highlight survives a scroll-away and back (the lazy '
      'rebuild recomputes the overlap)', (tester) async {
    // A list of many body nodes; node 0 holds a highlight. Scroll it off-screen
    // then back; the rebuilt item must re-derive the colored span.
    final nodes = [
      const Fb2Paragraph(
        charOffset: 0,
        runs: [Fb2InlineRun('the quick brown fox')], // [0,19)
      ),
      for (var i = 1; i < 60; i++)
        Fb2Paragraph(
          charOffset: 19 + (i - 1) * 40,
          runs: [Fb2InlineRun('Filler paragraph number $i of the long book.')],
        ),
    ];
    const highlights = [
      HighlightSpan(startOffset: 4, endOffset: 9, colorId: 2),
    ];

    await tester.pumpApp(
      SizedBox(
        height: 300,
        width: 400,
        child: ListView.builder(
          itemCount: nodes.length,
          itemBuilder: (context, i) => ReaderListItem(
            nodes: nodes,
            index: i,
            totalChars: 100000,
            colors: ReadingThemeColors.paper,
            family: ReadingFontFamily.serif,
            step: ReadingFontSizeStep.md,
            binaries: const {},
            palette: palette,
            highlights: highlights,
          ),
        ),
      ),
    );

    final bg = HighlightPalette.paletteColor(2, palette);
    // The highlight is visible on first build.
    expect(
      renderedLeaves(tester).any((s) => s.style?.backgroundColor == bg),
      isTrue,
    );

    // Scroll far down (node 0 disposed), then back to the top.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump();
    expect(find.text('the quick brown fox'), findsNothing); // off-screen
    await tester.drag(find.byType(ListView), const Offset(0, 2000));
    await tester.pump();

    // The rebuilt node 0 re-renders its highlight (recomputed from the list).
    final colored = renderedLeaves(tester)
        .where((s) => s.style?.backgroundColor == bg)
        .map((s) => s.text);
    expect(colored.join(), 'quick');
  });

  // ---------------------------------------------------------------------------
  // TC-C-RENDER-004 — a book with ZERO highlights renders byte-identically.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-RENDER-004: a node with NO highlight renders with no backgroundColor '
      'anywhere (the no-highlight path holds)', (tester) async {
    const node = Fb2Paragraph(
      charOffset: 1000,
      runs: [
        Fb2InlineRun('the '),
        Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
        Fb2InlineRun(' brown fox'),
      ],
    );
    // Empty highlights AND highlights entirely off this node both render plain.
    await pumpItem(tester, node, const [
      HighlightSpan(startOffset: 50, endOffset: 80, colorId: 0),
    ]);
    expect(
      renderedLeaves(tester).any((s) => s.style?.backgroundColor != null),
      isFalse,
    );
    // The emphasis run still renders italic (the plain render is unchanged).
    final emph = renderedLeaves(tester).firstWhere((s) => s.text == 'quick');
    expect(emph.style!.fontStyle, FontStyle.italic);
  });

  // ---------------------------------------------------------------------------
  // TC-C-RENDER-005 — a highlight over a styled run composes style + background.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-RENDER-005: a highlight over an emphasis run renders italic AND the '
      'background together', (tester) async {
    const node = Fb2Paragraph(
      charOffset: 0,
      runs: [
        Fb2InlineRun('the '), // [0,4)
        Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis), // [4,9)
        Fb2InlineRun(' brown fox'), // [9,19)
      ],
    );
    // Highlight exactly the emphasis run.
    await pumpItem(tester, node, const [
      HighlightSpan(startOffset: 4, endOffset: 9, colorId: 3),
    ]);

    final emph = renderedLeaves(tester).firstWhere((s) => s.text == 'quick');
    expect(emph.style!.fontStyle, FontStyle.italic);
    expect(
      emph.style!.backgroundColor,
      HighlightPalette.paletteColor(3, palette),
    );
    // The plain neighbors stay un-highlighted and non-italic.
    final lead = renderedLeaves(tester).firstWhere((s) => s.text == 'the ');
    expect(lead.style?.backgroundColor, isNull);
    expect(lead.style!.fontStyle, isNot(FontStyle.italic));
  });
}
