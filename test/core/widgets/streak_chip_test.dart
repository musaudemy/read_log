import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/streak_chip.dart';

import '_harness.dart';

void main() {
  group('StreakChip', () {
    testWidgets('TC-WID-STREAK-001: count 3 renders "🔥 3 days"',
        (tester) async {
      await tester.pumpAtom(const StreakChip(count: 3));

      expect(find.text('🔥'), findsOneWidget);
      expect(find.text('3 days'), findsOneWidget);
    });

    testWidgets('uses the singular "day" for a 1-day streak', (tester) async {
      await tester.pumpAtom(const StreakChip(count: 1));

      expect(find.text('1 day'), findsOneWidget);
    });

    testWidgets('TC-WID-STREAK-001: count 0 is hidden by default',
        (tester) async {
      await tester.pumpAtom(const StreakChip(count: 0));

      expect(find.text('🔥'), findsNothing);
      expect(find.byType(SizedBox), findsWidgets); // the shrink placeholder
    });

    testWidgets('renders a 0 streak when hideWhenZero is false',
        (tester) async {
      await tester.pumpAtom(const StreakChip(count: 0, hideWhenZero: false));

      expect(find.text('0 days'), findsOneWidget);
    });

    testWidgets('renders under the dark theme without exception',
        (tester) async {
      await tester.pumpAtom(
        const StreakChip(count: 5),
        brightness: Brightness.dark,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('5 days'), findsOneWidget);
    });
  });
}
