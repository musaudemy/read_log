// PeriodNavigator widget specs — Stage 2b (TC-G-NAVW-001).
//
// A ◂ label ▸ control: prev/next callbacks fire and the label renders; the next
// control is DISABLED when canGoNext == false (D-FUTURE).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_navigator.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  group('PeriodNavigator (TC-G-NAVW-001)', () {
    testWidgets('TC-G-NAVW-001a: prev/next callbacks fire and label renders',
        (tester) async {
      var prevCalls = 0;
      var nextCalls = 0;
      await tester.pumpApp(
        PeriodNavigator(
          label: 'June 2026',
          total: 120,
          canGoNext: true,
          onPrev: () => prevCalls++,
          onNext: () => nextCalls++,
        ),
      );

      expect(find.text('June 2026'), findsOneWidget);
      expect(find.text('120 pages'), findsOneWidget);

      await tester.tap(find.byKey(const Key('period_nav_prev')));
      await tester.tap(find.byKey(const Key('period_nav_next')));
      await tester.pump();

      expect(prevCalls, 1);
      expect(nextCalls, 1);
    });

    testWidgets(
        'TC-G-NAVW-001b: next disabled when canGoNext=false; prev still works',
        (tester) async {
      var prevCalls = 0;
      var nextCalls = 0;
      await tester.pumpApp(
        PeriodNavigator(
          label: 'June 2026',
          canGoNext: false,
          onPrev: () => prevCalls++,
          onNext: () => nextCalls++,
        ),
      );

      // The next IconButton is disabled (onPressed == null).
      final nextButton = tester.widget<IconButton>(
        find.byKey(const Key('period_nav_next')),
      );
      expect(nextButton.onPressed, isNull);

      // Tapping next does nothing.
      await tester.tap(find.byKey(const Key('period_nav_next')));
      await tester.pump();
      expect(nextCalls, 0);

      // Prev still works.
      await tester.tap(find.byKey(const Key('period_nav_prev')));
      await tester.pump();
      expect(prevCalls, 1);
    });

    testWidgets('builds under dark theme without exception', (tester) async {
      await tester.pumpApp(
        PeriodNavigator(
          label: 'Apr – Jun 2026',
          canGoNext: true,
          onPrev: () {},
          onNext: () {},
        ),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
