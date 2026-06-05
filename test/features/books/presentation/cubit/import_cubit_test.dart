// ImportCubit specs — test-specs §2.5.2 (TC-R5-IMP-001..005).
//
// The FB2 import funnel: pick → previewImport → (duplicate | prompt-missing |
// commit) with a FAKE picker seam (no platform channel) and a mock repository.
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/import_preview.dart';
import 'package:read_log/features/books/presentation/cubit/import_cubit.dart';

import '../../../../helpers/mocks.dart';

void main() {
  setUpAll(() {
    registerCommonFallbacks();
    registerFallbackValue(
      const BookMetadata(title: 't', author: 'a'),
    );
  });

  late MockBookRepository repo;

  setUp(() {
    repo = MockBookRepository();
  });

  ImportPreview preview({
    String? title = 'The Metamorphosis',
    String? author = 'Franz Kafka',
    Set<Fb2MissingField> missing = const {},
    int? duplicateBookId,
  }) =>
      ImportPreview(
        pickedPath: '/tmp/book.fb2',
        metadata: Fb2Metadata(
          title: title,
          author: author,
          missingFields: missing,
        ),
        totalChars: 90000,
        hash: 'sha-1',
        duplicateBookId: duplicateBookId,
      );

  // A picker seam that returns [path] (or null ≡ cancelled).
  ImportCubit cubitWith({String? pickPath = '/tmp/book.fb2'}) =>
      ImportCubit(repo, pick: () async => pickPath);

  group('ImportCubit', () {
    blocTest<ImportCubit, ImportState>(
      'TC-R5-IMP-001: happy import (no missing fields) → InProgress, Done',
      build: () {
        when(() => repo.previewImport(any()))
            .thenAnswer((_) async => Result.success(preview()));
        when(
          () => repo.commitImport(
            pickedPath: any(named: 'pickedPath'),
            resolved: any(named: 'resolved'),
            totalChars: any(named: 'totalChars'),
            hash: any(named: 'hash'),
          ),
        ).thenAnswer((_) async => const Result.success(42));
        return cubitWith();
      },
      act: (cubit) => cubit.pickAndImport(),
      expect: () => [
        isA<ImportInProgress>(),
        isA<ImportDone>().having((s) => s.bookId, 'bookId', 42),
      ],
      verify: (_) => verify(
        () => repo.commitImport(
          pickedPath: '/tmp/book.fb2',
          resolved: any(named: 'resolved'),
          totalChars: 90000,
          hash: 'sha-1',
        ),
      ).called(1),
    );

    blocTest<ImportCubit, ImportState>(
      'TC-R5-IMP-002: missing title → PromptMissing({title}); submit commits '
      'the supplied title (author already present, not re-prompted)',
      build: () {
        when(() => repo.previewImport(any())).thenAnswer(
          (_) async => Result.success(
            preview(title: null, missing: const {Fb2MissingField.title}),
          ),
        );
        when(
          () => repo.commitImport(
            pickedPath: any(named: 'pickedPath'),
            resolved: any(named: 'resolved'),
            totalChars: any(named: 'totalChars'),
            hash: any(named: 'hash'),
          ),
        ).thenAnswer((_) async => const Result.success(7));
        return cubitWith();
      },
      act: (cubit) async {
        await cubit.pickAndImport();
        await cubit.submitMetadata(title: 'Filled In');
      },
      expect: () => [
        isA<ImportInProgress>(),
        isA<ImportPromptMissing>()
            .having((s) => s.missing, 'missing', {Fb2MissingField.title}),
        isA<ImportInProgress>(),
        isA<ImportDone>().having((s) => s.bookId, 'bookId', 7),
      ],
      verify: (_) {
        final captured = verify(
          () => repo.commitImport(
            pickedPath: any(named: 'pickedPath'),
            resolved: captureAny(named: 'resolved'),
            totalChars: any(named: 'totalChars'),
            hash: any(named: 'hash'),
          ),
        ).captured.single as BookMetadata;
        expect(captured.title, 'Filled In', reason: 'the supplied title');
        expect(captured.author, 'Franz Kafka', reason: 'the present author');
      },
    );

    blocTest<ImportCubit, ImportState>(
      'TC-R5-IMP-003: duplicate (same hash) → friendly ImportDuplicate, no commit',
      build: () {
        when(() => repo.previewImport(any())).thenAnswer(
          (_) async => Result.success(preview(duplicateBookId: 99)),
        );
        return cubitWith();
      },
      act: (cubit) => cubit.pickAndImport(),
      expect: () => [
        isA<ImportInProgress>(),
        isA<ImportDuplicate>()
            .having((s) => s.duplicateBookId, 'duplicateBookId', 99),
      ],
      verify: (_) => verifyNever(
        () => repo.commitImport(
          pickedPath: any(named: 'pickedPath'),
          resolved: any(named: 'resolved'),
          totalChars: any(named: 'totalChars'),
          hash: any(named: 'hash'),
        ),
      ),
    );

    blocTest<ImportCubit, ImportState>(
      'TC-R5-IMP-004: parse failure → friendly ImportFailed, library unchanged',
      build: () {
        when(() => repo.previewImport(any())).thenAnswer(
          (_) async => const Result.failure(
            ImportFailure("Couldn't read that file. Is it a valid .fb2?"),
          ),
        );
        return cubitWith();
      },
      act: (cubit) => cubit.pickAndImport(),
      expect: () => [
        isA<ImportInProgress>(),
        isA<ImportFailed>().having(
          (s) => s.message,
          'message',
          contains('valid .fb2'),
        ),
      ],
    );

    blocTest<ImportCubit, ImportState>(
      'TC-R5-IMP-005: cancel pick → no-op back to idle, no error',
      build: () => cubitWith(pickPath: null),
      act: (cubit) => cubit.pickAndImport(),
      expect: () => [isA<ImportIdle>()],
      verify: (_) => verifyNever(() => repo.previewImport(any())),
    );
  });
}
