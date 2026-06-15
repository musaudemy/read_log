// Quick-actions menu widget specs — test-specs §Task 6 (TC-TILE-MENU-001/002).
//
// Drives the real `showBookQuickActions` flow from a long-press on a
// BookCoverCard. The menu delegates writes to a real BookshelfCubit over a
// MockBookRepository (so the repo calls are verified); destructive actions
// (reset, delete) are gated by confirmDestructive. The reminder action reuses
// ReminderField, which self-provides its BookReminderCubit from get_it — so the
// test registers that factory (mirroring reminder_field_test.dart).
//
// ignore_for_file: require_trailing_commas — `dart format`'s short style repacks
// a few wrapped `expect`/`enterText` calls without the trailing comma the lint
// wants; format owns this file's layout (same waiver as bookshelf_cubit_test).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/di/locator.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/cubit/book_reminder_cubit.dart';
import 'package:read_log/features/books/presentation/cubit/bookshelf_cubit.dart';
import 'package:read_log/features/books/presentation/widgets/book_cover_card.dart';
import 'package:read_log/features/books/presentation/widgets/book_metadata_sheet.dart';
import 'package:read_log/features/books/presentation/widgets/book_quick_actions_sheet.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;
  late MockReminderScheduler scheduler;
  late BookshelfCubit cubit;

  final createdAt = DateTime(2026, 6, 5);

  Book book({
    int id = 7,
    String title = 'The Long Night',
    String author = 'Ada Lovelace',
    int confirmedOffset = 4200,
    int currentPage = 12,
    DateTime? finishedAt,
  }) =>
      Book(
        id: id,
        title: title,
        author: author,
        totalPages: 60,
        startPage: 0,
        currentPage: currentPage,
        createdAt: createdAt,
        finishedAt: finishedAt,
        uuid: 'uuid-$id',
        filePath: 'uuid-$id.fb2',
        fileHash: 'hash-$id',
        totalChars: 90000,
        confirmedOffset: confirmedOffset,
      );

  setUp(() {
    repo = MockBookRepository();
    scheduler = MockReminderScheduler();
    // The cubit subscribes to watchAllBooks on construction.
    when(repo.watchAllBooks).thenAnswer((_) => Stream.value(<Book>[]));
    when(() => repo.deleteBook(any()))
        .thenAnswer((_) async => const Result.success(null));
    when(() => repo.resetReadingProgress(any()))
        .thenAnswer((_) async => const Result.success(null));
    when(() => repo.markFinished(any(), now: any(named: 'now')))
        .thenAnswer((_) async => const Result.success(null));
    when(
      () => repo.updateMetadata(
        any(),
        title: any(named: 'title'),
        author: any(named: 'author'),
        seriesName: any(named: 'seriesName'),
        seriesIndex: any(named: 'seriesIndex'),
      ),
    ).thenAnswer((_) async => const Result.success(null));
    cubit = BookshelfCubit(repo, clock: () => DateTime(2026, 6, 8, 10));

    // ReminderField self-provides its cubit from get_it.
    getIt.registerFactoryParam<BookReminderCubit, Book, void>(
      (b, _) => BookReminderCubit(repo, scheduler, book: b),
    );
  });

  tearDown(() async {
    await cubit.close();
    await getIt.reset();
  });

  /// Pumps a BookCoverCard whose long-press opens the real quick-actions menu.
  Future<void> pumpCardWithMenu(WidgetTester tester, Book b) async {
    await tester.pumpApp(
      Builder(
        builder: (context) => BookCoverCard(
          book: b,
          onLongPress: () => showBookQuickActions(context, b, cubit),
        ),
      ),
    );
  }

  testWidgets('TC-TILE-MENU-001: long-press opens the 5-action quick menu',
      (tester) async {
    await pumpCardWithMenu(tester, book());

    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();

    // All five actions present by key.
    expect(find.byKey(const Key('quick_action_reset')), findsOneWidget);
    expect(find.byKey(const Key('quick_action_finish')), findsOneWidget);
    expect(find.byKey(const Key('quick_action_edit')), findsOneWidget);
    expect(find.byKey(const Key('quick_action_reminder')), findsOneWidget);
    expect(find.byKey(const Key('quick_action_delete')), findsOneWidget);
    // And by label.
    expect(find.text('Reset progress'), findsOneWidget);
    expect(find.text('Mark as finished'), findsOneWidget);
    expect(find.text('Edit details'), findsOneWidget);
    expect(find.text('Set/clear reminder'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets(
      'a finished book hides "Mark as finished" (nothing left to finish)',
      (tester) async {
    await pumpCardWithMenu(tester, book(finishedAt: createdAt));

    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick_action_finish')), findsNothing);
    // The other four remain.
    expect(find.byKey(const Key('quick_action_reset')), findsOneWidget);
    expect(find.byKey(const Key('quick_action_delete')), findsOneWidget);
  });

  testWidgets(
      'TC-TILE-MENU-002a: Delete is gated by confirmDestructive — Cancel is a '
      'no-op, Confirm deletes once', (tester) async {
    await pumpCardWithMenu(tester, book());

    // Open menu → tap Delete → the confirm dialog appears.
    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_delete')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    // Cancel → deleteBook NOT called.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => repo.deleteBook(any()));

    // Re-open → Delete → Confirm → deleteBook(7) called once.
    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    verify(() => repo.deleteBook(7)).called(1);
  });

  testWidgets(
      'TC-TILE-MENU-002b: Reset is gated by confirmDestructive with the '
      'blast-radius copy — Cancel no-op, Confirm resets once', (tester) async {
    await pumpCardWithMenu(tester, book());

    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_reset')));
    await tester.pumpAndSettle();
    // The blast-radius copy interpolates the title.
    expect(find.textContaining('The Long Night'), findsWidgets);
    expect(find.textContaining('start this book from the beginning'),
        findsOneWidget);

    // Cancel → no reset.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => repo.resetReadingProgress(any()));

    // Re-open → Reset → Confirm ('Reset' label) → resetReadingProgress(7) once.
    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();
    verify(() => repo.resetReadingProgress(7)).called(1);
  });

  testWidgets(
      'TC-TILE-MENU-002c: Mark as finished is NOT gated by a destructive '
      'dialog — tapping it calls markFinished once', (tester) async {
    await pumpCardWithMenu(tester, book());

    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_finish')));
    await tester.pumpAndSettle();

    // No blast-radius dialog.
    expect(find.byType(AlertDialog), findsNothing);
    verify(() => repo.markFinished(7, now: DateTime(2026, 6, 8, 10))).called(1);
  });

  testWidgets(
      'TC-EDITMETA-widget: Edit details opens a pre-filled sheet; Save calls '
      'updateMetadata', (tester) async {
    await pumpCardWithMenu(tester, book(title: 'The Long Night'));

    await tester.longPress(find.byType(BookCoverCard));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick_action_edit')));
    await tester.pumpAndSettle();

    // The editable sheet is pre-filled with the current title.
    expect(find.byType(BookMetadataSheet), findsOneWidget);
    final titleField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('edit_meta_title')),
        matching: find.byType(TextField),
      ),
    );
    expect(titleField.controller?.text, 'The Long Night');

    // Edit the title → Save → updateMetadata called with the new title.
    await tester.enterText(
        find.byKey(const Key('edit_meta_title')), 'The Longer Night');
    await tester.pump();
    await tester.tap(find.byKey(const Key('edit_meta_save')));
    await tester.pumpAndSettle();

    verify(
      () => repo.updateMetadata(
        7,
        title: 'The Longer Night',
        author: 'Ada Lovelace',
        seriesName: any(named: 'seriesName'),
        seriesIndex: any(named: 'seriesIndex'),
      ),
    ).called(1);
  });
}
