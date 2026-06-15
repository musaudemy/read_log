// TC-OPEN-IMMERSIVE (reader-polish-4 Fix A / AC-R2) — tapping a book on the
// bookshelf must NOT touch the system UI: it just navigates to the reader. This
// REPLACES the polish-3 assertion (which expected the bookshelf to apply
// `immersiveSticky` BEFORE the push). polish-3 applying immersive at the tap
// only moved the "bump" onto the bookshelf (the bars collapsed here, before
// navigating); hiding the bars is now deferred to the reader, which goes
// immersive only AFTER its open transition completes.
//
// We capture the `SystemChrome.setEnabledSystemUIMode` platform-channel calls
// (each carries the `SystemUiMode.<name>` string) and assert that tapping a
// cover card fires NO such call (AC-R2) while still pushing the reader route.
// The reader route is stubbed with a placeholder so the `context.push` does not
// build the real ReaderScreen (which would apply its OWN deferred immersive and
// muddy the assertion that the *bookshelf* fires nothing).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/utils/id_generator.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/pages/bookshelf_page.dart';

import '../../../../helpers/mock_di.dart';
import '../../../../helpers/mocks.dart';

void main() {
  late MockDi di;
  late Directory tempBooksDir;

  setUpAll(registerCommonFallbacks);

  setUp(() async {
    di = registerMockDi();

    // The cover-card loader resolves `fileMissing` via `getIt<BookFileStore>()`
    // — register a REAL store over a temp dir and write the book's file so the
    // file is present (fileMissing == false), so tapping opens the reader rather
    // than the missing-file dialog. mock_di does not register a BookFileStore.
    tempBooksDir = await Directory.systemTemp.createTemp('readlog_open_reader');
    final store = BookFileStore(booksDir: tempBooksDir, newId: uuidV4);
    getIt.registerSingleton<BookFileStore>(store);
    await File('${tempBooksDir.path}${Platform.pathSeparator}uuid-1.fb2')
        .writeAsString('<FictionBook/>');
  });

  tearDown(() async {
    await di
        .dispose(); // resets getIt (incl. the BookFileStore registered here)
    if (tempBooksDir.existsSync()) {
      await tempBooksDir.delete(recursive: true);
    }
  });

  final createdAt = DateTime(2026, 6, 5);
  // A book on the Reading shelf (the default) — confirmedOffset > 0 — with a
  // file path matching the temp file written above.
  final readingBook = Book(
    id: 1,
    title: 'Active One',
    author: 'Author 1',
    totalPages: 60,
    startPage: 0,
    currentPage: 0,
    createdAt: createdAt,
    uuid: 'uuid-1',
    filePath: 'uuid-1.fb2',
    fileHash: 'hash-1',
    totalChars: 90000,
    confirmedOffset: 4200,
  );

  testWidgets(
      'TC-OPEN-IMMERSIVE (AC-R2): tapping a book does NOT call '
      'setEnabledSystemUIMode — it only pushes the reader route',
      (tester) async {
    final modes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    // A router with the bookshelf at `/` and a PLACEHOLDER reader route, so the
    // `context.push('/reader/:id')` resolves without building the real reader
    // (whose own deferred immersive would confound the assertion).
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, __) => const BookshelfPage()),
        GoRoute(
          path: '/reader/:id',
          builder: (_, __) => const Scaffold(
            body: Center(child: Text('reader-placeholder')),
          ),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();
    di.todayTotal.add(0);
    di.allBooks.add([readingBook]);
    await tester.pumpAndSettle();

    // Sanity: the reading book's card is shown on the default (Reading) shelf.
    expect(find.byKey(const Key('cover_card_1')), findsOneWidget);

    // Tapping the card opens the reader. The bookshelf must NOT have touched the
    // system UI (the polish-3 pre-push immersive was reverted — AC-R2); hiding
    // the bars is the reader's job, after its open transition.
    modes.clear();
    await tester.tap(find.byKey(const Key('cover_card_1')));
    await tester.pumpAndSettle();

    expect(
      modes,
      isEmpty,
      reason: 'tapping a book must not change the system UI before navigating '
          '(reverted polish-3 pre-push immersive — AC-R2)',
    );
    // And we actually navigated (the placeholder reader route is on screen).
    expect(find.text('reader-placeholder'), findsOneWidget);
  });
}
