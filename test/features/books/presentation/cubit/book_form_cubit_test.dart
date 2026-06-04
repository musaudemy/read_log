// BookFormCubit specs — test-specs §5.2 (TC-BLOC-FORM-001..012).
//
// Validation (title required, total>0, start∈[0,total] via shared isValidPage)
// is asserted to surface as field errors WITHOUT calling the repo; valid
// submits call addBook/updateBook and reflect the Result on the state.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/presentation/cubit/book_form_cubit.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;
  DateTime clock() => anchorToday;

  setUp(() {
    repo = MockBookRepository();
  });

  // Seeds the cubit's fields, then submits — the path the form UI drives.
  void fill(
    BookFormCubit cubit, {
    String title = 'Dune',
    String author = '',
    String total = '412',
    String start = '0',
  }) {
    cubit
      ..titleChanged(title)
      ..authorChanged(author)
      ..totalPagesChanged(total)
      ..startPageChanged(start);
  }

  group('BookFormCubit — add (valid)', () {
    blocTest<BookFormCubit, BookFormState>(
      'TC-BLOC-FORM-001: valid add → repo.addBook called, success state',
      build: () => BookFormCubit(repo, clock: clock),
      setUp: () {
        when(
          () => repo.addBook(
            title: any(named: 'title'),
            author: any(named: 'author'),
            totalPages: any(named: 'totalPages'),
            startPage: any(named: 'startPage'),
            now: any(named: 'now'),
          ),
        ).thenAnswer((_) async => const Result.success(7));
      },
      act: (cubit) async {
        fill(cubit);
        await cubit.submit();
      },
      verify: (cubit) {
        expect(cubit.state.isSuccess, isTrue);
        verify(
          () => repo.addBook(
            title: 'Dune',
            author: '',
            totalPages: 412,
            startPage: 0,
            now: anchorToday,
          ),
        ).called(1);
      },
    );

    blocTest<BookFormCubit, BookFormState>(
      'TC-BLOC-FORM-007: start == total is valid → insert called',
      build: () => BookFormCubit(repo, clock: clock),
      setUp: () {
        when(
          () => repo.addBook(
            title: any(named: 'title'),
            author: any(named: 'author'),
            totalPages: any(named: 'totalPages'),
            startPage: any(named: 'startPage'),
            now: any(named: 'now'),
          ),
        ).thenAnswer((_) async => const Result.success(1));
      },
      act: (cubit) async {
        fill(cubit, total: '300', start: '300');
        await cubit.submit();
      },
      verify: (cubit) {
        expect(cubit.state.isSuccess, isTrue);
        verify(
          () => repo.addBook(
            title: any(named: 'title'),
            author: any(named: 'author'),
            totalPages: 300,
            startPage: 300,
            now: any(named: 'now'),
          ),
        ).called(1);
      },
    );
  });

  group('BookFormCubit — validation (no insert)', () {
    test('TC-BLOC-FORM-002: empty title → ValidationFailure(title), no insert',
        () async {
      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit, title: '');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<ValidationFailure>());
      expect(cubit.state.titleError, isNotNull);
      expect(cubit.state.status, FormSubmitStatus.failure);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    test('TC-BLOC-FORM-003: total = 0 → invalid, no insert', () async {
      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit, total: '0');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.totalPagesError, isNotNull);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    test('TC-BLOC-FORM-004: total = -5 → invalid, no insert', () async {
      final cubit = BookFormCubit(repo, clock: clock);
      // The digits-only field never yields a negative, but the cubit must still
      // reject a parsed negative defensively.
      fill(cubit, total: '-5');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.totalPagesError, isNotNull);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    test('TC-BLOC-FORM-005: start = 301 > total 300 → invalid (isValidPage)',
        () async {
      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit, total: '300', start: '301');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.startPageError, isNotNull);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    test('TC-BLOC-FORM-006: start = -1 → invalid, no insert', () async {
      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit, total: '300', start: '-1');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.startPageError, isNotNull);
      verifyNever(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      );
    });

    test('TC-BLOC-FORM-008: field-level error attaches only to total',
        () async {
      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit, title: 'Dune', total: '0', start: '0');
      await cubit.submit();

      expect(cubit.state.titleError, isNull);
      expect(cubit.state.startPageError, isNull);
      expect(cubit.state.totalPagesError, isNotNull);
    });
  });

  group('BookFormCubit — edit', () {
    test('TC-BLOC-FORM-010: edit → repo.updateBook with merged book, success',
        () async {
      final existing = bookMidStarted300(id: 9, currentPage: 60);
      when(() => repo.updateBook(any()))
          .thenAnswer((_) async => const Result.success(null));

      final cubit = BookFormCubit(repo, editing: existing, clock: clock);
      cubit.titleChanged('The Pragmatic Programmer (2e)');
      final result = await cubit.submit();

      expect(result.isSuccess, isTrue);
      expect(cubit.state.isSuccess, isTrue);
      final captured =
          verify(() => repo.updateBook(captureAny())).captured.single;
      expect(captured.id, 9);
      expect(captured.title, 'The Pragmatic Programmer (2e)');
      // Unchanged fields preserved (currentPage not touched by the form).
      expect(captured.currentPage, 60);
      expect(captured.totalPages, 300);
      expect(captured.startPage, 20);
    });

    test('TC-BLOC-FORM-011: invalid edit → no updateBook', () async {
      final existing = bookMidStarted300(id: 9);
      final cubit = BookFormCubit(repo, editing: existing, clock: clock);
      cubit.titleChanged('');
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(cubit.state.titleError, isNotNull);
      verifyNever(() => repo.updateBook(any()));
    });
  });

  group('BookFormCubit — repo failure', () {
    test('TC-BLOC-FORM-012: repo failure → failure state, no crash', () async {
      when(
        () => repo.addBook(
          title: any(named: 'title'),
          author: any(named: 'author'),
          totalPages: any(named: 'totalPages'),
          startPage: any(named: 'startPage'),
          now: any(named: 'now'),
        ),
      ).thenAnswer(
        (_) async => const Result.failure(DatabaseFailure('disk full')),
      );

      final cubit = BookFormCubit(repo, clock: clock);
      fill(cubit);
      final result = await cubit.submit();

      expect(result.isFailure, isTrue);
      expect(result.failureOrNull, isA<DatabaseFailure>());
      expect(cubit.state.status, FormSubmitStatus.failure);
      expect(cubit.state.failure, isA<DatabaseFailure>());
    });
  });
}
