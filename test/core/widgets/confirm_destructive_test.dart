import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/widgets/confirm_destructive.dart';

void main() {
  /// Pumps a button that opens [confirmDestructive] and records the resolved
  /// result, so tests can drive the dialog through a real Navigator/overlay.
  Future<bool?> showAndGetResult(
    WidgetTester tester, {
    required Finder Function() tapTarget,
  }) async {
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await confirmDestructive(
                    context,
                    title: 'Delete book?',
                    message: 'This removes the book and its history.',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // Dialog is up — title + actions visible.
    expect(find.text('Delete book?'), findsOneWidget);

    await tester.tap(tapTarget());
    await tester.pumpAndSettle();

    return result;
  }

  group('confirmDestructive', () {
    testWidgets('TC-WID-CONF-001: tapping Delete resolves to true',
        (tester) async {
      final result = await showAndGetResult(
        tester,
        tapTarget: () => find.widgetWithText(FilledButton, 'Delete'),
      );

      expect(result, isTrue);
    });

    testWidgets('TC-WID-CONF-002: tapping Cancel resolves to false',
        (tester) async {
      final result = await showAndGetResult(
        tester,
        tapTarget: () => find.widgetWithText(TextButton, 'Cancel'),
      );

      expect(result, isFalse);
    });

    testWidgets('TC-WID-CONF-002: barrier dismiss resolves to false',
        (tester) async {
      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await confirmDestructive(
                      context,
                      title: 'Delete book?',
                      message: 'gone forever',
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // Tap outside the dialog (top-left corner) to dismiss via the scrim.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(result, isFalse);
    });
  });
}
