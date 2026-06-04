// BookTile widget specs — test-specs §6.2 (TC-WID-TILE-001/002/003).
//
// Asserts the tile RENDERS pre-computed progress + page count, shows the
// "read today" chip only when readToday > 0, and shows a finished badge for a
// finished book. No business math in the widget — values come off the Book's
// ProgressEngine getters.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/books/presentation/widgets/book_tile.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  group('BookTile', () {
    testWidgets(
        'TC-WID-TILE-001: shows title, author, percent, current/total, '
        'read-today chip when > 0', (tester) async {
      await tester.pumpApp(
        BookTile(book: bookMidStarted300(currentPage: 60), readToday: 40),
      );

      expect(find.text('The Pragmatic Programmer'), findsOneWidget);
      expect(find.text('Hunt & Thomas'), findsOneWidget);
      expect(find.text('60 / 300'), findsOneWidget);
      // 60/300 = 20%.
      expect(find.text('20%'), findsOneWidget);
      expect(find.text('▲ 40 today'), findsOneWidget);
    });

    testWidgets('TC-WID-TILE-002: read-today chip absent when no reading today',
        (tester) async {
      await tester.pumpApp(
        BookTile(book: bookMidStarted300(currentPage: 60)),
      );

      expect(find.textContaining('today'), findsNothing);
      expect(find.text('60 / 300'), findsOneWidget);
    });

    testWidgets('TC-WID-TILE-003: finished book shows the finished badge',
        (tester) async {
      await tester.pumpApp(
        BookTile(book: bookAnimalFarm(currentPage: 112)),
      );

      // The finished check badge is rendered.
      final badge = tester.widget<Icon>(find.byIcon(Icons.check_circle));
      expect(badge.semanticLabel, 'Finished'); // a11y label exposed
      // 112/112 = 100%.
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('TC-WID-TILE-003: active book shows NO finished badge',
        (tester) async {
      await tester.pumpApp(
        BookTile(book: bookMidStarted300(currentPage: 60)),
      );
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });

    testWidgets('tapping the tile fires onTap', (tester) async {
      var tapped = false;
      await tester.pumpApp(
        BookTile(book: bookDune(), onTap: () => tapped = true),
      );

      await tester.tap(find.byType(BookTile));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });
}
