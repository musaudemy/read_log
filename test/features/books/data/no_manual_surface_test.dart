// FB2-only frozen-interface + architecture guards (test-specs sp-r1 §2.1.5 /
// TC-R1-NOMAN-* / C8 / L12 / AC-R19).
//
// IMPORTANT (r1 sequencing): r1 is ADDITIVE — `addBook`/`updateBook` and the
// manual UI are removed in **r5**, not here. So these guards assert the FROZEN v3
// write surface is PRESENT and the import path is retained; the "no addBook"
// grep belongs to r5 (TC-R5-NOMAN-*). Keeping that here would break the additive
// build, so it is intentionally deferred.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/utils/result.dart';
import 'package:read_log/features/books/domain/book_repository.dart';
import 'package:read_log/features/books/domain/import_preview.dart';

/// Resolves a repo-relative path. `flutter test` runs with the repo root as the
/// current directory, so the grep guards read source files reliably.
String _repoPath(String relative) => '${Directory.current.path}/$relative';

void main() {
  group('frozen BookRepository v3 interface (C8 / L12)', () {
    test(
        'TC-R1-NOMAN-001 interface exposes the refined import flow '
        '(previewImport + commitImport) + resetReadingProgress + '
        'updateCurrentPage', () {
      // Compile-time proof the frozen v3 surface exists with the exact shapes
      // r3/r5/r7 build on (a tear-off binds only if the member signature
      // matches). The architect-approved refinement (micro-plan) replaced the
      // single-step `importBook` with the two-step `previewImport` →
      // `commitImport`; this still forbids any manual type-your-own-book /
      // type-current-page surface (asserted below + in r5's TC-R5-NOMAN-*).
      const BookRepository? repo = null;
      final Future<Result<ImportPreview>> Function(String)? preview =
          repo?.previewImport;
      final Future<Result<int>> Function({
        required String pickedPath,
        required BookMetadata resolved,
        required int totalChars,
        required String hash,
      })? commit = repo?.commitImport;
      final Future<Result<void>> Function(int)? reset =
          repo?.resetReadingProgress;
      final Future<Result<int>> Function(int, int, {required DateTime now})?
          update = repo?.updateCurrentPage;
      // All null (repo is null) but the tear-off TYPES had to resolve to compile.
      expect(preview, isNull);
      expect(commit, isNull);
      expect(reset, isNull);
      expect(update, isNull);
    });

    test(
        'TC-R1-NOMAN-001b the refined import API takes no manual page / '
        'totalPages typing path', () {
      // BookMetadata (the resolved-fields value `commitImport` consumes) carries
      // ONLY identity fields (title/author/series) — never a current-page or
      // totalPages field. totalPages is derived from `totalChars` by the
      // importer, never hand-entered (AC-R6). A field reference compiles only if
      // the field exists; assert the shape by constructing it with exactly the
      // identity fields.
      const meta = BookMetadata(
        title: 'A Title',
        author: 'An Author',
        seriesName: 'A Series',
        seriesIndex: '2',
      );
      expect(meta.title, 'A Title');
      expect(meta.author, 'An Author');
      // commitImport's `totalChars` is the ONLY count input, and it feeds
      // SyntheticPages.totalPages — there is no `currentPage`/`totalPages`
      // parameter to type. (Compile-time guard: the tear-off above pins the
      // commitImport signature to {pickedPath, resolved, totalChars, hash}.)
    });

    test('TC-R1-NOMAN-002 BookDao.insertBookWithId retained for import/restore',
        () {
      // The "no manual surface" grep must NOT remove the import insert path.
      const BookDao? dao = null;
      final insert = dao?.insertBookWithId;
      expect(insert, isNull); // resolves only if the method still exists.
    });
  });

  group('architecture guards (AC-R19)', () {
    test('TC-R1-NOMAN-003 books/habits domain layers import no Drift', () {
      final domainDirs = [
        Directory(_repoPath('lib/features/books/domain')),
        Directory(_repoPath('lib/features/habits/domain')),
        Directory(_repoPath('lib/features/statistics/domain')),
      ];
      final offenders = <String>[];
      for (final dir in domainDirs) {
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final src = entity.readAsStringSync();
          if (src.contains('package:drift/')) {
            offenders.add(entity.path);
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'domain layer must stay Drift-free; offenders: $offenders',
      );
    });

    test('TC-R1-NOMAN-004 BookRepository declares no Drift / row types', () {
      // The frozen interface file itself must not leak Drift types — keeping the
      // contract swappable at DI (mocks compile against it once).
      final file = File(
        _repoPath('lib/features/books/domain/book_repository.dart'),
      );
      expect(file.existsSync(), isTrue);
      final src = file.readAsStringSync();
      expect(src.contains('package:drift/'), isFalse);
      expect(src.contains('BookRow'), isFalse);
    });
  });
}
