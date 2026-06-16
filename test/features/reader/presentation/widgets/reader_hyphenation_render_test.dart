// Reader "text wrapping" render specs (AC-HY1 / AC-HY4 / AC-HY5). Proves a PLAIN
// body paragraph breaks long words with a REAL hyphen on a narrow column, and —
// the offset-integrity guarantee — that a highlighted node, a selection-mode node,
// and a styled-run node are NEVER hyphenated (so the char-offset model the
// highlight/selection paths depend on is untouched). Uses a real loaded
// hyphenator; the column width is a fraction of the measured word width so the
// break is forced regardless of the headless test font's metrics.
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

  // A long single Russian word (no spaces, no '-') that MUST break mid-word on a
  // narrow column — so a real hyphen is the only way to wrap it.
  const longWord = 'высокопревосходительство'; // 24 letters

  const bodyStyle = TextStyle(fontSize: 19);

  double measure(String text) {
    final tp = TextPainter(
      text: const TextSpan(text: longWord, style: bodyStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    return tp.width;
  }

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
        // suppressIndent so the whole narrow column is available to the word.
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

  // A column a quarter of the word's measured width → it must break into ~4 lines.
  Future<void> pumpNarrow(WidgetTester tester, Widget node) => tester.pumpApp(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: measure(longWord) / 4, child: node),
        ),
      );

  testWidgets(
      'AC-HY1: a plain body paragraph breaks a long word with a REAL hyphen on a '
      'narrow column', (tester) async {
    await pumpNarrow(tester, nodeView(h: hyphenator));
    final text = renderedText(tester);
    expect(text, contains('-'), reason: 'a real hyphen at the break');
    expect(text, isNot(contains('­')), reason: 'no stray soft hyphens');
  });

  testWidgets(
      'AC-HY5: with the Noop hyphenator (not ready / degrade) the same paragraph '
      'renders the word unchanged', (tester) async {
    await pumpNarrow(tester, nodeView(h: const NoopReadingHyphenator()));
    expect(renderedText(tester), longWord);
  });

  testWidgets(
      'AC-HY4: a node with an overlapping highlight is NOT hyphenated (the '
      'highlight path keeps the char-offset model intact)', (tester) async {
    await pumpNarrow(
      tester,
      nodeView(
        h: hyphenator,
        highlights: const [
          HighlightSpan(startOffset: 0, endOffset: 24, colorId: 0),
        ],
      ),
    );
    // Same chars as the source, just split by highlight color — never a hyphen.
    expect(renderedText(tester), isNot(contains('-')));
  });

  testWidgets(
      'AC-HY4: in selection mode (selectionTracker != null) the node is NOT '
      'hyphenated (selection capture offsets stay exact)', (tester) async {
    final tracker = ReaderSelectionTracker();
    await tester.pumpApp(
      SelectionArea(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: measure(longWord) / 4,
            child: nodeView(h: hyphenator, selectionTracker: tracker),
          ),
        ),
      ),
    );
    expect(renderedText(tester), isNot(contains('-')));
  });

  testWidgets(
      'a paragraph with a styled (emphasis) run is NOT hyphenated (only all-plain '
      'paragraphs take the hyphenated path)', (tester) async {
    await pumpNarrow(
      tester,
      nodeView(
        h: hyphenator,
        runs: const [
          Fb2InlineRun(
            'высокопревосходительство',
            style: Fb2InlineStyle.emphasis,
          ),
        ],
      ),
    );
    expect(renderedText(tester), isNot(contains('-')));
  });
}
