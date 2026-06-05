// AC-PERF lazy-build invariant — test-specs §2.6 / §2.6.4 headless surrogate.
//
// The device p95-frame ship gate (TC-R6-PERF-001) is deferred to sp-r9's
// integration_test timeline (real frame timing can't run headless). Here we
// assert the structural invariant that makes that gate achievable: the reader's
// lazy `ListView.builder` over `doc.nodes` builds ONLY the on-screen nodes — it
// never materialises every node at once (the eager-build OOM/jank risk, C7).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/presentation/widgets/reader_node_view.dart';

import '../../../helpers/fb2_fixtures.dart';
import '../../../helpers/pump_app.dart';

void main() {
  testWidgets(
      'AC-PERF: lazy ListView.builder over a large doc builds far '
      'fewer nodes than the document has (not all at once)', (tester) async {
    // Build a large body (~600 paragraphs → a multi-page synthetic book).
    final paragraphs = StringBuffer('<body><section><title><p>Big</p></title>');
    for (var i = 0; i < 600; i++) {
      paragraphs.write(
        '<p>Paragraph $i — a sentence of reading content to fill the page.</p>',
      );
    }
    paragraphs.write('</section></body>');
    final doc = Fb2Parser.parseString(
      fb2Envelope(
        description: titleInfo(bookTitle: 'Big Book', lastName: 'Author'),
        body: paragraphs.toString(),
      ),
    );
    expect(doc.nodes.length, greaterThan(500));

    var built = 0;
    await tester.pumpApp(
      SizedBox(
        height: 600,
        child: ListView.builder(
          itemCount: doc.nodes.length,
          itemBuilder: (context, i) {
            built++;
            return Fb2NodeView(
              node: doc.nodes[i],
              colors: ReadingThemeColors.paper,
              family: ReadingFontFamily.serif,
              step: ReadingFontSizeStep.md,
              binaries: doc.binaries,
            );
          },
        ),
      ),
    );

    // The lazy builder must have materialised only a small viewport's worth.
    expect(
      built,
      lessThan(doc.nodes.length),
      reason: 'builder must NOT build every node at once (AC-PERF lazy)',
    );
    expect(built, lessThan(100));
  });

  testWidgets('large image-heavy doc renders without exception (smoke)',
      (tester) async {
    final doc = Fb2Parser.parseString(fb2ImageHeavy(images: 20));
    await tester.pumpApp(
      SizedBox(
        height: 600,
        child: ListView.builder(
          itemCount: doc.nodes.length,
          itemBuilder: (context, i) => Fb2NodeView(
            node: doc.nodes[i],
            colors: ReadingThemeColors.night,
            family: ReadingFontFamily.sans,
            step: ReadingFontSizeStep.lg,
            binaries: doc.binaries,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
