// Reader "text wrapping" render specs (AC-HY1 / AC-HY4 / AC-HY5). Proves a PLAIN
// body paragraph has invisible soft hyphens (U+00AD) injected into its rendered
// text (Flutter then breaks + justifies at those points), and — the offset-
// integrity guarantee — that a highlighted node, a selection-mode node, and a
// styled-run node are NEVER hyphenated (so the char-offset model the highlight/
// selection paths depend on, and a SelectionArea copy, stay byte-exact).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/text/reading_hyphenator.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/reader_selection_tracker.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  late HyphenatorxReadingHyphenator hyphenator;

  setUpAll(() async {
    hyphenator = HyphenatorxReadingHyphenator();
    await hyphenator.load();
  });

  const soft = '­'; // U+00AD soft hyphen

  // A long single Russian word (no spaces) with several interior break points.
  const longWord = 'высокопревосходительство'; // 24 letters

  Fb2NodeView nodeView({
    required ReadingHyphenator h,
    List<Fb2InlineRun> runs = const [Fb2InlineRun(longWord)],
    List<HighlightSpan> highlights = const [],
    ReaderSelectionTracker? selectionTracker,
  }) =>
      Fb2NodeView(
        node: Fb2Paragraph(charOffset: 0, runs: runs),
        colors: ReadingThemeColors.paper,
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        binaries: const {},
        palette: ReadingPalette.paper,
        highlights: highlights,
        selectionTracker: selectionTracker,
        suppressIndent: true,
        hyphenator: h,
      );

  // The full concatenated text of the single rendered Text.rich.
  String renderedText(WidgetTester tester) {
    final span = tester.widget<Text>(find.byType(Text)).textSpan!;
    final buf = StringBuffer();
    void visit(InlineSpan s) {
      if (s is TextSpan) {
        if (s.text != null) buf.write(s.text);
        s.children?.forEach(visit);
      }
    }

    visit(span);
    return buf.toString();
  }

  testWidgets(
      'AC-HY1: a plain body paragraph has soft hyphens injected into its text',
      (tester) async {
    await tester.pumpApp(nodeView(h: hyphenator));
    final text = renderedText(tester);
    expect(text, contains(soft), reason: 'soft-hyphen break points injected');
    // Stripping the soft hyphens recovers the source word — text is not mutated.
    expect(text.replaceAll(soft, ''), longWord);
  });

  testWidgets(
      'AC-HY5: with the Noop hyphenator (not ready / degrade) the same paragraph '
      'renders the word unchanged', (tester) async {
    await tester.pumpApp(nodeView(h: const NoopReadingHyphenator()));
    expect(renderedText(tester), longWord);
  });

  testWidgets(
      'AC-HY4: a node with an overlapping highlight is NOT hyphenated (the '
      'highlight path keeps the char-offset model intact)', (tester) async {
    await tester.pumpApp(
      nodeView(
        h: hyphenator,
        highlights: const [
          HighlightSpan(startOffset: 0, endOffset: 24, colorId: 0),
        ],
      ),
    );
    expect(renderedText(tester), isNot(contains(soft)));
  });

  testWidgets(
      'AC-HY4: in selection mode (selectionTracker != null) the node is NOT '
      'hyphenated (selection capture offsets + copy stay exact)',
      (tester) async {
    final tracker = ReaderSelectionTracker();
    await tester.pumpApp(
      SelectionArea(
        child: nodeView(h: hyphenator, selectionTracker: tracker),
      ),
    );
    expect(renderedText(tester), isNot(contains(soft)));
  });

  testWidgets(
      'a paragraph with a styled (emphasis) run is NOT hyphenated (only all-plain '
      'paragraphs take the hyphenated path)', (tester) async {
    await tester.pumpApp(
      nodeView(
        h: hyphenator,
        runs: const [
          Fb2InlineRun(longWord, style: Fb2InlineStyle.emphasis),
        ],
      ),
    );
    expect(renderedText(tester), isNot(contains(soft)));
  });
}
