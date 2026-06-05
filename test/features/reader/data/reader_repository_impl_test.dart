// ReaderRepositoryImpl specs (sp-r6) over a REAL in-memory DB + a real temp
// file store: book→ReaderBook mapping, the bookmark write (does NOT touch
// confirmed progress — the r6/r7 boundary), and the typed missing-file mapping.
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/utils/failures.dart';
import 'package:read_log/features/books/data/book_file_store.dart';
import 'package:read_log/features/reader/data/reader_repository_impl.dart';

import '../../../helpers/db_harness.dart';

void main() {
  late AppDatabase db;
  late BookDao bookDao;
  late BookFileStore fileStore;
  late ReaderRepositoryImpl repo;
  late Directory tempDir;

  setUp(() {
    db = newTestDatabase();
    bookDao = BookDao(db);
    tempDir = Directory.systemTemp.createTempSync('readlog_reader_');
    fileStore = BookFileStore(
      booksDir: Directory('${tempDir.path}/books'),
      newId: () => 'fixed-id',
    );
    repo = ReaderRepositoryImpl(bookDao, fileStore);
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<int> seedFb2Book({String? relPath, int totalChars = 3000}) =>
      bookDao.insertBook(
        BooksCompanion.insert(
          title: 'War and Peace',
          author: const Value('Leo Tolstoy'),
          totalPages: 2,
          createdAt: DateTime(2026, 6, 1),
          filePath: Value(relPath),
          totalChars: Value(totalChars),
          bookmarkOffset: const Value(1500),
        ),
      );

  test('getReaderBook maps the row (incl. bookmark) to ReaderBook', () async {
    final id = await seedFb2Book(relPath: 'war.fb2');
    final book = await repo.getReaderBook(id);
    expect(book, isNotNull);
    expect(book!.title, 'War and Peace');
    expect(book.author, 'Leo Tolstoy');
    expect(book.filePath, 'war.fb2');
    expect(book.totalChars, 3000);
    expect(book.bookmarkOffset, 1500);
  });

  test('getReaderBook returns null for a missing id', () async {
    expect(await repo.getReaderBook(999), isNull);
  });

  test('readBookBytes returns the stored bytes', () async {
    final stored = await fileStore.store(const [1, 2, 3, 4]);
    final id = await seedFb2Book(relPath: stored.relPath);
    final book = await repo.getReaderBook(id);
    final bytes = await repo.readBookBytes(book!);
    expect(bytes, [1, 2, 3, 4]);
  });

  test('readBookBytes on a legacy (null path) book → missing-file failure',
      () async {
    final id = await seedFb2Book(relPath: null);
    final book = await repo.getReaderBook(id);
    expect(
      () => repo.readBookBytes(book!),
      throwsA(isA<BookFileMissingFailure>()),
    );
  });

  test('readBookBytes on a deleted-out-of-band file → missing-file failure',
      () async {
    final id = await seedFb2Book(relPath: 'gone.fb2');
    final book = await repo.getReaderBook(id);
    expect(
      () => repo.readBookBytes(book!),
      throwsA(isA<BookFileMissingFailure>()),
    );
  });

  test(
      'saveBookmark writes bookmarkOffset WITHOUT touching confirmedOffset '
      '(the r6/r7 boundary)', () async {
    final id = await seedFb2Book(relPath: 'war.fb2');
    await repo.saveBookmark(id, 4200);
    final row = await bookDao.getById(id);
    expect(row!.bookmarkOffset, 4200);
    expect(row.confirmedOffset, 0, reason: 'confirmed progress is r7-owned');
    expect(row.currentPage, 0, reason: 'commit is r7-owned, not bookmark');
  });
}
