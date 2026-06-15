// MonthCalendarView widget specs — Stage 2b (TC-G-CAL-001..005).
//
// The Day view's month calendar: weekday-aligned (Mon-first), each day cell
// shows its page count, an optional tri-state goal mark (✓ / today-neutral /
// past-✗) with per-cell Semantics, header = month + total, ALWAYS renders at
// zero (D-EMPTY). Lifted from the old `habit_history_grid_test.dart` style.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/features/statistics/presentation/widgets/month_calendar_view.dart';

import '../../../../helpers/pump_app.dart';

/// The calendar is designed to live inside a scroll view (the stats page's
/// `ListView`); standalone tests wrap it so its full-month grid never overflows
/// the test viewport.
Widget _scrollable(Widget child) => SingleChildScrollView(child: child);

void main() {
  // June 2026: 30 days, June 1 is a Monday.
  final juneAnchor = DateTime(2026, 6, 15);
  // March 2026: March 1 is a Sunday (max leading blanks, Mon-first = 6).
  final marchAnchor = DateTime(2026, 3, 15);

  List<MonthGridCell> juneGrid() => DateRange.monthGridDays(juneAnchor);
  List<MonthGridCell> marchGrid() => DateRange.monthGridDays(marchAnchor);

  Map<String, int> pages(Map<DateTime, int> byDay) =>
      {for (final e in byDay.entries) civilDate(e.key): e.value};

  group('MonthCalendarView — alignment & day counts (TC-G-CAL-001/002)', () {
    testWidgets(
        'TC-G-CAL-001: weekday-aligned full month grid, 30 day cells, '
        'Mon..Sun header', (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(grid: juneGrid(), pagesByDate: const {}),
        ),
      );

      // Header labels M T W T F S S in order (7 of them).
      final headerLabels = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
      for (final label in headerLabels) {
        expect(find.text(label), findsWidgets);
      }

      // Exactly 30 real day cells for June 2026.
      final dayCells = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('day_cell_'),
      );
      expect(dayCells, findsNWidgets(30));
    });

    testWidgets(
        'TC-G-CAL-001: a month starting Sunday (March 2026) has 6 leading '
        'blanks', (tester) async {
      // monthGridDays prepends 6 SizedBox.shrink blanks before March 1 (Sun).
      final grid = marchGrid();
      final leadingBlanks = grid.takeWhile((c) => c.isBlank).length;
      expect(leadingBlanks, 6);

      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(grid: grid, pagesByDate: const {}),
        ),
      );
      // 31 real day cells for March.
      final dayCells = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('day_cell_'),
      );
      expect(dayCells, findsNWidgets(31));
    });

    testWidgets(
        'TC-G-CAL-002: each day cell shows its page count; a 0-page day still '
        'renders (D-EMPTY)', (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({
              DateTime(2026, 6, 14): 60,
              DateTime(2026, 6, 15): 0,
            }),
          ),
        ),
      );

      // The 06-14 cell renders its count 60.
      final cell14 = find.byKey(const Key('day_cell_2026-06-14'));
      expect(cell14, findsOneWidget);
      expect(
        find.descendant(of: cell14, matching: find.text('60')),
        findsOneWidget,
      );

      // The 0-page 06-15 cell still renders (shows 0).
      final cell15 = find.byKey(const Key('day_cell_2026-06-15'));
      expect(cell15, findsOneWidget);
      expect(
        find.descendant(of: cell15, matching: find.text('0')),
        findsWidgets,
      );
    });

    testWidgets(
        'always renders an all-zero month (no EmptyState short-circuit)',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(grid: juneGrid(), pagesByDate: const {}),
        ),
      );
      // All 30 cells present even with no reading at all.
      final dayCells = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('day_cell_'),
      );
      expect(dayCells, findsNWidgets(30));
      expect(tester.takeException(), isNull);
    });
  });

  group('MonthCalendarView — goal marks & Semantics (TC-G-CAL-003/004)', () {
    // 06-13 past-miss (false), 06-14 met (true), 06-15 today-not-yet (null).
    Map<String, bool?> goalMet() => {
          civilDate(DateTime(2026, 6, 13)): false,
          civilDate(DateTime(2026, 6, 14)): true,
          civilDate(DateTime(2026, 6, 15)): null,
        };

    testWidgets('TC-G-CAL-003: tri-state mark — met ✓ / past ✗ / today NEVER ✗',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({
              DateTime(2026, 6, 13): 20,
              DateTime(2026, 6, 14): 60,
            }),
            metByDate: goalMet(),
          ),
        ),
      );

      // 06-14 met → check icon.
      final cell14 = find.byKey(const Key('day_cell_2026-06-14'));
      expect(
        find.descendant(of: cell14, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      // 06-13 past miss → close icon.
      final cell13 = find.byKey(const Key('day_cell_2026-06-13'));
      expect(
        find.descendant(of: cell13, matching: find.byIcon(Icons.close)),
        findsOneWidget,
      );
      // 06-15 today not-yet → NEVER a close icon (neutral).
      final cell15 = find.byKey(const Key('day_cell_2026-06-15'));
      expect(
        find.descendant(of: cell15, matching: find.byIcon(Icons.close)),
        findsNothing,
      );
      expect(
        find.descendant(of: cell15, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
    });

    testWidgets('TC-G-CAL-003b: NO goal set → no marks, counts still render',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
            // metByDate null → no goal.
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      // Counts still rendered.
      final cell14 = find.byKey(const Key('day_cell_2026-06-14'));
      expect(
        find.descendant(of: cell14, matching: find.text('60')),
        findsOneWidget,
      );
    });

    testWidgets('TC-G-CAL-004: per-cell Semantics labels (a11y)',
        (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({
              DateTime(2026, 6, 13): 20,
              DateTime(2026, 6, 14): 60,
              DateTime(2026, 6, 15): 0,
            }),
            metByDate: goalMet(),
          ),
        ),
      );

      expect(
        find.bySemanticsLabel('2026-06-14: 60 pages, met'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('2026-06-13: 20 pages, not met'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('2026-06-15: 0 pages, today, not yet'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('TC-G-CAL-004b: day cells are read-only (no tap target)',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
            metByDate: goalMet(),
          ),
        ),
      );
      expect(find.byType(InkWell), findsNothing);
      expect(find.byType(GestureDetector), findsNothing);
    });
  });

  group('MonthCalendarView — header & theme (TC-G-CAL-005)', () {
    testWidgets('TC-G-CAL-005a: header shows the month + month total',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: const {},
            monthLabel: 'June 2026',
            monthTotal: 120,
          ),
        ),
      );
      expect(find.text('June 2026'), findsOneWidget);
      expect(find.text('120 pages'), findsOneWidget);
    });

    testWidgets('TC-G-CAL-005c: builds under dark theme without exception',
        (tester) async {
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
            metByDate: {
              civilDate(DateTime(2026, 6, 14)): true,
              civilDate(DateTime(2026, 6, 13)): false,
              civilDate(DateTime(2026, 6, 15)): null,
            },
          ),
        ),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  });

  // Marks appear/disappear with the goal (Stage 3 §3.3 — TC-G-MARK-001/002):
  // the calendar is purely driven by the `metByDate` it is handed (the cubit
  // owns the isMet derivation), so setting/clearing a goal = passing/removing
  // the map. A rebuild swaps the prop, mirroring the cubit re-emit.
  group('MonthCalendarView — marks appear/disappear (TC-G-MARK)', () {
    Map<String, bool?> goalMet() => {
          civilDate(DateTime(2026, 6, 13)): false,
          civilDate(DateTime(2026, 6, 14)): true,
          civilDate(DateTime(2026, 6, 15)): null,
        };

    testWidgets('TC-G-MARK-001: setting a goal makes tri-state marks appear',
        (tester) async {
      // No goal → no marks.
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      // Rebuild WITH a goal → marks appear; counts unchanged.
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({
              DateTime(2026, 6, 13): 20,
              DateTime(2026, 6, 14): 60,
            }),
            metByDate: goalMet(),
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsOneWidget); // 06-14 met
      expect(find.byIcon(Icons.close), findsOneWidget); // 06-13 miss
      expect(
        find.descendant(
          of: find.byKey(const Key('day_cell_2026-06-14')),
          matching: find.text('14'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('TC-G-MARK-002: clearing the goal removes all marks',
        (tester) async {
      // Goal set → marks present.
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
            metByDate: goalMet(),
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsOneWidget);

      // Rebuild WITHOUT a goal → marks gone; counts still shown.
      await tester.pumpApp(
        _scrollable(
          MonthCalendarView(
            grid: juneGrid(),
            pagesByDate: pages({DateTime(2026, 6, 14): 60}),
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('day_cell_2026-06-14')),
          matching: find.text('60'),
        ),
        findsOneWidget,
      );
    });
  });
}
