import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/app_text_field.dart';

import '_harness.dart';

void main() {
  group('AppTextField', () {
    testWidgets('renders the label and forwards keystrokes via onChanged',
        (tester) async {
      final changes = <String>[];
      await tester.pumpAtom(
        AppTextField(
          label: 'Current page',
          onChanged: changes.add,
        ),
      );

      expect(find.text('Current page'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '60');
      expect(changes, contains('60'));
    });

    testWidgets('renders the externally-supplied errorText', (tester) async {
      await tester.pumpAtom(
        const AppTextField(
          label: 'Current page',
          errorText: 'Enter 20–300',
        ),
      );

      expect(find.text('Enter 20–300'), findsOneWidget);
    });

    testWidgets('seeds the field from initialValue when no controller given',
        (tester) async {
      await tester.pumpAtom(
        const AppTextField(
          label: 'Title',
          initialValue: 'Dune',
        ),
      );

      expect(find.text('Dune'), findsOneWidget);
    });

    testWidgets('honors an external controller', (tester) async {
      final controller = TextEditingController(text: 'Sapiens');
      addTearDown(controller.dispose);

      await tester.pumpAtom(
        AppTextField(label: 'Title', controller: controller),
      );

      expect(find.text('Sapiens'), findsOneWidget);
    });
  });
}
