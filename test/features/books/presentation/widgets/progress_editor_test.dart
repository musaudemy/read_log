// ProgressEditor widget specs — test-specs §6.2 (TC-WID-EDIT-001/002/003).
//
// Asserts: a valid page + Save fires onSave(page); "+1" increments; an
// out-of-range page shows an INLINE error and does NOT clamp or call onSave
// (no silent clamp — AC-05); keyboard "done" submits when valid.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/books/presentation/widgets/progress_editor.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  // Editor for a book: start 20, total 300, current 60.
  Widget editor({required ValueChanged<int> onSave}) => ProgressEditor(
        currentPage: 60,
        startPage: 20,
        totalPages: 300,
        onSave: onSave,
      );

  group('ProgressEditor', () {
    testWidgets('TC-WID-EDIT-001: valid page + Save fires onSave(page)',
        (tester) async {
      int? saved;
      await tester.pumpApp(editor(onSave: (p) => saved = p));

      await tester.enterText(
        find.byKey(const Key('progress_editor_field')),
        '120',
      );
      await tester.tap(find.byKey(const Key('progress_save')));
      await tester.pumpAndSettle();

      expect(saved, 120);
    });

    testWidgets('TC-WID-EDIT-001: "+1" increments the field then saves',
        (tester) async {
      int? saved;
      await tester.pumpApp(editor(onSave: (p) => saved = p));

      // Field starts at the current page (60); "+1" → 61.
      await tester.tap(find.byKey(const Key('progress_plus_one')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, '61'), findsOneWidget);
      expect(saved, 61);
    });

    testWidgets(
        'TC-WID-EDIT-002 (no silent clamp): 301 > total 300 → inline error, '
        'no clamp, onSave NOT called', (tester) async {
      var saveCalls = 0;
      await tester.pumpApp(editor(onSave: (_) => saveCalls++));

      await tester.enterText(
        find.byKey(const Key('progress_editor_field')),
        '301',
      );
      await tester.tap(find.byKey(const Key('progress_save')));
      await tester.pumpAndSettle();

      // onSave never fired; the field still reads 301 (NOT clamped to 300).
      expect(saveCalls, 0);
      expect(find.widgetWithText(TextField, '301'), findsOneWidget);
      expect(find.widgetWithText(TextField, '300'), findsNothing);
      // An inline error is shown.
      expect(find.textContaining('between 20 and 300'), findsOneWidget);
    });

    testWidgets('TC-WID-EDIT-003: keyboard "done" submits when valid',
        (tester) async {
      int? saved;
      await tester.pumpApp(editor(onSave: (p) => saved = p));

      await tester.enterText(
        find.byKey(const Key('progress_editor_field')),
        '200',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(saved, 200);
    });
  });
}
