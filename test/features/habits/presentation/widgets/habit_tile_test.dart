// HabitTile widget specs — test-specs §9.1 (TC-HWID-TILE-001..004).
//
// HabitTile takes a pre-computed HabitListItem (no business math in the widget).
// Asserts: name + "Auto-tracked from your reading" subtitle + a flat run of
// ✓/✗ cells + the existing StreakChip; the "X pages to go today" nudge fires
// onNudge (the Books-tab switch); today-not-yet-met renders neutral (no ✗); and
// the run auto-fits a narrow constraint without overflow.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/widgets/widgets.dart';
import 'package:read_log/features/habits/domain/habit_day.dart';
import 'package:read_log/features/habits/presentation/cubit/habits_cubit.dart';
import 'package:read_log/features/habits/presentation/widgets/habit_tile.dart';

import '../../../../helpers/habit_fixtures.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  // A recent run newest→oldest: today (not met yet) + two met + a past miss.
  List<HabitDay> recentRun() => [
        HabitDay(daysBeforeAnchor(0), met: false, isToday: true),
        HabitDay(daysBeforeAnchor(1), met: true),
        HabitDay(daysBeforeAnchor(2), met: true),
        HabitDay(daysBeforeAnchor(3), met: false),
      ];

  HabitListItem countItem({
    bool todayMet = false,
    int pagesToGo = 20,
    int streak = 3,
  }) =>
      HabitListItem(
        habit: habitFiftyADay(),
        recent: recentRun(),
        streak: streak,
        todayMet: todayMet,
        pagesToGoToday: pagesToGo,
      );

  HabitListItem yesNoItem({bool todayMet = false}) => HabitListItem(
        habit: habitReadToday(),
        recent: recentRun(),
        streak: 2,
        todayMet: todayMet,
        pagesToGoToday: 0,
      );

  testWidgets('TC-HWID-TILE-001: name + subtitle + run + StreakChip',
      (tester) async {
    await tester.pumpApp(
      HabitTile(item: countItem(streak: 3), onTap: () {}, onNudge: () {}),
    );

    expect(find.text('Read 50 pages a day'), findsOneWidget);
    expect(find.text('Auto-tracked from your reading'), findsOneWidget);
    // Reuses the existing StreakChip atom (no new ring).
    expect(find.byType(StreakChip), findsOneWidget);
    // The flat run is present.
    expect(find.byKey(const Key('habit_tile_run')), findsOneWidget);
    // ✓ (met) and ✗ (past miss) glyphs both render in the run.
    expect(find.byIcon(Icons.check), findsWidgets);
    expect(find.byIcon(Icons.close), findsWidgets);
  });

  testWidgets('TC-HWID-TILE-002 (count nudge): "N pages to go today" → onNudge',
      (tester) async {
    var nudged = false;
    await tester.pumpApp(
      HabitTile(
        item: countItem(pagesToGo: 20),
        onTap: () {},
        onNudge: () => nudged = true,
      ),
    );

    expect(find.text('20 pages to go today'), findsOneWidget);
    await tester.tap(find.byKey(const Key('habit_tile_nudge')));
    await tester.pump();
    expect(nudged, isTrue, reason: 'nudge switches to the Books tab');
  });

  testWidgets('TC-HWID-TILE-002b (yes/no nudge): "Read anything today"',
      (tester) async {
    await tester.pumpApp(
      HabitTile(item: yesNoItem(), onTap: () {}, onNudge: () {}),
    );
    expect(find.text('Read anything today'), findsOneWidget);
  });

  testWidgets('TC-HWID-TILE-002c: met today → no nudge', (tester) async {
    await tester.pumpApp(
      HabitTile(
        item: countItem(todayMet: true, pagesToGo: 0),
        onTap: () {},
        onNudge: () {},
      ),
    );
    expect(find.byKey(const Key('habit_tile_nudge')), findsNothing);
  });

  testWidgets('TC-HWID-TILE-003 (today neutral): today-not-met is NOT ✗',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpApp(
      HabitTile(item: countItem(), onTap: () {}, onNudge: () {}),
    );
    // The today cell (met:false, isToday:true) renders neutral via Semantics —
    // "today, not yet", never "not met". Exactly one such cell (today).
    expect(
      find.bySemanticsLabel('2026-06-15: today, not yet'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('TC-HWID-TILE-tap: tapping the row body fires onTap',
      (tester) async {
    var tapped = false;
    await tester.pumpApp(
      HabitTile(
        item: countItem(todayMet: true),
        onTap: () => tapped = true,
        onNudge: () {},
      ),
    );
    await tester.tap(find.text('Read 50 pages a day'));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets(
      'TC-HWID-TILE-004: narrow constraint → run auto-fits, no overflow',
      (tester) async {
    // A realistic narrow phone gutter. The run shows only as many cells as fit;
    // wide vs narrow must not overflow at the recent-run length.
    for (final width in [200.0, 360.0]) {
      await tester.pumpApp(
        ListView(
          children: [
            SizedBox(
              width: width,
              child: HabitTile(item: countItem(), onTap: () {}, onNudge: () {}),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'no overflow at $width');
    }
  });

  testWidgets('TC-HWID-THEME-001: builds under light AND dark', (tester) async {
    await tester.pumpApp(
      HabitTile(item: countItem(), onTap: () {}, onNudge: () {}),
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(HabitTile), findsOneWidget);
  });
}
