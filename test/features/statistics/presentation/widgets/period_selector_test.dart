// PeriodSelector widget specs — test-specs §6.3 (TC-WID-SEL-001).
//
// A Day/Week/Month segmented control. Asserts tapping a segment fires
// onChanged(period) and the selected segment reflects the passed-in state.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/features/statistics/presentation/widgets/period_selector.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  group('PeriodSelector', () {
    testWidgets('TC-WID-SEL-001: tapping Week fires onChanged(Period.week)',
        (tester) async {
      Period? changed;
      await tester.pumpApp(
        PeriodSelector(
          selected: Period.day,
          onChanged: (p) => changed = p,
        ),
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(changed, Period.week);
    });

    testWidgets('TC-WID-SEL-001: the selected segment reflects state',
        (tester) async {
      await tester.pumpApp(
        PeriodSelector(selected: Period.month, onChanged: (_) {}),
      );

      final button = tester.widget<SegmentedButton<Period>>(
        find.byType(SegmentedButton<Period>),
      );
      expect(button.selected, {Period.month});
    });

    testWidgets('renders all three segments', (tester) async {
      await tester.pumpApp(
        PeriodSelector(selected: Period.day, onChanged: (_) {}),
      );
      expect(find.text('Day'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
    });
  });
}
