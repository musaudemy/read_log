// App-shell smoke spec (SP-07 sanity): pump the REAL ReadLogApp and exercise
// the production wiring — it builds without throwing, the today-total app bar
// reflects the app-wide cubit and updates LIVE (AC-08/09), and the shell
// navigates to a real route.
//
// get_it registers the real cubits over MOCK repositories (project convention;
// pumping a real in-memory Drift DB inside testWidgets hangs the runner — see
// mock_di.dart). The reactive today-total is a test-owned StreamController so
// the live update is driven deterministically.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/home_shell.dart';
import 'package:read_log/app/router.dart';

import '../helpers/mock_di.dart';
import '../helpers/mocks.dart';

void main() {
  late MockDi di;

  setUpAll(registerCommonFallbacks);

  setUp(() {
    di = registerMockDi();
  });

  tearDown(() => di.dispose());

  // Pumps the real app, seeds idle stream values so the cubits leave loading,
  // and settles.
  Future<void> pumpApp(WidgetTester tester, {int todayTotalValue = 0}) async {
    await tester.pumpWidget(const ReadLogApp());
    await tester.pump();
    // The 3-shelf library (sp-r5) subscribes to the SINGLE watchAllBooks stream;
    // seed it (empty) so BookshelfCubit leaves BookshelfLoading — otherwise the
    // Books tab spins a CircularProgressIndicator forever and pumpAndSettle never
    // returns. (activeBooks/finishedBooks are the legacy split, retained for any
    // spec that still drives them, but no longer what the library reads.)
    di.allBooks.add(const []);
    di.activeBooks.add(const []);
    di.finishedBooks.add(const []);
    di.streak.add(0);
    di.activeHabits.add(const []);
    di.habitTotals.add(const []);
    di.todayTotal.add(todayTotalValue);
    await tester.pumpAndSettle();
  }

  testWidgets('ReadLogApp pumps the real shell without throwing (empty DB)',
      (tester) async {
    await pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(HomeShell), findsOneWidget);

    // First run: the app-bar today-total reads an intentional 0, and the Books
    // tab shows its first-run import-guidance empty state (sp-r5 replaced the old
    // "Add your first book" text-row list with the FB2 import funnel — AC-R6).
    expect(find.byKey(const Key('app_bar_today_total')), findsWidgets);
    expect(find.text('0'), findsWidgets);
    expect(find.text('Import a book to start reading'), findsOneWidget);
  });

  testWidgets(
      'today-total app bar updates live when the shared cubit emits '
      '(AC-08/09 through the real shell)', (tester) async {
    await pumpApp(tester);

    // Initial headline: 0 pages today.
    expect(find.text('0'), findsWidgets);

    // A page logged elsewhere pushes a new total through the reactive stream
    // -> the app-wide TodayTotalCubit -> the app bar, with no manual refresh.
    di.todayTotal.add(40);
    await tester.pumpAndSettle();

    expect(find.text('40'), findsWidgets);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('navigates from the shell to /settings via the real router',
      (tester) async {
    final router = buildRouter();
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pump();
    // Seed the single watchAllBooks stream so the library leaves BookshelfLoading
    // (see pumpApp above) — without it pumpAndSettle hangs on the spinner.
    di.allBooks.add(const []);
    di.activeBooks.add(const []);
    di.finishedBooks.add(const []);
    di.streak.add(0);
    di.activeHabits.add(const []);
    di.habitTotals.add(const []);
    di.todayTotal.add(0);
    await tester.pumpAndSettle();

    // The app-bar Settings action (Books tab is visible -> tap the first).
    await tester.tap(find.byKey(const Key('settings_action')).first);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsWidgets);
    // The Backup section stub is present (SP-10 fills it in).
    expect(find.text('Backup'), findsOneWidget);
    expect(find.byKey(const Key('settings_export_tile')), findsOneWidget);
  });
}
