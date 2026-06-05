// Node-widget + lazy-image-decode specs — test-specs §2.6.2
// (TC-R6-NODE-001..007). Pumps each renderer in a real AppTheme; the OOM guard
// asserts the bounded cacheWidth and that off-screen images are NOT eagerly
// built in a lazy list.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

import '../../../../helpers/fb2_fixtures.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  const paper = ReadingThemeColors.paper;
  const night = ReadingThemeColors.night;

  Widget nodeView(
    Fb2Node node, {
    Map<String, Uint8List> binaries = const {},
    ReadingFontFamily family = ReadingFontFamily.serif,
    ReadingFontSizeStep step = ReadingFontSizeStep.md,
    ReadingThemeColors colors = ReadingThemeColors.paper,
  }) =>
      Fb2NodeView(
        node: node,
        colors: colors,
        family: family,
        step: step,
        binaries: binaries,
      );

  group('Node widgets (TC-R6-NODE-001..003)', () {
    testWidgets('TC-R6-NODE-001: paragraph renders its text', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('Well, Prince, so Genoa and Lucca.')],
          ),
        ),
      );
      expect(find.text('Well, Prince, so Genoa and Lucca.'), findsOneWidget);
    });

    testWidgets('TC-R6-NODE-001: paragraph honors the active family/size',
        (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('Sized text.')],
          ),
          family: ReadingFontFamily.sans,
          step: ReadingFontSizeStep.xxl,
        ),
      );
      final expected = ReadingTextStyles.resolve(
        family: ReadingFontFamily.sans,
        step: ReadingFontSizeStep.xxl,
        role: ReadingTextRole.body,
      );
      final span =
          tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!;
      final leaf = span.children!.first as TextSpan;
      expect(leaf.style!.fontSize, expected.fontSize);
      expect(leaf.style!.fontFamily, expected.fontFamily);
    });

    testWidgets('TC-R6-NODE-002: heading renders with the title scale',
        (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Heading(
            charOffset: 0,
            runs: [Fb2InlineRun('Book One')],
            level: 1,
          ),
        ),
      );
      expect(find.text('Book One'), findsOneWidget);
      final span =
          tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!;
      final leaf = span.children!.first as TextSpan;
      final titleStyle = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.title,
      );
      expect(leaf.style!.fontSize, titleStyle.fontSize);
      expect(leaf.style!.fontWeight, FontWeight.w700);
    });

    testWidgets('TC-R6-NODE-003: emphasis/strong rendered (not flattened)',
        (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [
              Fb2InlineRun('plain '),
              Fb2InlineRun.emphasis('italic'),
              Fb2InlineRun.strong('bold'),
            ],
          ),
        ),
      );
      final span =
          tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!;
      final children = span.children!.cast<TextSpan>();
      expect(children[1].style!.fontStyle, FontStyle.italic);
      expect(children[2].style!.fontWeight, FontWeight.w700);
    });
  });

  group('Image lazy decode (TC-R6-NODE-004/005 — OOM guard)', () {
    testWidgets('TC-R6-NODE-004: ImageNode decodes with a bounded cacheWidth',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2WithCover());
      // Build the image directly over the cover binary.
      await tester.pumpApp(
        ReaderImageView(
          binaryId: 'cover.png',
          binaries: doc.binaries,
          colors: paper,
          family: ReadingFontFamily.serif,
          step: ReadingFontSizeStep.md,
        ),
      );
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.contain);
      // The OOM guard: a finite, bounded decode width is set.
      expect((image.image as ResizeImage).width, kReaderImageCacheWidth);
    });

    testWidgets(
        'TC-R6-NODE-004: a missing binary degrades to a placeholder '
        '(never a broken-image glyph)', (tester) async {
      await tester.pumpApp(
        nodeView(const Fb2Image(charOffset: 0, binaryId: 'gone.png')),
      );
      expect(find.text('[image]'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets(
        'TC-R6-NODE-005: image-heavy doc in a lazy list → only '
        'on-screen images decode (off-screen NOT eagerly built)',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2ImageHeavy(images: 12));
      await tester.pumpApp(
        SizedBox(
          height: 400,
          child: ListView.builder(
            itemCount: doc.nodes.length,
            itemBuilder: (context, i) => Fb2NodeView(
              node: doc.nodes[i],
              colors: paper,
              family: ReadingFontFamily.serif,
              step: ReadingFontSizeStep.md,
              binaries: doc.binaries,
            ),
          ),
        ),
      );
      // 12 image binaries exist, but the lazy list builds only a few on-screen.
      expect(doc.binaries.length, 12);
      expect(
        find.byType(Image).evaluate().length,
        lessThan(12),
        reason:
            'off-screen images must not be eagerly decoded (bounded memory)',
      );
    });
  });

  group('Degrade-legibly nodes (TC-R6-NODE-006)', () {
    testWidgets('footnote marker + note text rendered (reachable, not raw XML)',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2WithFootnote());
      final footnote = doc.nodes.whereType<Fb2Footnote>().first;
      await tester.pumpApp(nodeView(footnote));
      expect(find.textContaining(footnote.marker), findsWidgets);
    });

    testWidgets('table linearised legibly (cells rendered, never blank)',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2WithTable());
      final table = doc.nodes.whereType<Fb2Table>().first;
      await tester.pumpApp(
        SizedBox(
          height: 600,
          child: SingleChildScrollView(child: nodeView(table)),
        ),
      );
      expect(find.text('Austerlitz'), findsOneWidget);
      expect(find.text('Borodino'), findsOneWidget);
    });

    testWidgets('verse renders line-broken', (tester) async {
      final doc = Fb2Parser.parseString(fb2WithVerse());
      final verse = doc.nodes.whereType<Fb2Verse>().first;
      await tester.pumpApp(nodeView(verse));
      expect(find.text('Roses are red,'), findsOneWidget);
      expect(find.text('Violets are blue.'), findsOneWidget);
    });

    testWidgets('epigraph renders its inner paragraphs', (tester) async {
      final doc = Fb2Parser.parseString(fb2WithEpigraph());
      final epigraph = doc.nodes.whereType<Fb2Epigraph>().first;
      await tester.pumpApp(nodeView(epigraph));
      expect(find.text('All happy families are alike.'), findsOneWidget);
    });
  });

  group('Day/night palette (TC-R6-NODE-007)', () {
    testWidgets(
        'paragraph renders under both palettes without exception '
        'and applies the palette text color', (tester) async {
      for (final colors in [paper, night]) {
        await tester.pumpApp(
          nodeView(
            const Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun('Canvas.')]),
            colors: colors,
          ),
        );
        final selectable = tester.widget<SelectableText>(
          find.byType(SelectableText),
        );
        final leaf = (selectable.textSpan!).children!.first as TextSpan;
        expect(leaf.style!.color, colors.readingText);
      }
    });
  });
}
