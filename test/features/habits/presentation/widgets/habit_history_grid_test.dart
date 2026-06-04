// HabitHistoryGrid widget specs — test-specs §9.2 (TC-HWID-GRID-001..003).
//
// A pure widget over a List<HabitDay>. Asserts: 21 weekday-aligned day cells;
// met=✓ / past-miss=✗ / today-not-yet=neutral (never ✗); per-cell Semantics
// labels; read-only (no toggle). GRID-004 (expand control) + GRID-005 (best
// streak StatTile) live in the detail-page spec.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';
import 'package:read_log/features/habits/presentation/widgets/habit_day_cell.dart';
import 'package:read_log/features/habits/presentation/widgets/habit_history_grid.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  // 21 ascending days ending today; met on a couple of past days, today unmet.
  List<HabitDay> grid21() => gridEndingToday(21, metDaysAgo: {1, 2, 5});

  // Pumps the grid inside a scroll view (its GridView is shrink-wrapped).
  Future<void> pumpGrid(
    WidgetTester tester,
    List<HabitDay> days, {
    Brightness brightness = Brightness.light,
  }) =>
      tester.pumpApp(
        SingleChildScrollView(child: HabitHistoryGrid(days: days)),
        brightness: brightness,
      );

  testWidgets('TC-HWID-GRID-001: 21 weekday-aligned day cells; ✓ + ✗ present',
      (tester) async {
    await pumpGrid(tester, grid21());

    // 21 day cells rendered (leading blanks are SizedBox.shrink, not cells).
    expect(find.byType(HabitDayCell), findsNWidgets(21));
    // Met cells show ✓; past misses show ✗.
    expect(find.byIcon(Icons.check), findsWidgets);
    expect(find.byIcon(Icons.close), findsWidgets);
    expect(find.byKey(const Key('habit_history_grid')), findsOneWidget);
  });

  testWidgets('TC-HWID-GRID-002 (today never ✗): today cell renders neutral',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpGrid(tester, grid21());

    // Today (06-15) is met:false + isToday → "today, not yet", never "not met".
    expect(
      find.bySemanticsLabel('2026-06-15: today, not yet'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('TC-HWID-GRID-003 (a11y): met / not met / today labels exposed',
      (tester) async {
    final handle = tester.ensureSemantics();
    // 06-14 met, 06-13 miss, 06-15 today-not-yet.
    final days = gridEndingToday(3, metDaysAgo: {1});
    await pumpGrid(tester, days);

    expect(find.bySemanticsLabel('2026-06-14: met'), findsOneWidget);
    expect(find.bySemanticsLabel('2026-06-13: not met'), findsOneWidget);
    expect(find.bySemanticsLabel('2026-06-15: today, not yet'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('TC-HWID-GRID-003b: cells are read-only (no tap target)',
      (tester) async {
    await pumpGrid(tester, grid21());
    // No InkWell/GestureDetector inside the cells — completion is auto-derived.
    expect(
      find.descendant(
        of: find.byType(HabitDayCell).first,
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
  });

  testWidgets('TC-HWID-THEME-001: grid builds under dark theme',
      (tester) async {
    await pumpGrid(tester, grid21(), brightness: Brightness.dark);
    expect(tester.takeException(), isNull);
  });
}
