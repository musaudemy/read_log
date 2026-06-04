// DB-recovery screen spec — test-specs §6.4 TC-WID-SHELL-003 (F4 / AC-18):
// when the database can't be opened, the app renders a calm recovery screen
// (not the normal shell, not a crash) with a Retry affordance.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/db_recovery_screen.dart';

import '../helpers/pump_app.dart';

void main() {
  const message =
      'Could not open your reading data. The database may be corrupt.';

  group('TC-WID-SHELL-003 — DB-open failure renders the recovery screen', () {
    testWidgets('shows the recovery message and "Try again" (no crash)',
        (tester) async {
      await tester.pumpApp(
        DbRecoveryScreen(message: message, onRetry: () {}),
        wrapInScaffold: false,
      );

      expect(find.byKey(const Key('db_recovery_screen')), findsOneWidget);
      expect(find.text("Couldn't open your data"), findsOneWidget);
      expect(find.text(message), findsOneWidget);
      expect(find.byKey(const Key('db_recovery_retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Retry button fires its callback', (tester) async {
      var retried = 0;
      await tester.pumpApp(
        DbRecoveryScreen(message: message, onRetry: () => retried++),
        wrapInScaffold: false,
      );

      await tester.tap(find.byKey(const Key('db_recovery_retry')));
      await tester.pump();
      expect(retried, 1);
    });

    testWidgets('without onRetry the button is hidden (still no crash)',
        (tester) async {
      await tester.pumpApp(
        const DbRecoveryScreen(message: message),
        wrapInScaffold: false,
      );

      expect(find.byKey(const Key('db_recovery_screen')), findsOneWidget);
      expect(find.byKey(const Key('db_recovery_retry')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders in dark theme without overflow', (tester) async {
      await tester.pumpApp(
        DbRecoveryScreen(message: message, onRetry: () {}),
        brightness: Brightness.dark,
        wrapInScaffold: false,
      );
      expect(find.byKey(const Key('db_recovery_screen')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
