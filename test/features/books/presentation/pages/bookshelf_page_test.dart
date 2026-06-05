// BookshelfPage widget specs — test-specs §2.5.3
// (TC-R5-WID-003 3-shelf scaffold, TC-R5-WID-EMPTY-001 import guidance).
//
// Drives the real BookshelfPage over MOCK repositories (project convention —
// mock_di.dart), seeding the single watchAllBooks stream to populate the three
// shelves and asserting the segmented selector switches shelves.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/pages/bookshelf_page.dart';

import '../../../../helpers/mock_di.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late MockDi di;

  setUpAll(registerCommonFallbacks);
  setUp(() => di = registerMockDi());
  tearDown(() => di.dispose());

  final createdAt = DateTime(2026, 6, 5);
  Book fb2({
    required int id,
    required String title,
    int confirmedOffset = 0,
    DateTime? finishedAt,
  }) =>
      Book(
        id: id,
        title: title,
        author: 'Author $id',
        totalPages: 60,
        startPage: 0,
        currentPage: 0,
        createdAt: createdAt,
        finishedAt: finishedAt,
        uuid: 'uuid-$id',
        filePath: 'uuid-$id.fb2',
        fileHash: 'hash-$id',
        totalChars: 90000,
        confirmedOffset: confirmedOffset,
      );

  Future<void> pump(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/',
      routes: [GoRoute(path: '/', builder: (_, __) => const BookshelfPage())],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    di.todayTotal.add(0);
  }

  testWidgets(
      'TC-R5-WID-003: three labelled shelves; switching shelves shows the '
      'selected shelf\'s books', (tester) async {
    await pump(tester);
    di.allBooks.add([
      fb2(id: 1, title: 'Unread One'),
      fb2(id: 2, title: 'Active One', confirmedOffset: 4200),
      fb2(
        id: 3,
        title: 'Done One',
        confirmedOffset: 90000,
        finishedAt: createdAt,
      ),
    ]);
    await tester.pumpAndSettle();

    // The segmented shelf selector is present with the three labels.
    expect(find.byKey(const Key('shelf_selector')), findsOneWidget);
    expect(find.textContaining('Reading'), findsWidgets);
    expect(find.textContaining('Not started'), findsWidgets);
    expect(find.textContaining('Finished'), findsWidgets);

    // Default shelf = Reading → shows the started book only.
    // A coverless card renders its title TWICE (the in-cover BookCoverPlaceholder
    // title + the under-cover title block — see TC-R5-WID-002), so the present
    // book is asserted with findsWidgets; the OTHER shelves' books being
    // findsNothing is the load-bearing "switching works" check.
    expect(find.text('Active One'), findsWidgets);
    expect(find.text('Unread One'), findsNothing);
    expect(find.text('Done One'), findsNothing);

    // Switch to Not started.
    await tester.tap(find.text('Not started 1'));
    await tester.pumpAndSettle();
    expect(find.text('Unread One'), findsWidgets);
    expect(find.text('Active One'), findsNothing);

    // Switch to Finished.
    await tester.tap(find.text('Finished 1'));
    await tester.pumpAndSettle();
    expect(find.text('Done One'), findsWidgets);
    expect(find.text('Unread One'), findsNothing);
  });

  testWidgets(
      'TC-R5-WID-EMPTY-001: empty library shows the import guidance + CTA '
      '(no segmented selector, no extended FAB)', (tester) async {
    await pump(tester);
    di.allBooks.add(const []);
    await tester.pumpAndSettle();

    // The first-run "how to add a book" guidance (CEO R-4 / AC-IMPORT-INTENT).
    expect(find.text('Import a book to start reading'), findsOneWidget);
    expect(find.textContaining('.fb2'), findsWidgets);
    // The import CTA is present (keyed import_book_fab).
    expect(find.byKey(const Key('import_book_fab')), findsOneWidget);
    // The shelf selector is hidden while the library is completely empty.
    expect(find.byKey(const Key('shelf_selector')), findsNothing);
  });

  testWidgets('non-empty library shows the extended Import FAB',
      (tester) async {
    await pump(tester);
    di.allBooks.add([fb2(id: 1, title: 'Active One', confirmedOffset: 4200)]);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('import_book_fab')), findsOneWidget);
    expect(find.text('Import'), findsWidgets);
  });
}
