// fb2-rich-formatting Round 2 — body-typography backstops.
//
// TC-FMT-SELECT-001 (AC-NF3): the body first-line indent is a leading
//   WidgetSpan+SizedBox (NOT a whitespace text run), so a SelectionArea copy of
//   an indented paragraph contains the paragraph text with NO leading phantom
//   artifact — neither a leading space NOR the WidgetSpan object-replacement
//   character (U+FFFC). Proven with the project's Clipboard.setData mock + a real
//   SelectionArea selectAll→copySelection round-trip (the same headless approach
//   reader_selection_mode_test.dart uses).
// TC-FMT-PERF-HEADLESS (AC-NF4): a large synthetic node list (hundreds of body
//   paragraphs) builds through the REAL paragraph view + the new typography
//   (justify + indent + line-height) without timeout or exception — a gross-
//   regression catch. The real p95-frame gate stays the device
//   integration_test/reader_test.dart (this is only the headless backstop).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

import '../../../helpers/pump_app.dart';

void main() {
  // The object-replacement character a WidgetSpan contributes to a PLAIN-TEXT
  // render — the exact phantom AC-NF3 forbids from a copy.
  const objectReplacement = '￼';

  // ---------------------------------------------------------------------------
  // TC-FMT-SELECT-001 (AC-NF3) — indent copies clean.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-FMT-SELECT-001 (AC-NF3): copying a first-indented body paragraph '
      'has NO leading phantom artifact', (tester) async {
    final clipboardWrites = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>;
          clipboardWrites.add(args['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    // The real body paragraph view (with the first-line indent), wrapped in a
    // SelectionArea exactly as the reader does in selection mode.
    const text = 'Well, Prince, so Genoa and Lucca are now family estates.';
    await tester.pumpApp(
      const SelectionArea(
        child: Fb2NodeView(
          node: Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun(text)]),
          colors: ReadingThemeColors.paper,
          family: ReadingFontFamily.serif,
          step: ReadingFontSizeStep.md,
          binaries: {},
          palette: ReadingPalette.paper,
          // suppressIndent defaults false → the paragraph IS first-line indented.
        ),
      ),
    );
    await tester.pump();

    // Sanity: the indent really is present (a leading WidgetSpan), so the test
    // is exercising the at-risk path, not a no-indent paragraph.
    final span = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    expect(
      span.children!.first,
      isA<WidgetSpan>(),
      reason: 'the indented paragraph leads with the WidgetSpan indent',
    );

    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    region.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    // ignore: deprecated_member_use
    region.copySelection(SelectionChangedCause.toolbar);
    await tester.pump();

    expect(clipboardWrites, isNotEmpty, reason: 'the selection was copied');
    final copied = clipboardWrites.single;
    // The copied text is exactly the paragraph content — no phantom artifact:
    expect(copied, text);
    // …explicitly: no object-replacement char from the WidgetSpan indent…
    expect(copied.contains(objectReplacement), isFalse);
    // …and no leading whitespace (a whitespace-span technique would leak this).
    expect(copied, isNot(startsWith(' ')));
    expect(copied.trimLeft(), copied);
  });

  // ---------------------------------------------------------------------------
  // TC-FMT-PERF-HEADLESS (AC-NF4) — large body list builds without exception.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-FMT-PERF-HEADLESS (AC-NF4): hundreds of body paragraphs build '
      'through the real paragraph view with no exception', (tester) async {
    // A few hundred body paragraphs of realistic prose, rendered lazily exactly
    // as the reader does. Justify + the first-line-indent WidgetSpan add layout
    // cost; this asserts that cost stays bounded enough to BUILD headlessly (the
    // device p95 gate measures the actual frame budget).
    const sentence = 'The campaign wore on through the long grey months, and '
        'the chronicle of it filled page after page with names and dates. ';
    final nodes = <Fb2Node>[
      for (var i = 0; i < 400; i++)
        Fb2Paragraph(charOffset: i * 120, runs: const [Fb2InlineRun(sentence)]),
    ];

    await tester.pumpApp(
      SizedBox(
        height: 700,
        width: 400,
        child: ListView.builder(
          itemCount: nodes.length,
          itemBuilder: (context, i) => Fb2NodeView(
            node: nodes[i],
            colors: ReadingThemeColors.paper,
            family: ReadingFontFamily.serif,
            step: ReadingFontSizeStep.md,
            binaries: const {},
            palette: ReadingPalette.paper,
            // Mimic the no-indent rule: the first item is un-indented, the rest
            // (mid-block) carry the indent — so the heavy path is exercised.
            suppressIndent: i == 0,
          ),
        ),
      ),
    );
    // A couple of bounded pumps to scroll-build a window of items.
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump();

    expect(tester.takeException(), isNull);
    // The lazy list built only an on-screen window, not all 400 (bounded build).
    expect(find.byType(Text).evaluate().length, lessThan(nodes.length));
  });
}
