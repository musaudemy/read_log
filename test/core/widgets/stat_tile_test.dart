import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/stat_tile.dart';

import '_harness.dart';

void main() {
  group('StatTile', () {
    testWidgets('TC-WID-STAT-001: renders the given value and label',
        (tester) async {
      await tester.pumpAtom(
        const StatTile(value: '45', label: 'pages today'),
      );

      expect(find.text('45'), findsOneWidget);
      expect(find.text('pages today'), findsOneWidget);
    });

    testWidgets(
        'TC-WID-STAT-002: statHeadline survives textScaleFactor 2.0 with no '
        'overflow', (tester) async {
      await tester.pumpAtom(
        // A wide value at a narrow width is the worst case for overflow.
        const StatTile(value: '1234', label: 'pages today'),
        textScaleFactor: 2.0,
        width: 120,
      );

      // No RenderFlex / FittedBox overflow should have been thrown.
      expect(tester.takeException(), isNull);
      expect(find.text('1234'), findsOneWidget);
      expect(find.text('pages today'), findsOneWidget);
    });

    testWidgets('exposes a combined semantic label for screen readers',
        (tester) async {
      await tester.pumpAtom(
        const StatTile(value: '45', label: 'pages today'),
      );

      expect(
        find.bySemanticsLabel('45 pages today'),
        findsOneWidget,
      );
    });

    testWidgets('renders under the dark theme without exception',
        (tester) async {
      await tester.pumpAtom(
        const StatTile(value: '7', label: 'pages today'),
        brightness: Brightness.dark,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('7'), findsOneWidget);
    });
  });
}
