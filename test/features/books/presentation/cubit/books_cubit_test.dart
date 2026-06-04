// BooksCubit specs — test-specs §5.1 (TC-BLOC-BOOKS-001..006).
//
// Mocks the repository; the two reactive sources (active + finished) are
// test-owned broadcast StreamControllers so we assert live updates and that a
// stream error degrades gracefully (no crash).
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book.dart';
import 'package:read_log/features/books/presentation/cubit/books_cubit.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;
  late StreamController<List<Book>> activeCtrl;
  late StreamController<List<Book>> finishedCtrl;

  setUp(() {
    repo = MockBookRepository();
    activeCtrl = StreamController<List<Book>>.broadcast();
    finishedCtrl = StreamController<List<Book>>.broadcast();
    when(repo.watchActiveBooks).thenAnswer((_) => activeCtrl.stream);
    when(repo.watchFinishedBooks).thenAnswer((_) => finishedCtrl.stream);
  });

  tearDown(() async {
    await activeCtrl.close();
    await finishedCtrl.close();
  });

  BooksCubit build() => BooksCubit(repo);

  group('BooksCubit', () {
    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-001: empty active + finished → Loaded(empty), isEmpty true',
      build: build,
      act: (_) {
        activeCtrl.add(const []);
        finishedCtrl.add(const []);
      },
      expect: () => [
        const BooksLoaded(active: [], finished: []),
      ],
      verify: (cubit) {
        final state = cubit.state as BooksLoaded;
        expect(state.isEmpty, isTrue);
      },
    );

    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-002: active [dune, sapiens] → Loaded(active:[dune,sapiens])',
      build: build,
      act: (_) {
        activeCtrl.add([bookDune(), bookSapiens()]);
        finishedCtrl.add(const []);
      },
      expect: () => [
        BooksLoaded(active: [bookDune(), bookSapiens()], finished: const []),
      ],
    );

    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-003 (live): active push reflects reactively',
      build: build,
      act: (_) async {
        finishedCtrl.add(const []);
        activeCtrl.add([bookDune()]);
        await Future<void>.delayed(Duration.zero);
        activeCtrl.add([bookDune(), bookSapiens()]);
      },
      expect: () => [
        BooksLoaded(active: [bookDune()], finished: const []),
        BooksLoaded(active: [bookDune(), bookSapiens()], finished: const []),
      ],
    );

    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-004: active [dune] + finished [animalFarm] → sectioned',
      build: build,
      act: (_) {
        activeCtrl.add([bookDune()]);
        finishedCtrl.add([bookAnimalFarm()]);
      },
      expect: () => [
        BooksLoaded(active: [bookDune()], finished: [bookAnimalFarm()]),
      ],
    );

    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-005: a stream error degrades to BooksError (no crash)',
      build: build,
      act: (_) {
        finishedCtrl.add(const []);
        activeCtrl.addError(Exception('boom'));
      },
      expect: () => [
        isA<BooksError>(),
      ],
    );

    blocTest<BooksCubit, BooksState>(
      'TC-BLOC-BOOKS-006: deleteBook delegates to repo (list updates via stream)',
      build: build,
      setUp: () {
        when(() => repo.deleteBook(any()))
            .thenAnswer((_) async => const Result.success(null));
      },
      act: (cubit) async {
        activeCtrl.add([bookDune()]);
        finishedCtrl.add(const []);
        await cubit.deleteBook(1);
      },
      verify: (_) {
        verify(() => repo.deleteBook(1)).called(1);
      },
    );
  });
}
