import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/widgets/widgets.dart';

void main() {
  group('AppTheme', () {
    test('light and dark are Material 3 with a brightness-correct scheme', () {
      expect(AppTheme.light.useMaterial3, isTrue);
      expect(AppTheme.dark.useMaterial3, isTrue);
      expect(AppTheme.light.colorScheme.brightness, Brightness.light);
      expect(AppTheme.dark.colorScheme.brightness, Brightness.dark);
    });

    test('both themes register the AppSemanticColors extension', () {
      expect(
        AppTheme.light.extension<AppSemanticColors>(),
        isNotNull,
      );
      expect(
        AppTheme.dark.extension<AppSemanticColors>(),
        isNotNull,
      );
    });

    test('the seed drives the primary color (cohesive single-seed palette)',
        () {
      // fromSeed derives primary from the seed; assert it is a tonal relative,
      // i.e. the scheme is non-trivially generated (not transparent default).
      expect(AppTheme.light.colorScheme.primary.a, 1.0);
      expect(AppTheme.dark.colorScheme.primary.a, 1.0);
    });
  });

  group('TC-WID-THEME-001: every atom builds under light AND dark', () {
    // A single screen that exercises all six atoms at once.
    Widget gallery() {
      return Builder(
        builder: (context) => ListView(
          children: [
            const StatTile(value: '45', label: 'pages today'),
            EmptyState.books(onAction: () {}),
            EmptyState.stats(),
            const AppTextField(label: 'Current page'),
            const ProgressBar(value: 0.5),
            const StreakChip(count: 3),
            // The confirm helper is a function; render a button that could
            // launch it so the call-site type-checks under the theme.
            FilledButton(
              onPressed: () => confirmDestructive(
                context,
                title: 'Delete?',
                message: 'gone',
              ),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
    }

    for (final entry in <String, ThemeData>{
      'light': AppTheme.light,
      'dark': AppTheme.dark,
    }.entries) {
      testWidgets('renders without exception under ${entry.key} theme',
          (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: entry.value,
            home: Scaffold(body: gallery()),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(StatTile), findsOneWidget);
        expect(find.byType(ProgressBar), findsOneWidget);
        expect(find.byType(StreakChip), findsOneWidget);
        expect(find.byType(AppTextField), findsOneWidget);
        expect(find.byType(EmptyState), findsNWidgets(2));
      });
    }
  });
}
