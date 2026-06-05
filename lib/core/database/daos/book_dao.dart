import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'book_dao.g.dart';

/// Data-access object for the [Books] table.
///
/// Holds only persistence concerns — CRUD + the reactive watch streams that
/// drive the UI. All business rules (baseline/delta math, the `finishedAt`
/// set/clear, the `currentPage` invariant) live in `BookRepositoryImpl`, which
/// composes this DAO inside a transaction.
@DriftAccessor(tables: [Books])
class BookDao extends DatabaseAccessor<AppDatabase> with _$BookDaoMixin {
  BookDao(super.db);

  /// Reactive stream of **active** (unfinished) books, newest first.
  Stream<List<BookRow>> watchActiveBooks() => (select(books)
        ..where((b) => b.finishedAt.isNull())
        ..orderBy([(b) => OrderingTerm.desc(b.createdAt)]))
      .watch();

  /// Reactive stream of **finished** books, most recently finished first.
  Stream<List<BookRow>> watchFinishedBooks() => (select(books)
        ..where((b) => b.finishedAt.isNotNull())
        ..orderBy([(b) => OrderingTerm.desc(b.finishedAt)]))
      .watch();

  /// Reactive stream of every book (active + finished), newest first.
  Stream<List<BookRow>> watchAllBooks() =>
      (select(books)..orderBy([(b) => OrderingTerm.desc(b.createdAt)])).watch();

  /// Reactive stream of a single book, or `null` if it no longer exists.
  Stream<BookRow?> watchById(int id) =>
      (select(books)..where((b) => b.id.equals(id))).watchSingleOrNull();

  /// One-shot read of a book by id, or `null`.
  Future<BookRow?> getById(int id) =>
      (select(books)..where((b) => b.id.equals(id))).getSingleOrNull();

  /// One-shot read of the first book whose `fileHash` matches [hash], or `null`.
  /// Backs the import dedupe-by-content-hash check (AC-R3): a re-import of the
  /// same bytes is detected **before** any file copy or row insert (sp-r3).
  Future<BookRow?> findByFileHash(String hash) =>
      (select(books)..where((b) => b.fileHash.equals(hash))).getSingleOrNull();

  /// One-shot read of every book row, ordered by id ascending. Used by the
  /// backup export to serialize all books (SP-10 / AC-19).
  Future<List<BookRow>> getAllBooks() =>
      (select(books)..orderBy([(b) => OrderingTerm.asc(b.id)])).get();

  /// Deletes every book row. Used by the transactional replace-import to wipe
  /// before reinserting (SP-10 / AC-5); entries cascade-delete with the books.
  Future<int> deleteAllBooks() => delete(books).go();

  /// Inserts a new book; returns the assigned id.
  Future<int> insertBook(BooksCompanion book) => into(books).insert(book);

  /// Inserts a book row preserving its explicit primary key. Used by the
  /// backup import so reading entries' `bookId` FKs still resolve after a
  /// replace (SP-10). The companion must carry an explicit `id`.
  Future<void> insertBookWithId(BooksCompanion book) =>
      into(books).insert(book);

  /// Updates an existing book row (matched by primary key). Returns `true` if a
  /// row was affected.
  Future<bool> updateBook(BookRow book) => update(books).replace(book);

  /// Applies a partial update to the book with [id]. Returns the number of rows
  /// affected (used by the transactional write path to set
  /// `currentPage`/`finishedAt`).
  Future<int> updateById(int id, BooksCompanion changes) =>
      (update(books)..where((b) => b.id.equals(id))).write(changes);

  /// Deletes the book with [id]; its entries cascade-delete. Returns the number
  /// of rows removed.
  Future<int> deleteBook(int id) =>
      (delete(books)..where((b) => b.id.equals(id))).go();
}
