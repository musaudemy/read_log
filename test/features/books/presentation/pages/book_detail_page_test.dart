// BookDetailView flow specs — test-specs §6 (detail update flow + "▲ N today";
// finish→Undo snackbar; delete confirm path). Drives the real
// ProgressUpdateCubit + ProgressEditor; the BookRepository is mocked in get_it
// for the recent-entries stream and the delete call.
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/theme/theme.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/domain/book_reading_entry.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/presentation/cubit/book_reminder_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/progress_update_cubit.dart';
import 'package:read_log/features/books/presentation/pages/book_detail_page.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;

  setUp(() {
    repo = MockBookRepository();
    // Recent-entries stream consumed by the detail body.
    when(() => repo.watchRecentEntries(any(), limit: any(named: 'limit')))
        .thenAnswer((_) => Stream.value(const <BookReadingEntry>[]));
    // The detail body now also renders the SP-H4 reminder field, whose cubit
    // hits these read/persist paths — stub them inert.
    when(
      () => repo.setReminder(
        any(),
        enabled: any(named: 'enabled'),
        time: any(named: 'time'),
      ),
    ).thenAnswer((_) async => const Result.success(null));
    // get_it must resolve a BookRepository (the page reads it directly) plus the
    // ReminderField's noop scheduler + BookReminderCubit factory.
    getIt
      ..registerSingleton<BookRepository>(repo)
      ..registerSingleton<ReminderScheduler>(const NoopReminderScheduler())
      ..registerFactoryParam<BookReminderCubit, Book, void>(
        (book, _) => BookReminderCubit(
          getIt<BookRepository>(),
          getIt<ReminderScheduler>(),
          book: book,
        ),
      );
  });

  tearDown(() async => getIt.reset());

  Future<ProgressUpdateCubit> pumpDetail(
    WidgetTester tester, {
    int currentPage = 20,
  }) async {
    final book = bookMidStarted300(currentPage: currentPage);
    final cubit =
        ProgressUpdateCubit(repo, book: book, clock: () => anchorToday);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: BlocProvider<ProgressUpdateCubit>.value(
          value: cubit,
          child: BookDetailView(book: book),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets('detail update flow: save shows "▲ N pages today" snackbar',
      (tester) async {
    when(() => repo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(40));

    await pumpDetail(tester);

    await tester.enterText(
      find.byKey(const Key('progress_editor_field')),
      '60',
    );
    await tester.tap(find.byKey(const Key('progress_save')));
    await tester.pump(); // start submit
    await tester.pump(); // settle snackbar

    expect(find.text('▲ 40 pages today'), findsOneWidget);
    verify(() => repo.updateCurrentPage(3, 60, now: anchorToday)).called(1);
  });

  testWidgets('finish transition shows "Marked finished — Undo" snackbar',
      (tester) async {
    when(() => repo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(280));

    await pumpDetail(tester);

    await tester.enterText(
      find.byKey(const Key('progress_editor_field')),
      '300',
    );
    await tester.tap(find.byKey(const Key('progress_save')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('finish_undo')), findsOneWidget);
    expect(find.text('Marked finished'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('delete confirm path: confirming deletes via repo',
      (tester) async {
    when(() => repo.deleteBook(any()))
        .thenAnswer((_) async => const Result.success(null));

    await pumpDetail(tester);

    await tester.tap(find.byKey(const Key('book_delete_action')));
    await tester.pumpAndSettle();

    // Confirm dialog up — tap the destructive Delete action.
    expect(find.text('Delete “The Pragmatic Programmer”?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(() => repo.deleteBook(3)).called(1);
  });

  testWidgets('delete confirm path: cancelling does NOT delete',
      (tester) async {
    await pumpDetail(tester);

    await tester.tap(find.byKey(const Key('book_delete_action')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    verifyNever(() => repo.deleteBook(any()));
  });
}
