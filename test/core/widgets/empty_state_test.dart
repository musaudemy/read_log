import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/empty_state.dart';

import '_harness.dart';

void main() {
  group('EmptyState', () {
    testWidgets(
        'TC-WID-EMPTY-001: renders icon, title, subtitle and a tappable CTA '
        'that fires its callback', (tester) async {
      var tapped = 0;
      await tester.pumpAtom(
        EmptyState(
          icon: Icons.menu_book_outlined,
          title: 'Nothing here',
          subtitle: 'Add something to begin.',
          actionLabel: 'Add',
          onAction: () => tapped++,
        ),
      );

      expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
      expect(find.text('Nothing here'), findsOneWidget);
      expect(find.text('Add something to begin.'), findsOneWidget);

      // The CTA is a FilledButton.icon (a FilledButton subtype); tap via its
      // label and assert the callback fired.
      await tester.tap(find.text('Add'));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('renders without a CTA when no action is supplied',
        (tester) async {
      await tester.pumpAtom(
        const EmptyState(
          icon: Icons.info_outline,
          title: 'No action',
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TC-WID-EMPTY-002: Books variant shows "Add your first book"',
        (tester) async {
      await tester.pumpAtom(EmptyState.books(onAction: () {}));

      expect(find.text('Add your first book'), findsOneWidget);
      // CTA present (FilledButton.icon → a FilledButton subtype).
      expect(find.text('Add book'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is FilledButton),
        findsOneWidget,
      );
    });

    testWidgets(
        'TC-WID-EMPTY-002: Stats variant shows "Log some pages to see your '
        'stats."', (tester) async {
      await tester.pumpAtom(EmptyState.stats());

      expect(
        find.text('Log some pages to see your stats.'),
        findsOneWidget,
      );
      // Stats empty state has no CTA.
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
