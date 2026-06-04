// PerBookBreakdown widget specs — test-specs §6.3 (TC-WID-BRK-001).
//
// Renders one row per book {title, pages, share bar}, sorted desc as supplied;
// an empty list renders a short empty line. Also serves as the chart's textual
// / screen-reader fallback (SP-06 a11y) — each row exposes a Semantics label.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/statistics/domain/statistics_repository.dart';
import 'package:read_log/features/statistics/presentation/widgets/per_book_breakdown.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  group('PerBookBreakdown', () {
    testWidgets(
        'TC-WID-BRK-001: renders rows {title, pages, share bar}, desc order',
        (tester) async {
      await tester.pumpApp(
        const PerBookBreakdown(
          items: [
            BookPages(1, 'Dune', 35),
            BookPages(2, 'Sapiens', 10),
          ],
        ),
      );

      expect(find.text('Dune'), findsOneWidget);
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.text('35 pages'), findsOneWidget);
      expect(find.text('10 pages'), findsOneWidget);
      // A share bar per row.
      expect(find.byType(LinearProgressIndicator), findsNWidgets(2));

      // Leader fills its bar (share 1.0); the second is 10/35.
      final bars = tester
          .widgetList<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator),
          )
          .toList();
      expect(bars.first.value, 1.0);
      expect(bars[1].value, closeTo(10 / 35, 0.0001));
    });

    testWidgets('singular "page" for a 1-page book', (tester) async {
      await tester.pumpApp(
        const PerBookBreakdown(items: [BookPages(1, 'Dune', 1)]),
      );
      expect(find.text('1 page'), findsOneWidget);
    });

    testWidgets('TC-WID-BRK-001: empty list → empty message, no bars',
        (tester) async {
      await tester.pumpApp(const PerBookBreakdown(items: []));

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('No per-book reading'), findsOneWidget);
    });

    testWidgets('a11y: each row exposes a combined Semantics label (fallback)',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpApp(
        const PerBookBreakdown(items: [BookPages(1, 'Dune', 35)]),
      );

      // The screen-reader-reachable text fallback for the chart.
      expect(
        find.bySemanticsLabel('Dune: 35 pages'),
        findsOneWidget,
      );
      handle.dispose();
    });
  });
}
