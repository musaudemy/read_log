// Node-widget + lazy-image-decode specs — test-specs §2.6.2
// (TC-R6-NODE-001..007) + Task 1 / AC-1A (TC-SELECT-TAP-001). Pumps each
// renderer in a real AppTheme; the OOM guard asserts the bounded cacheWidth and
// that off-screen images are NOT eagerly built in a lazy list.
//
// Task 1 (TC-SELECT-TAP-001): the text nodes are now `Text.rich`, NOT
// `SelectableText.rich` — a SelectableText's tap/long-press gesture recognizer
// competed with the canvas tap-to-reveal ("several taps to reveal" bug). So the
// span-reading assertions read `Text.textSpan`, and each text node asserts NO
// `SelectableText` is present (selection is opt-in via the reader's
// SelectionArea, covered in reader_selection_mode_test.dart).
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
    ReadingFontWeight fontWeight = ReadingTokens.defaultFontWeight,
    ReadingLineSpacing lineSpacing = ReadingTokens.defaultLineSpacing,
    ReadingThemeColors colors = ReadingThemeColors.paper,
    ReadingPalette palette = ReadingPalette.paper,
    List<HighlightSpan> highlights = const [],
    bool suppressIndent = false,
  }) =>
      Fb2NodeView(
        node: node,
        colors: colors,
        family: family,
        step: step,
        fontWeight: fontWeight,
        lineSpacing: lineSpacing,
        binaries: binaries,
        palette: palette,
        highlights: highlights,
        suppressIndent: suppressIndent,
      );

  /// The first **text** leaf of a `Text.rich` span (skips the body first-line-
  /// indent leading `WidgetSpan` Round 2 prepends — the indent is not a text
  /// run, so the first real content leaf is what the style assertions want).
  TextSpan firstTextLeaf(WidgetTester tester) {
    final span = tester.widget<Text>(find.byType(Text)).textSpan!;
    TextSpan? found;
    span.visitChildren((s) {
      if (found == null && s is TextSpan && s.text != null) found = s;
      return true;
    });
    return found!;
  }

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
      // Round 2 prepends a first-line-indent WidgetSpan, so the plain-text of
      // the Text.rich is the indent placeholder + the run; assert the text run
      // itself renders (the first text leaf carries the paragraph content).
      expect(firstTextLeaf(tester).text, 'Well, Prince, so Genoa and Lucca.');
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
      // AC-1A: the paragraph is a `Text.rich`, not a `SelectableText`.
      expect(find.byType(SelectableText), findsNothing);
      // Round 2: the body aligns to the single kBodyTextAlign knob.
      expect(
        tester.widget<Text>(find.byType(Text)).textAlign,
        kBodyTextAlign,
      );
      final leaf = firstTextLeaf(tester);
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
      // AC-1A: the heading is a `Text.rich`, not a `SelectableText`.
      expect(find.byType(SelectableText), findsNothing);
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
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
      expect(find.byType(SelectableText), findsNothing);
      // Collect text leaves (skip the Round-2 indent WidgetSpan), find by text.
      final span = tester.widget<Text>(find.byType(Text)).textSpan!;
      final leaves = <TextSpan>[];
      span.visitChildren((s) {
        if (s is TextSpan && s.text != null) leaves.add(s);
        return true;
      });
      final italic = leaves.firstWhere((s) => s.text == 'italic');
      final bold = leaves.firstWhere((s) => s.text == 'bold');
      expect(italic.style!.fontStyle, FontStyle.italic);
      expect(bold.style!.fontWeight, FontWeight.w700);
    });
  });

  // ---------------------------------------------------------------------------
  // fb2-rich-formatting Round 2 — body typography defaults (AC-F1): justify +
  // tuned line-height + a selection-safe first-line indent (suppressed for an
  // opening paragraph). These assert the `_ParagraphView` body role directly;
  // the no-indent-after-heading/empty-line RULE (driven by nodes[index-1]) is
  // covered at the ReaderListItem level in reader_page_break_test.dart.
  // ---------------------------------------------------------------------------
  group('Body typography (TC-FMT-BODY-* / AC-F1)', () {
    /// The leading first-line-indent WidgetSpan a body paragraph prepends, or
    /// null when none (an opening paragraph). The indent is the FIRST child and
    /// is a WidgetSpan wrapping a SizedBox (the selection-safe technique).
    WidgetSpan? leadingIndent(WidgetTester tester) {
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      final first = span.children!.first;
      return first is WidgetSpan ? first : null;
    }

    testWidgets(
        'TC-FMT-BODY-001: a body paragraph is justified, has a first-line '
        'indent, and carries the tuned per-step line-height', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('A long body paragraph of ordinary prose.')],
          ),
          step: ReadingFontSizeStep.md,
        ),
      );

      // Alignment is the single kBodyTextAlign knob (default justify — AC-F1).
      expect(
        tester.widget<Text>(find.byType(Text)).textAlign,
        kBodyTextAlign,
      );

      // A leading first-line indent WidgetSpan (a SizedBox sized em-relative to
      // the body font size) — NOT a whitespace text run (AC-NF3 technique).
      final indent = leadingIndent(tester);
      expect(indent, isNotNull, reason: 'a first-line indent is present');
      final box = indent!.child as SizedBox;
      final bodySize = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.body,
      ).fontSize!;
      expect(box.width, bodySize * ReadingTokens.bodyFirstLineIndentEm);

      // The tuned body line-height is carried on the text leaf. As of
      // reader-display-2 (v7) the body leading is the **line-spacing knob's**
      // resolved multiplier (default `normal` = 1.45), which OVERRIDES the
      // per-step `bodySizeSteps` height — so a book-like leading still applies,
      // now user-tunable.
      final expectedHeight =
          ReadingTokens.lineHeightFor(ReadingLineSpacing.normal);
      expect(firstTextLeaf(tester).style!.height, expectedHeight);
    });

    testWidgets(
        'TC-FMT-BODY-002: the indent scales with the active size step '
        '(em-relative, not fixed px)', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun('Sized.')]),
          step: ReadingFontSizeStep.xxl,
        ),
      );
      final box = leadingIndent(tester)!.child as SizedBox;
      final bigBody = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.xxl,
        role: ReadingTextRole.body,
      ).fontSize!;
      expect(box.width, bigBody * ReadingTokens.bodyFirstLineIndentEm);
      // xxl body is larger than md → a larger indent (it scaled with the font).
      final mdBody = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.body,
      ).fontSize!;
      expect(
        box.width,
        greaterThan(mdBody * ReadingTokens.bodyFirstLineIndentEm),
      );
    });

    testWidgets(
        'TC-FMT-BODY-003: suppressIndent drops the first-line indent '
        '(opening paragraph) but keeps justify', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('An opening paragraph after a heading.')],
          ),
          suppressIndent: true,
        ),
      );
      // No leading WidgetSpan — the opening paragraph is flush-left at the start.
      expect(leadingIndent(tester), isNull);
      // Alignment is still the body knob (suppression only drops the indent).
      expect(
        tester.widget<Text>(find.byType(Text)).textAlign,
        kBodyTextAlign,
      );
      // The text still renders.
      expect(
        find.text('An opening paragraph after a heading.'),
        findsOneWidget,
      );
    });

    testWidgets(
        'TC-FMT-BODY-004: an empty-line paragraph is a spacer (no Text, no '
        'indent)', (tester) async {
      await tester.pumpApp(
        nodeView(const Fb2Paragraph(charOffset: 0, runs: [])),
      );
      // An <empty-line> renders pure vertical rhythm — no Text, so no indent.
      expect(find.byType(Text), findsNothing);
      expect(find.byType(SizedBox), findsWidgets);
    });
  });

  // ---------------------------------------------------------------------------
  // reader-display-2 — the body FONT WEIGHT + LINE SPACING knobs. The body prose
  // renders at the resolved base weight + resolved line-height; a `<strong>` run
  // stays clearly bolder than the base even under a `light` base; the knobs
  // compose with the first-line indent, justify, and a highlight background.
  // ---------------------------------------------------------------------------
  group('Body weight + line spacing (reader-display-2)', () {
    /// The first text leaf of the (single) Text.rich (skips the indent
    /// WidgetSpan) — reuses the top-level helper's logic.
    TextSpan bodyLeaf(WidgetTester tester) => firstTextLeaf(tester);

    testWidgets(
        'the body renders at the resolved base FontWeight + the resolved '
        'line-height (medium + relaxed)', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('Ordinary prose with a chosen weight.')],
          ),
          fontWeight: ReadingFontWeight.medium,
          lineSpacing: ReadingLineSpacing.relaxed,
        ),
      );
      final leaf = bodyLeaf(tester);
      // Base weight = the resolved FontWeight for `medium` (w500).
      expect(
        leaf.style!.fontWeight,
        ReadingTokens.fontWeightValue(ReadingFontWeight.medium),
      );
      expect(leaf.style!.fontWeight, FontWeight.w500);
      // Line-height = the resolved multiplier for `relaxed` (1.7), overriding
      // the per-step body leading.
      expect(
        leaf.style!.height,
        ReadingTokens.lineHeightFor(ReadingLineSpacing.relaxed),
      );
      // The body knobs do NOT disturb the alignment + the first-line indent.
      expect(
        tester.widget<Text>(find.byType(Text)).textAlign,
        kBodyTextAlign,
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      expect(
        span.children!.first,
        isA<WidgetSpan>(),
        reason: 'the first-line indent WidgetSpan still leads the body',
      );
    });

    testWidgets(
        'the four line-spacing steps are distinct + monotonic on the body '
        'line-height', (tester) async {
      double heightFor(ReadingLineSpacing spacing) =>
          ReadingTokens.lineHeightFor(spacing);
      // Strictly increasing tight < normal < relaxed < loose.
      expect(
        heightFor(ReadingLineSpacing.tight),
        lessThan(heightFor(ReadingLineSpacing.normal)),
      );
      expect(
        heightFor(ReadingLineSpacing.normal),
        lessThan(heightFor(ReadingLineSpacing.relaxed)),
      );
      expect(
        heightFor(ReadingLineSpacing.relaxed),
        lessThan(heightFor(ReadingLineSpacing.loose)),
      );

      // And the rendered body leaf actually carries the chosen one (tight here).
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun('Tight.')]),
          lineSpacing: ReadingLineSpacing.tight,
        ),
      );
      expect(
        bodyLeaf(tester).style!.height,
        ReadingTokens.lineHeightFor(ReadingLineSpacing.tight),
      );
    });

    testWidgets(
        'strong stays bold (>= w700) even under a LIGHT base — and is heavier '
        'than the base weight', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [
              Fb2InlineRun('light base '),
              Fb2InlineRun.strong('STRONG'),
            ],
          ),
          // The lightest base — the regression that motivated strongWeightFor.
          fontWeight: ReadingFontWeight.light,
        ),
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan!;
      final leaves = <TextSpan>[];
      span.visitChildren((s) {
        if (s is TextSpan && s.text != null) leaves.add(s);
        return true;
      });
      final base = leaves.firstWhere((s) => s.text == 'light base ');
      final strong = leaves.firstWhere((s) => s.text == 'STRONG');
      // Base is the light weight (w300).
      expect(base.style!.fontWeight, FontWeight.w300);
      // Strong is never below w700 (bold), and is strictly heavier than the
      // light base — a light base must NOT make `<strong>` look non-bold.
      expect(
        FontWeight.values.indexOf(strong.style!.fontWeight!),
        greaterThanOrEqualTo(FontWeight.values.indexOf(FontWeight.w700)),
      );
      expect(
        FontWeight.values.indexOf(strong.style!.fontWeight!),
        greaterThan(FontWeight.values.indexOf(base.style!.fontWeight!)),
      );
      expect(
        strong.style!.fontWeight,
        ReadingTokens.strongWeightFor(ReadingFontWeight.light),
      );
    });

    testWidgets(
        'strong gets heavier as the base gets heavier (semibold base → w900)',
        (tester) async {
      // semibold(w600) → strong w900 (the cap); medium(w500) → w800.
      expect(
        ReadingTokens.strongWeightFor(ReadingFontWeight.semibold),
        FontWeight.w900,
      );
      expect(
        ReadingTokens.strongWeightFor(ReadingFontWeight.medium),
        FontWeight.w800,
      );
      // regular + light both floor at w700.
      expect(
        ReadingTokens.strongWeightFor(ReadingFontWeight.regular),
        FontWeight.w700,
      );
      expect(
        ReadingTokens.strongWeightFor(ReadingFontWeight.light),
        FontWeight.w700,
      );
    });

    testWidgets(
        'the weight/spacing knobs compose with a highlight background + indent '
        '+ justify (no layout regression)', (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 100,
            runs: [Fb2InlineRun('A highlighted bold-base paragraph.')],
          ),
          fontWeight: ReadingFontWeight.semibold,
          lineSpacing: ReadingLineSpacing.loose,
          // A highlight overlapping the whole node.
          highlights: const [
            HighlightSpan(startOffset: 100, endOffset: 134, colorId: 0),
          ],
        ),
      );
      // Still justified, still indented.
      expect(
        tester.widget<Text>(find.byType(Text)).textAlign,
        kBodyTextAlign,
      );
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      expect(span.children!.first, isA<WidgetSpan>());

      // The covered (highlighted) text piece carries BOTH the chosen base weight
      // + spacing AND the highlight backgroundColor (the split composes them).
      final covered = <TextSpan>[];
      span.visitChildren((s) {
        if (s is TextSpan &&
            s.text != null &&
            s.style?.backgroundColor != null) {
          covered.add(s);
        }
        return true;
      });
      expect(
        covered,
        isNotEmpty,
        reason: 'the highlight background is painted',
      );
      final piece = covered.first;
      expect(
        piece.style!.fontWeight,
        ReadingTokens.fontWeightValue(ReadingFontWeight.semibold),
      );
      expect(
        piece.style!.height,
        ReadingTokens.lineHeightFor(ReadingLineSpacing.loose),
      );
      expect(
        piece.style!.backgroundColor,
        HighlightPalette.paletteColor(0, ReadingPalette.paper),
      );
    });

    testWidgets(
        'the DEFAULTS (regular / normal) render byte-identically to pre-v7 '
        '(w400 base + the per-step body leading is the normal default)',
        (tester) async {
      await tester.pumpApp(
        nodeView(
          const Fb2Paragraph(
            charOffset: 0,
            runs: [Fb2InlineRun('Default-weight prose.')],
          ),
          // omit fontWeight/lineSpacing → the defaults
        ),
      );
      final leaf = bodyLeaf(tester);
      expect(leaf.style!.fontWeight, FontWeight.w400); // regular default
      expect(
        leaf.style!.height,
        ReadingTokens.lineHeightFor(ReadingLineSpacing.normal),
      );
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
              palette: ReadingPalette.paper,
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
  });

  // ---------------------------------------------------------------------------
  // fb2-rich-formatting Round 1 — structural role views (TC-FMT-* widget). The
  // Fb2Epigraph container + _EpigraphView are GONE; an <epigraph>/<cite> now
  // renders as flat role-tagged paragraph nodes.
  // ---------------------------------------------------------------------------
  group('Structural roles (TC-FMT-* widget)', () {
    /// Resolves the SINGLE Text widget's textAlign (the node views render one).
    TextAlign? alignOf(WidgetTester tester) =>
        tester.widget<Text>(find.byType(Text)).textAlign;

    testWidgets('TC-FMT-CITE-W cite line: indented italic with a left rule',
        (tester) async {
      const node = Fb2Paragraph(
        charOffset: 0,
        runs: [Fb2InlineRun('The die is cast.')],
        role: Fb2BlockRole.cite,
      );
      await tester.pumpApp(nodeView(node));
      expect(find.text('The die is cast.'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
      // Italic quote style.
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      final leaf = span.children!.first as TextSpan;
      expect(leaf.style!.fontStyle, FontStyle.italic);
      // A per-node left rule (the quote chrome) is present as a left border.
      final container = tester.widget<Container>(find.byType(Container));
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.border!.bottom, BorderSide.none);
      expect(
        (decoration.border! as Border).left.width,
        ReadingTokens.quoteRuleWidth,
      );
    });

    testWidgets('TC-FMT-EPI-W epigraph line renders indented italic',
        (tester) async {
      // The flattened epigraph fixture yields a role=epigraph paragraph.
      final doc = Fb2Parser.parseString(fb2WithEpigraph());
      final epi = doc.nodes
          .whereType<Fb2Paragraph>()
          .firstWhere((p) => p.role == Fb2BlockRole.epigraph);
      await tester.pumpApp(nodeView(epi));
      expect(find.text('All happy families are alike.'), findsOneWidget);
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      final leaf = span.children!.first as TextSpan;
      expect(leaf.style!.fontStyle, FontStyle.italic);
    });

    testWidgets('TC-FMT-AUTHOR-W text-author is right-aligned with an em-dash',
        (tester) async {
      const node = Fb2Paragraph(
        charOffset: 0,
        runs: [Fb2InlineRun('William Blake')],
        role: Fb2BlockRole.textAuthor,
      );
      await tester.pumpApp(nodeView(node));
      // Right-aligned within the reading column (AC-F3).
      expect(alignOf(tester), TextAlign.right);
      // The em-dash prefix is rendered (decorative chrome).
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      expect(span.toPlainText(), startsWith('—'));
      expect(span.toPlainText(), contains('William Blake'));
    });

    testWidgets('TC-FMT-SUB-W subtitle is a centered sub-heading',
        (tester) async {
      const node = Fb2Paragraph(
        charOffset: 0,
        runs: [Fb2InlineRun('In which a journey begins')],
        role: Fb2BlockRole.subtitle,
      );
      await tester.pumpApp(nodeView(node));
      expect(find.text('In which a journey begins'), findsOneWidget);
      expect(alignOf(tester), TextAlign.center);
      final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
      final leaf = span.children!.first as TextSpan;
      // Bold sub-heading, larger than body.
      expect(leaf.style!.fontWeight, FontWeight.w700);
      final bodySize = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.body,
      ).fontSize!;
      expect(leaf.style!.fontSize, greaterThan(bodySize));
    });

    testWidgets('TC-FMT-SCENE-W scene break renders a centered ornament',
        (tester) async {
      const node = Fb2Paragraph(
        charOffset: 0,
        runs: [Fb2InlineRun('* * *')],
        role: Fb2BlockRole.sceneBreak,
      );
      await tester.pumpApp(nodeView(node));
      // The raw asterisks are NOT shown; a consistent ornament is centered.
      expect(find.text('* * *'), findsNothing);
      expect(find.byType(Center), findsOneWidget);
      expect(find.text('⁂'), findsOneWidget);
    });

    testWidgets('TC-FMT-TITLE-W heading is centered + level hierarchy shrinks',
        (tester) async {
      const top = Fb2Heading(
        charOffset: 0,
        runs: [Fb2InlineRun('Book One')],
        level: 1,
      );
      await tester.pumpApp(nodeView(top));
      expect(alignOf(tester), TextAlign.center);
      final topSize =
          ((tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan)
                  .children!
                  .first as TextSpan)
              .style!
              .fontSize!;

      const nested = Fb2Heading(
        charOffset: 0,
        runs: [Fb2InlineRun('Chapter I')],
        level: 3,
      );
      await tester.pumpApp(nodeView(nested));
      final nestedSize =
          ((tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan)
                  .children!
                  .first as TextSpan)
              .style!
              .fontSize!;
      // A deeper level renders a notch smaller (AC-F6).
      expect(nestedSize, lessThan(topSize));
    });

    testWidgets('TC-FMT-VERSE-W multi-stanza poem renders all lines centered',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2MultiStanzaPoem());
      final verse = doc.nodes.whereType<Fb2Verse>().single;
      await tester.pumpApp(
        SizedBox(
          height: 800,
          child: SingleChildScrollView(child: nodeView(verse)),
        ),
      );
      expect(find.text('Tyger Tyger, burning bright,'), findsOneWidget);
      expect(find.text('Could frame thy fearful symmetry?'), findsOneWidget);
      // Every verse line is centered.
      final texts = tester.widgetList<Text>(find.byType(Text));
      expect(texts, isNotEmpty);
      expect(texts.every((t) => t.textAlign == TextAlign.center), isTrue);
    });

    testWidgets(
        'TC-FMT-INLINE-W sup/sub baseline-shift, code mono, strike line-through',
        (tester) async {
      const node = Fb2Paragraph(
        charOffset: 0,
        runs: [
          Fb2InlineRun('E=mc'),
          Fb2InlineRun('2', style: Fb2InlineStyle.superscript),
          Fb2InlineRun(' H'),
          Fb2InlineRun('2', style: Fb2InlineStyle.subscript),
          Fb2InlineRun('O '),
          Fb2InlineRun('code', style: Fb2InlineStyle.code),
          Fb2InlineRun(' '),
          Fb2InlineRun('gone', style: Fb2InlineStyle.strikethrough),
        ],
      );
      await tester.pumpApp(
        SizedBox(width: 400, child: nodeView(node)),
      );
      // The paragraph renders a Text.rich (textSpan != null); the two script
      // runs render inner Text(data) widgets inside WidgetSpans. Pick the rich
      // one (the only Text carrying a textSpan).
      final richText = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => t.textSpan != null);
      final span = richText.textSpan!;
      // sup/sub are real baseline-shifted WidgetSpans (a TextStyle alone can't
      // raise the baseline) — exactly two of them, each wrapping a Transform.
      // (Round 2 prepends a first-line-indent WidgetSpan wrapping a SizedBox; it
      // is NOT a script span, so we count only the Transform-wrapping ones.)
      final scriptSpans = <WidgetSpan>[];
      final leaves = <TextSpan>[];
      span.visitChildren((s) {
        if (s is WidgetSpan && s.child is Transform) scriptSpans.add(s);
        if (s is TextSpan && s.text != null) leaves.add(s);
        return true;
      });
      expect(scriptSpans, hasLength(2));
      final code = leaves.firstWhere((s) => s.text == 'code');
      expect(code.style!.fontFamily, ReadingTokens.monoFamily);
      final gone = leaves.firstWhere((s) => s.text == 'gone');
      expect(gone.style!.decoration, TextDecoration.lineThrough);
    });

    testWidgets('TC-FMT-IMG-W captioned image: centered + caption below',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2WithCaptionedImage());
      final img = doc.nodes.whereType<Fb2Image>().single;
      await tester.pumpApp(
        Fb2NodeView(
          node: img,
          colors: paper,
          family: ReadingFontFamily.serif,
          step: ReadingFontSizeStep.md,
          binaries: doc.binaries,
          palette: ReadingPalette.paper,
        ),
      );
      // Image centered + height-capped (a ConstrainedBox bounds it).
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(ConstrainedBox), findsWidgets);
      // The caption line renders under the image.
      expect(find.text('The harbour at dawn'), findsOneWidget);
    });

    testWidgets('TC-FMT-IMG-W2 image with no caption renders no caption line',
        (tester) async {
      final doc = Fb2Parser.parseString(fb2WithCover());
      await tester.pumpApp(
        ReaderImageView(
          binaryId: 'cover.png',
          binaries: doc.binaries,
          colors: paper,
          family: ReadingFontFamily.serif,
          step: ReadingFontSizeStep.md,
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      // No stray caption Text under a caption-less image.
      expect(find.byType(Text), findsNothing);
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
        // AC-1A: `Text.rich`, not `SelectableText`.
        expect(find.byType(SelectableText), findsNothing);
        expect(firstTextLeaf(tester).style!.color, colors.readingText);
      }
    });
  });
}
