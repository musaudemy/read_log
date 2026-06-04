import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/progress_bar.dart';

import '_harness.dart';

void main() {
  group('ProgressBar', () {
    testWidgets('TC-WID-PROG-001: value 0.5 renders the indicator at half',
        (tester) async {
      await tester.pumpAtom(const ProgressBar(value: 0.5));

      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, 0.5);
    });

    testWidgets('TC-WID-PROG-001: 0.0 and 1.0 boundaries render without error',
        (tester) async {
      await tester.pumpAtom(const ProgressBar(value: 0));
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.0,
      );

      await tester.pumpAtom(const ProgressBar(value: 1));
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        1.0,
      );
    });

    testWidgets('clamps out-of-range values into [0, 1]', (tester) async {
      await tester.pumpAtom(const ProgressBar(value: 1.8));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        1.0,
      );

      await tester.pumpAtom(const ProgressBar(value: -0.5));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.0,
      );
    });
  });
}
