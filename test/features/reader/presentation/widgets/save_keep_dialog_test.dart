// On-exit Save/Keep dialog widget specs — test-specs §2.7.2 (TC-R7-DLG-001/002).
// The neutral confirmExitProgress dialog: Keep is the emphasized/default action
// and the safe dismiss result; Save is the affirmative opt-in (AC-R14).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/widgets.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  /// Pumps a button that, when tapped, opens [confirmExitProgress] and records
  /// the result into [holder]. Returns nothing; the test taps 'open' then the
  /// dialog action, and reads `holder.value` after settling.
  Future<void> pumpOpener(
    WidgetTester tester,
    _Holder holder, {
    int savePage = 50,
    int keepPage = 35,
  }) async {
    await tester.pumpApp(
      Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            onPressed: () async {
              holder.value = await confirmExitProgress(
                context,
                savePage: savePage,
                keepPage: keepPage,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'TC-R7-DLG-001: dialog shows both page numbers; Keep is the default '
      'emphasized action', (tester) async {
    final holder = _Holder();
    await pumpOpener(tester, holder, savePage: 50, keepPage: 35);

    expect(find.text('Update your progress?'), findsOneWidget);
    expect(find.byKey(const Key('exit_progress_keep')), findsOneWidget);
    expect(find.byKey(const Key('exit_progress_save')), findsOneWidget);
    expect(find.textContaining('page 50'), findsWidgets); // body mentions X
    expect(find.text('Keep p.35'), findsOneWidget);
    expect(find.text('Save p.50'), findsOneWidget);

    // Keep = TextButton (default), Save = FilledButton (affirmative).
    expect(find.widgetWithText(TextButton, 'Keep p.35'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save p.50'), findsOneWidget);

    await tester.tap(find.byKey(const Key('exit_progress_keep')));
    await tester.pumpAndSettle();
    expect(holder.value, ExitProgressChoice.keep);
  });

  testWidgets('TC-R7-DLG-002: tapping Save returns save', (tester) async {
    final holder = _Holder();
    await pumpOpener(tester, holder);

    await tester.tap(find.byKey(const Key('exit_progress_save')));
    await tester.pumpAndSettle();
    expect(holder.value, ExitProgressChoice.save);
  });

  testWidgets('TC-R7-DLG-002: dismiss (scrim/back) defaults to Keep',
      (tester) async {
    final holder = _Holder();
    await pumpOpener(tester, holder);

    // Dismiss via the barrier (tap outside the dialog).
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(
      holder.value,
      ExitProgressChoice.keep,
      reason: 'a dismiss is the safe up-only default',
    );
  });
}

/// A tiny mutable holder for the async dialog result.
class _Holder {
  ExitProgressChoice? value;
}
