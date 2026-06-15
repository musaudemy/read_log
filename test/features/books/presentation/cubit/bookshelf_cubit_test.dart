// BookshelfCubit specs — test-specs §2.5.1 (TC-R5-SHELF-001..008).
//
// The 3-shelf library is derived IN THE CUBIT from a SINGLE `watchAllBooks`
// stream (Eng C9 / L11) — never three separate DB watch queries. These specs
// drive a test-owned StreamController as that one stream and assert the split,
// the live shelf transitions, the empty/error states, and that the per-shelf
// `watchActiveBooks`/`watchFinishedBooks` repo methods are NOT used.
//
// ignore_for_file: require_trailing_commas — the bloc_test isA().having() matcher
// chains conflict with this project's short-style `dart format` (it repacks them
// without the trailing comma the lint wants); format owns this file's layout.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/cubit/bookshelf_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;

  setUp(() {
    repo = MockBookRepository();
  });

  // ---- FB2 book shapes for the three shelves --------------------------------
  final createdAt = DateTime(2026, 6, 5);

  Book fb2({
    required int id,
    required String title,
    int confirmedOffset = 0,
    int currentPage = 0,
    DateTime? finishedAt,
  }) =>
      Book(
        id: id,
        title: title,
        author: 'Author $id',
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

  final notStarted = fb2(id: 1, title: 'Not started');
  final reading = fb2(id: 2, title: 'Reading', confirmedOffset: 4200);
  final finished = fb2(
      id: 3, title: 'Finished', confirmedOffset: 90000, finishedAt: createdAt);

  group('BookshelfCubit — 3 shelves from one stream', () {
    blocTest<BookshelfCubit, BookshelfState>(
      'TC-R5-SHELF-001/002/003/004: splits ONE watchAllBooks stream into the '
      'three shelves; per-shelf repo watch methods are NOT used',
      build: () {
        when(repo.watchAllBooks).thenAnswer(
          (_) => Stream.value([notStarted, reading, finished]),
        );
        return BookshelfCubit(repo);
      },
      expect: () => [
        isA<BookshelfLoaded>()
            .having((s) => s.notStarted, 'notStarted', [notStarted]).having(
                (s) => s.reading,
                'reading',
                [reading]).having((s) => s.finished, 'finished', [finished]),
      ],
      verify: (_) {
        // The single-stream contract (C9): the cubit subscribes to
        // watchAllBooks ONLY, never the per-shelf DB queries.
        verify(repo.watchAllBooks).called(1);
        verifyNever(repo.watchActiveBooks);
        verifyNever(repo.watchFinishedBooks);
      },
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'TC-R5-SHELF-005: a book moves Not-started → Reading reactively',
      build: () {
        when(repo.watchAllBooks).thenAnswer(
          (_) => Stream.fromIterable([
            [notStarted],
            // same book, now started (confirmedOffset advanced).
            [notStarted.copyWith(confirmedOffset: 1500)],
          ]),
        );
        return BookshelfCubit(repo);
      },
      expect: () => [
        isA<BookshelfLoaded>().having((s) => s.notStarted.map((b) => b.id),
            'notStarted ids', [1]).having((s) => s.reading, 'reading', isEmpty),
        isA<BookshelfLoaded>()
            .having((s) => s.notStarted, 'notStarted', isEmpty)
            .having((s) => s.reading.map((b) => b.id), 'reading ids', [1]),
      ],
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'TC-R5-SHELF-006: a book moves Reading → Finished reactively',
      build: () {
        when(repo.watchAllBooks).thenAnswer(
          (_) => Stream.fromIterable([
            [reading],
            [reading.copyWith(finishedAt: createdAt)],
          ]),
        );
        return BookshelfCubit(repo);
      },
      expect: () => [
        isA<BookshelfLoaded>().having((s) => s.reading.map((b) => b.id),
            'reading ids', [2]).having((s) => s.finished, 'finished', isEmpty),
        isA<BookshelfLoaded>()
            .having((s) => s.reading, 'reading', isEmpty)
            .having((s) => s.finished.map((b) => b.id), 'finished ids', [2]),
      ],
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'TC-R5-SHELF-007: empty stream → all shelves empty (first-run flag true)',
      build: () {
        when(repo.watchAllBooks)
            .thenAnswer((_) => Stream.value(const <Book>[]));
        return BookshelfCubit(repo);
      },
      expect: () => [
        isA<BookshelfLoaded>()
            .having((s) => s.reading, 'reading', isEmpty)
            .having((s) => s.notStarted, 'notStarted', isEmpty)
            .having((s) => s.finished, 'finished', isEmpty)
            .having((s) => s.isCompletelyEmpty, 'isCompletelyEmpty', isTrue),
      ],
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'TC-R5-SHELF-008: stream error → friendly error state, no crash',
      build: () {
        when(repo.watchAllBooks)
            .thenAnswer((_) => Stream.error(Exception('boom')));
        return BookshelfCubit(repo);
      },
      expect: () => [isA<BookshelfError>()],
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'deleteBook delegates to the repository',
      build: () {
        when(repo.watchAllBooks)
            .thenAnswer((_) => Stream.value(const <Book>[]));
        when(() => repo.deleteBook(any()))
            .thenAnswer((_) async => const Result.success(null));
        return BookshelfCubit(repo);
      },
      act: (cubit) => cubit.deleteBook(7),
      verify: (_) => verify(() => repo.deleteBook(7)).called(1),
    );
  });

  // ---- Quick-action delegations (Task 6 — AC-6A/6B/6C) ----------------------
  group('BookshelfCubit — quick-action delegations', () {
    // A fixed clock so markFinished's `now` is asserted exactly.
    final fixedNow = DateTime(2026, 6, 8, 10);

    blocTest<BookshelfCubit, BookshelfState>(
      'resetProgress delegates to repo.resetReadingProgress',
      build: () {
        when(repo.watchAllBooks)
            .thenAnswer((_) => Stream.value(const <Book>[]));
        when(() => repo.resetReadingProgress(any()))
            .thenAnswer((_) async => const Result.success(null));
        return BookshelfCubit(repo, clock: () => fixedNow);
      },
      act: (cubit) => cubit.resetProgress(7),
      verify: (_) => verify(() => repo.resetReadingProgress(7)).called(1),
    );

    blocTest<BookshelfCubit, BookshelfState>(
      'TC-MARKFIN-CUBIT-001: markFinished delegates with the injected now',
      build: () {
        when(repo.watchAllBooks)
            .thenAnswer((_) => Stream.value(const <Book>[]));
        when(() => repo.markFinished(any(), now: any(named: 'now')))
            .thenAnswer((_) async => const Result.success(null));
        return BookshelfCubit(repo, clock: () => fixedNow);
      },
      act: (cubit) => cubit.markFinished(7),
      verify: (_) =>
          verify(() => repo.markFinished(7, now: fixedNow)).called(1),
    );

    test(
        'TC-EDITMETA-CUBIT-001: updateMetadata delegates the provided fields; '
        'library reflects the edit live via watchAllBooks', () async {
      // A test-owned controller standing in for the reactive DB watch.
      final controller = StreamController<List<Book>>();
      addTearDown(controller.close);
      when(repo.watchAllBooks).thenAnswer((_) => controller.stream);
      when(
        () => repo.updateMetadata(
          any(),
          title: any(named: 'title'),
          author: any(named: 'author'),
          seriesName: any(named: 'seriesName'),
          seriesIndex: any(named: 'seriesIndex'),
        ),
      ).thenAnswer((_) async => const Result.success(null));

      final cubit = BookshelfCubit(repo, clock: () => fixedNow);
      addTearDown(cubit.close);

      // Pre-edit snapshot (book id 2 titled 'Old' on the Reading shelf).
      controller.add([reading.copyWith(title: 'Old')]);
      await pumpEventQueue();
      final pre = cubit.state as BookshelfLoaded;
      expect(pre.reading.single.title, 'Old');

      // Edit → delegates only the provided field.
      await cubit.updateMetadata(7, title: 'New');
      verify(() => repo.updateMetadata(7, title: 'New')).called(1);

      // The reactive re-emit a real DB watch would deliver post-write.
      controller.add([reading.copyWith(title: 'New')]);
      await pumpEventQueue();
      final post = cubit.state as BookshelfLoaded;
      expect(post.reading.single.title, 'New'); // live reflection
    });
  });
}
