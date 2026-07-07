// Books v3 columns + reading-position char offsets (test-specs sp-r1 §2.1.4 /
// TC-R1-COL-* / C4 / L7). Real in-memory Drift — exercises round-trip of the new
// FB2 columns and the device-independent bookmark/confirmed offsets.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';

import '../../helpers/db_harness.dart';

/// Synthetic-page page size used in the offset-independence assertion (ADR-2);
/// the stored offset is a char offset, so a hypothetical pageSize tune must not
/// change it.
const int kPageSize = 2285;

int _pageForOffset(int offset, int pageSize) => offset ~/ pageSize;

void main() {
  late AppDatabase db;

  setUp(() {
    db = newTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  /// Inserts an FB2 book with explicit v3 columns and returns its id.
  Future<int> insertFb2Book({
    String uuid = 'uuid-fb2-1',
    String format = 'fb2',
    String? filePath = 'books/uuid-fb2-1.fb2',
    String? fileHash = 'deadbeef',
    int totalChars = 90000,
    String? seriesName,
    String? seriesIndex,
  }) =>
      db.bookDao.insertBook(
        BooksCompanion.insert(
          title: 'The Metamorphosis',
          author: const Value('Franz Kafka'),
          // totalPages is DERIVED by the importer from totalChars; here we set
          // it consistently (ceil(90000/2285) == 40) to model that contract.
          totalPages: (totalChars / kPageSize).ceil(),
          createdAt: DateTime.utc(2026, 6, 5),
          uuid: Value(uuid),
          format: Value(format),
          filePath: Value(filePath),
          fileHash: Value(fileHash),
          totalChars: Value(totalChars),
          seriesName: Value(seriesName),
          seriesIndex: Value(seriesIndex),
        ),
      );

  test('TC-R1-COL-001 all v3 columns round-trip; totalPages derived from chars',
      () async {
    final id = await insertFb2Book(totalChars: 90000);
    final book = await db.bookDao.getById(id);
    expect(book, isNotNull);
    expect(book!.uuid, 'uuid-fb2-1');
    expect(book.format, 'fb2');
    expect(book.filePath, 'books/uuid-fb2-1.fb2');
    expect(book.fileHash, 'deadbeef');
    expect(book.totalChars, 90000);
    // Derived: ceil(90000 / 2285) == 40.
    expect(book.totalPages, 40);
  });

  test('TC-R1-COL-002 offsets default to 0 on a freshly imported book',
      () async {
    final id = await insertFb2Book();
    final book = await db.bookDao.getById(id);
    expect(book!.bookmarkOffset, 0);
    expect(book.confirmedOffset, 0);
  });

  test('TC-R1-COL-003 bookmark and confirmed offsets persist independently',
      () async {
    final id = await insertFb2Book();
    await db.bookDao.updateById(
      id,
      const BooksCompanion(bookmarkOffset: Value(4200)),
    );
    await db.bookDao.updateById(
      id,
      const BooksCompanion(confirmedOffset: Value(3000)),
    );
    final book = await db.bookDao.getById(id);
    expect(book!.bookmarkOffset, 4200);
    expect(book.confirmedOffset, 3000); // bookmark != confirmed.
  });

  test('TC-R1-COL-004 stored offset is pageSize-independent (survives a tune)',
      () async {
    final id = await insertFb2Book();
    await db.bookDao.updateById(
      id,
      const BooksCompanion(confirmedOffset: Value(3000)),
    );
    final book = await db.bookDao.getById(id);

    // The stored value is a char offset — unchanged regardless of pageSize.
    expect(book!.confirmedOffset, 3000);
    // pageForOffset recomputes; same offset, different page index per pageSize.
    // The 1500 → 2285 tune re-labels offset 3000 from page index 2 to page 1,
    // but the stored offset itself is untouched.
    expect(_pageForOffset(book.confirmedOffset, 1500), 2);
    expect(_pageForOffset(book.confirmedOffset, 2285), 1);
  });

  test('series columns round-trip when present', () async {
    final id = await insertFb2Book(
      seriesName: 'The Trial Cycle',
      seriesIndex: '2.5',
    );
    final book = await db.bookDao.getById(id);
    expect(book!.seriesName, 'The Trial Cycle');
    expect(book.seriesIndex, '2.5');
  });
}
