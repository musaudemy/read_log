// ProgressUpdateCubit specs — test-specs §5.3 (TC-BLOC-UPD-001..007).
//
// The cubit validates via the shared isValidPage (inline error, NO silent
// clamp), calls repo.updateCurrentPage(id, page, now: clock()), and emits
// pagesReadToday + a finish transition. The critical finish→undo→un-finish
// flow is covered here at the cubit boundary.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/presentation/cubit/progress_update_cubit.dart';

import '../../../../fixtures/books.dart';
import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(registerCommonFallbacks);

  late MockBookRepository repo;
  DateTime clock() => anchorToday;

  setUp(() {
    repo = MockBookRepository();
  });

  // book: start 20, total 300, currentPage 20 (TC-BLOC-UPD-* book).
  ProgressUpdateCubit build({int currentPage = 20}) => ProgressUpdateCubit(
        repo,
        book: bookMidStarted300(currentPage: currentPage),
        clock: clock,
      );

  void stubUpdate(int delta) {
    when(() => repo.updateCurrentPage(any(), any(), now: any(named: 'now')))
        .thenAnswer((_) async => Result.success(delta));
  }

  group('ProgressUpdateCubit — set page', () {
    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-001 (up): setPage(60) → Submitting, Success(40); repo(id,60,clock)',
      build: build,
      setUp: () => stubUpdate(40),
      act: (cubit) => cubit.setPage(60),
      expect: () => [
        const ProgressUpdateSubmitting(),
        const ProgressUpdateSuccess(
          pagesReadToday: 40,
          justFinished: false,
          previousPage: 20,
        ),
      ],
      verify: (_) {
        verify(() => repo.updateCurrentPage(3, 60, now: anchorToday)).called(1);
      },
    );

    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-002 (correction): setPage(55) → Success(35), never negative',
      build: () => build(currentPage: 60),
      setUp: () => stubUpdate(35),
      act: (cubit) => cubit.setPage(55),
      expect: () => [
        const ProgressUpdateSubmitting(),
        const ProgressUpdateSuccess(
          pagesReadToday: 35,
          justFinished: false,
          previousPage: 60,
        ),
      ],
    );

    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-007 (+1 quick): incrementPage() → setPage(currentPage+1)',
      build: () => build(currentPage: 60),
      setUp: () => stubUpdate(1),
      act: (cubit) => cubit.incrementPage(),
      expect: () => [
        const ProgressUpdateSubmitting(),
        const ProgressUpdateSuccess(
          pagesReadToday: 1,
          justFinished: false,
          previousPage: 60,
        ),
      ],
      verify: (_) {
        verify(() => repo.updateCurrentPage(3, 61, now: anchorToday)).called(1);
      },
    );
  });

  group('ProgressUpdateCubit — validation (no silent clamp)', () {
    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-004: setPage(301) > total 300 → ValidationError, repo NOT called',
      build: build,
      act: (cubit) => cubit.setPage(301),
      expect: () => [isA<ProgressUpdateValidationError>()],
      verify: (_) {
        verifyNever(
          () => repo.updateCurrentPage(any(), any(), now: any(named: 'now')),
        );
      },
    );

    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-005: setPage(19) < start 20 → ValidationError, repo NOT called',
      build: build,
      act: (cubit) => cubit.setPage(19),
      expect: () => [isA<ProgressUpdateValidationError>()],
      verify: (_) {
        verifyNever(
          () => repo.updateCurrentPage(any(), any(), now: any(named: 'now')),
        );
      },
    );
  });

  group('ProgressUpdateCubit — repo failure', () {
    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-006: repo failure → Failure state, no crash',
      build: build,
      setUp: () {
        when(() => repo.updateCurrentPage(any(), any(), now: any(named: 'now')))
            .thenAnswer(
          (_) async => const Result.failure(DatabaseFailure('disk full')),
        );
      },
      act: (cubit) => cubit.setPage(60),
      expect: () => [
        const ProgressUpdateSubmitting(),
        isA<ProgressUpdateFailure>(),
      ],
    );
  });

  group('ProgressUpdateCubit — finish + undo (CRITICAL)', () {
    blocTest<ProgressUpdateCubit, ProgressUpdateState>(
      'TC-BLOC-UPD-003: setPage(300) marks finished → Success(justFinished:true)',
      build: build,
      setUp: () => stubUpdate(280),
      act: (cubit) => cubit.setPage(300),
      expect: () => [
        const ProgressUpdateSubmitting(),
        const ProgressUpdateSuccess(
          pagesReadToday: 280,
          justFinished: true,
          previousPage: 20,
        ),
      ],
    );

    test(
        'TC-BLOC-UPD-003 (finish → undo → un-finish): undo() re-sets the '
        'pre-finish page, calling repo with the previous page', () async {
      // Reaching total (300) finishes; undo() reverses to the prior page (20),
      // which the repo clears finishedAt for (un-finish). Asserts the cubit
      // drives the un-finish write with the correct page.
      final cubit = build(); // currentPage 20, total 300
      stubUpdate(280);

      await cubit.setPage(300);
      final finished = cubit.state as ProgressUpdateSuccess;
      expect(finished.justFinished, isTrue);
      expect(finished.previousPage, 20);

      // Undo: should call updateCurrentPage back to the previous page (20).
      stubUpdate(0); // 20 == startPage ⇒ 0 pages today, finishedAt cleared
      await cubit.undo();

      // The undo write targets the previous page; not a finish transition.
      verify(() => repo.updateCurrentPage(3, 20, now: anchorToday)).called(1);
      final after = cubit.state as ProgressUpdateSuccess;
      expect(after.justFinished, isFalse);
    });
  });
}
