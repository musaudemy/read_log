// Habit route specs — test-specs §9.5 (TC-HWID-ROUTE-001/002 for /habit/*).
//
// Drives the REAL buildRouter() + ReadLogApp with get_it over MOCK repos
// (mock_di.dart). A seeded habit resolves the detail/edit routes; an unknown id
// falls to the NotFound page (no crash).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/not_found_page.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/features/habits/presentation/pages/habit_detail_page.dart';
import 'package:read_log/features/habits/presentation/pages/habit_form_page.dart';

import '../helpers/habit_fixtures.dart';
import '../helpers/mock_di.dart';
import '../helpers/mocks.dart';

void main() {
  late MockDi di;

  final seededHabit = habitFiftyADay();

  setUpAll(registerCommonFallbacks);

  setUp(() {
    di = registerMockDi(getHabit: seededHabit);
  });

  tearDown(() => di.dispose());

  // Pumps the real app at [location], seeds the shell streams (so the shell's
  // tabs leave loading if it mounts), and settles.
  Future<void> pumpAt(WidgetTester tester, String location) async {
    final router = buildRouter(initialLocation: location);
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pump();
    di.activeBooks.add(const []);
    di.finishedBooks.add(const []);
    di.streak.add(0);
    di.activeHabits.add(const []);
    di.habitTotals.add(const []);
    di.todayTotal.add(0);
    await tester.pumpAndSettle();
  }

  group('TC-HWID-ROUTE-001 — habit routes resolve', () {
    testWidgets('/habit/new -> form (add)', (tester) async {
      await pumpAt(tester, Routes.habitNew);
      expect(find.byType(HabitFormPage), findsOneWidget);
      expect(find.text('New habit'), findsWidgets);
    });

    testWidgets('/habit/:id -> detail', (tester) async {
      await pumpAt(tester, Routes.habitDetail(seededHabit.id));
      expect(find.byType(HabitDetailPage), findsOneWidget);
      // The seeded habit's name shows in the detail app bar.
      expect(find.text('Read 50 pages a day'), findsWidgets);
    });

    testWidgets('/habit/:id/edit -> form (edit, seeded habit)', (tester) async {
      await pumpAt(tester, Routes.habitEdit(seededHabit.id));
      expect(find.byType(HabitFormPage), findsOneWidget);
      expect(find.text('Edit habit'), findsWidgets);
      expect(find.text('Save changes'), findsOneWidget);
    });
  });

  group('TC-HWID-ROUTE-002 — unknown habit id -> NotFound', () {
    testWidgets('/habit/:id with an unknown id -> NotFound (no crash)',
        (tester) async {
      // getHabit returns null for the missing id.
      di = await _withMissingHabit(di);
      await pumpAt(tester, Routes.habitDetail(999999));
      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('/habit/:id/edit with an unknown id -> NotFound',
        (tester) async {
      di = await _withMissingHabit(di);
      await pumpAt(tester, Routes.habitEdit(999999));
      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Re-registers the mock DI with `getHabit` returning null (the habit was
/// deleted), for the not-found cases.
Future<MockDi> _withMissingHabit(MockDi di) async {
  await di.dispose();
  return registerMockDi();
}
