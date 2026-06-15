// BookRepositoryImpl.updateMetadata specs — test-specs §Task 6
// (TC-EDITMETA-001/002/003). Real in-memory Drift. The contract (AC-6C): one
// transaction, book-existence guard, update ONLY the provided fields (omitted/
// null ⇒ leave as-is), never touch non-metadata (progress/file/offset) fields.
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/notifications/reminder_scheduler.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/books/data/book_repository_impl.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late ReadingEntryDao entryDao;
  late BookRepositoryImpl repo;

  setUp(() {
    db = newTestDatabase();
    bookDao = db.bookDao;
    entryDao = db.readingEntryDao;
    repo = BookRepositoryImpl(
      db,
      bookDao,
      entryDao,
      const NoopReminderScheduler(),
      tempBookFileStore(),
    );
  });

  tearDown(() async => db.close());

  /// Seeds an FB2 book with known metadata + non-metadata state to prove only
  /// the metadata changes.
  Future<int> seedBook({
    String title = 'The Long Night',
    String author = 'Ada Lovelace',
    String? seriesName,
    String? seriesIndex,
  }) =>
      bookDao.insertBook(
        BooksCompanion.insert(
          title: title,
          author: Value(author),
          totalPages: 60,
          startPage: const Value(0),
          currentPage: const Value(12),
          createdAt: DateTime(2026, 6, 1),
          finishedAt: Value(DateTime(2026, 6, 4)),
          uuid: const Value('uuid-1'),
          format: const Value('fb2'),
          filePath: const Value('uuid-1.fb2'),
          fileHash: const Value('hash-1'),
          totalChars: const Value(90000),
          seriesName: Value(seriesName),
          seriesIndex: Value(seriesIndex),
          confirmedOffset: const Value(18000),
          bookmarkOffset: const Value(18000),
        ),
      );

  test('TC-EDITMETA-001: updates title/author/series; leaves the rest intact',
      () async {
    final id = await seedBook();

    final result = await repo.updateMetadata(
      id,
      title: 'The Longer Night',
      author: 'Ada Lovelace',
      seriesName: 'Night Trilogy',
      seriesIndex: '1',
    );
    expect(result.isSuccess, isTrue, reason: result.failureOrNull?.message);

    final book = await bookDao.getById(id);
    expect(book!.title, 'The Longer Night');
    expect(book.seriesName, 'Night Trilogy');
    expect(book.seriesIndex, '1');
    // Non-metadata fields untouched.
    expect(book.currentPage, 12);
    expect(book.finishedAt, DateTime(2026, 6, 4));
    expect(book.confirmedOffset, 18000);
    expect(book.bookmarkOffset, 18000);
    expect(book.filePath, 'uuid-1.fb2');
    expect(book.fileHash, 'hash-1');
    expect(book.totalChars, 90000);
  });

  test('TC-EDITMETA-002: a partial update (only title) leaves the rest intact',
      () async {
    final id =
        await seedBook(author: 'Ada Lovelace', seriesName: 'Night Trilogy');

    final result = await repo.updateMetadata(id, title: 'New Title');
    expect(result.isSuccess, isTrue);

    final book = await bookDao.getById(id);
    // Omitted args mean "leave as-is" (the pinned contract).
    expect(book!.title, 'New Title');
    expect(book.author, 'Ada Lovelace');
    expect(book.seriesName, 'Night Trilogy');
  });

  test('TC-EDITMETA-003: updating a missing book → typed failure, no crash',
      () async {
    final result = await repo.updateMetadata(99999, title: 'x');
    expect(result.isFailure, isTrue);
    expect(result.failureOrNull, isA<DatabaseFailure>());
  });
}
