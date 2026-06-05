// Router specs — test-specs §6.4 (sp-r5: AC-R6 removed the manual
// `/book/new` + `/book/:id/edit` form routes — books are added only via the FB2
// import funnel, so those routes are gone and asserted-absent in
// no_manual_surface_test.dart / TC-R5-NOMAN-001):
//   TC-WID-ROUTE-001  /  -> HomeShell; /book/:id -> (read-only) detail;
//                     /reader/:id -> reader; /settings -> settings
//   TC-WID-ROUTE-002  unknown route (/nope) -> fallback / 404
//
// Drives the REAL buildRouter() + real ReadLogApp, with get_it registering the
// real cubits over MOCK repositories (project convention — see mock_di.dart for
// why a real in-memory DB is not pumped inside testWidgets). A seeded Book is
// supplied so the detail/reader routes resolve a real record.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/home_shell.dart';
import 'package:read_log/app/not_found_page.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/features/backup/presentation/settings_page.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/pages/book_detail_page.dart';
import 'package:read_log/features/reader/presentation/pages/reader_page.dart';

import '../helpers/mock_di.dart';
import '../helpers/mocks.dart';

void main() {
  late MockDi di;

  final seededBook = Book(
    id: 1,
    title: 'Dune',
    author: 'Frank Herbert',
    totalPages: 412,
    startPage: 20,
    currentPage: 60,
    createdAt: DateTime(2026, 6, 1),
    uuid: 'uuid-0001',
    filePath: 'uuid-0001.fb2',
    fileHash: 'hash',
    totalChars: 90000,
    confirmedOffset: 4200,
  );

  setUpAll(registerCommonFallbacks);

  setUp(() {
    di = registerMockDi(books: [seededBook], getBook: seededBook);
  });

  tearDown(() => di.dispose());

  // Pumps the real app driven from [location], then seeds the shell streams (so
  // the tabs leave their loading state) and settles.
  Future<void> pumpAt(WidgetTester tester, String location) async {
    final router = buildRouter(initialLocation: location);
    await tester.pumpWidget(ReadLogApp(router: router));
    await tester.pump();
    // Seed the single watchAllBooks stream + idle values so any visible cubit
    // reaches a loaded state.
    di.allBooks.add([seededBook]);
    di.activeBooks.add([seededBook]);
    di.finishedBooks.add(const []);
    di.streak.add(0);
    di.activeHabits.add(const []);
    di.habitTotals.add(const []);
    di.todayTotal.add(0);
    await tester.pumpAndSettle();
  }

  group('TC-WID-ROUTE-001 — each route resolves to its page', () {
    testWidgets('/ -> HomeShell', (tester) async {
      await pumpAt(tester, Routes.home);
      expect(find.byType(HomeShell), findsOneWidget);
    });

    testWidgets('/book/:id -> read-only detail', (tester) async {
      await pumpAt(tester, Routes.bookDetail(seededBook.id));
      expect(find.byType(BookDetailPage), findsOneWidget);
      // The seeded book's title shows in the detail app bar.
      expect(find.text('Dune'), findsWidgets);
    });

    testWidgets('/settings -> Settings', (tester) async {
      await pumpAt(tester, Routes.settings);
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(find.text('Settings'), findsWidgets);
    });

    testWidgets('/reader/:id -> ReaderPage (sp-r6)', (tester) async {
      await pumpAt(tester, Routes.reader(seededBook.id));
      expect(find.byType(ReaderPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('TC-WID-ROUTE-002 — unknown route -> fallback', () {
    testWidgets('/nope -> NotFoundPage (friendly 404, not a red screen)',
        (tester) async {
      await pumpAt(tester, '/nope');
      expect(find.byType(NotFoundPage), findsOneWidget);
      expect(find.text('Page not found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the 404 "Go home" action returns to the shell',
        (tester) async {
      await pumpAt(tester, '/nope');
      await tester.tap(find.text('Go home'));
      // The shell mounts fresh here and its cubits subscribe to the broadcast
      // streams, which don't replay; re-seed so they leave their loading state.
      await tester.pump();
      di.allBooks.add(const []);
      di.activeBooks.add(const []);
      di.finishedBooks.add(const []);
      di.streak.add(0);
      di.activeHabits.add(const []);
      di.habitTotals.add(const []);
      di.todayTotal.add(0);
      await tester.pumpAndSettle();
      expect(find.byType(HomeShell), findsOneWidget);
    });
  });
}
