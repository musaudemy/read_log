// Router specs — test-specs §6.4:
//   TC-WID-ROUTE-001  /  -> HomeShell; /book/new -> form; /book/:id -> detail;
//                     /book/:id/edit -> form(edit); /settings -> settings
//   TC-WID-ROUTE-002  unknown route (/nope) -> fallback / 404
//
// Drives the REAL buildRouter() + real ReadLogApp, with get_it registering the
// real cubits over MOCK repositories (project convention — see mock_di.dart for
// why a real in-memory DB is not pumped inside testWidgets). A seeded Book is
// supplied so the detail/edit routes resolve a real record.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/app/app.dart';
import 'package:read_log/app/home_shell.dart';
import 'package:read_log/app/not_found_page.dart';
import 'package:read_log/app/router.dart';
import 'package:read_log/features/backup/presentation/settings_page.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/pages/book_detail_page.dart';
import 'package:read_log/features/books/presentation/pages/book_form_page.dart';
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
    // Seed empty/idle values so any visible cubit reaches a loaded state.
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

    testWidgets('/book/new -> add form', (tester) async {
      await pumpAt(tester, Routes.bookNew);
      expect(find.byType(BookFormPage), findsOneWidget);
      expect(find.text('Add book'), findsWidgets);
    });

    testWidgets('/book/:id -> detail', (tester) async {
      await pumpAt(tester, Routes.bookDetail(seededBook.id));
      expect(find.byType(BookDetailPage), findsOneWidget);
      // The seeded book's title shows in the detail app bar.
      expect(find.text('Dune'), findsWidgets);
    });

    testWidgets('/book/:id/edit -> edit form (seeded book)', (tester) async {
      await pumpAt(tester, Routes.bookEdit(seededBook.id));
      expect(find.byType(BookFormPage), findsOneWidget);
      // Edit mode shows the "Edit book" title and the "Save changes" CTA.
      expect(find.text('Edit book'), findsWidgets);
      expect(find.text('Save changes'), findsOneWidget);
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

    testWidgets('/book/:id/edit with an unknown id -> 404 (no crash)',
        (tester) async {
      // getBook returns the seeded book for any id by default; for this case
      // make it return null so the loader falls back to the not-found screen.
      di = await _withMissingBook(di);
      await pumpAt(tester, Routes.bookEdit(999999));
      expect(find.byType(NotFoundPage), findsOneWidget);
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

/// Re-registers the mock DI with `getBook`/`watchBook` returning null (the book
/// was deleted), for the edit-route not-found case.
Future<MockDi> _withMissingBook(MockDi current) async {
  await current.dispose();
  return registerMockDi();
}
