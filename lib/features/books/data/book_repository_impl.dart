import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/book_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/notifications/reminder_scheduler.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/date_x.dart';
import '../../../core/utils/failures.dart';
import '../../../core/utils/result.dart';
import '../domain/book.dart';
import '../domain/book_reading_entry.dart';
import '../domain/book_repository.dart';

/// Drift-backed [BookRepository].
///
/// Owns the **write side of the core algorithm**: [updateCurrentPage] runs the
/// baseline lookup, delta computation, entry upsert and book update inside a
/// single [AppDatabase.transaction] so the two tables can never desync, even if
/// the app is killed mid-write (AC-17 / F1). Pure math is delegated to
/// `ProgressEngine` (single source of truth — AC-NF5).
class BookRepositoryImpl implements BookRepository {
  BookRepositoryImpl(
    this._db,
    this._bookDao,
    this._entryDao,
    this._reminderScheduler,
  );

  final AppDatabase _db;
  final BookDao _bookDao;
  final ReadingEntryDao _entryDao;

  /// The reminder seam (SP-H4): deleting a book cancels its OS reminder so a
  /// stale notification can never deep-link to a removed book (R-4).
  final ReminderScheduler _reminderScheduler;

  // ---- Reads (reactive) -----------------------------------------------------

  @override
  Stream<List<Book>> watchActiveBooks() =>
      _bookDao.watchActiveBooks().map((rows) => rows.map(_toDomain).toList());

  @override
  Stream<List<Book>> watchFinishedBooks() =>
      _bookDao.watchFinishedBooks().map((rows) => rows.map(_toDomain).toList());

  @override
  Stream<Book?> watchBook(int id) =>
      _bookDao.watchById(id).map((row) => row == null ? null : _toDomain(row));

  @override
  Future<Book?> getBook(int id) async {
    final row = await _bookDao.getById(id);
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<List<ReminderBook>> getAllReminderBooks() async {
    final rows = await _bookDao.getAllBooks();
    return [
      for (final row in rows)
        ReminderBook(
          id: row.id,
          title: row.title,
          reminderEnabled: row.reminderEnabled,
          reminderTime: row.reminderTime,
        ),
    ];
  }

  @override
  Stream<List<BookReadingEntry>> watchRecentEntries(
    int bookId, {
    int limit = 7,
  }) =>
      _entryDao
          .watchRecentForBook(bookId, limit: limit)
          .map((rows) => rows.map(_entryToDomain).toList());

  // ---- Writes (Result-returning) -------------------------------------------

  @override
  Future<Result<int>> addBook({
    required String title,
    required String author,
    required int totalPages,
    required int startPage,
    required DateTime now,
  }) async {
    try {
      final id = await _bookDao.insertBook(
        BooksCompanion.insert(
          title: title,
          author: Value(author),
          totalPages: totalPages,
          startPage: Value(startPage),
          // A book started partway begins at its baseline page.
          currentPage: Value(startPage),
          createdAt: now,
        ),
      );
      return Result.success(id);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> updateBook(Book book) async {
    try {
      await _bookDao.updateById(
        book.id,
        BooksCompanion(
          title: Value(book.title),
          author: Value(book.author),
          totalPages: Value(book.totalPages),
          startPage: Value(book.startPage),
        ),
      );
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> deleteBook(int id) async {
    try {
      await _bookDao.deleteBook(id);
      // Cancel-on-delete (R-4): drop any scheduled reminder so it can't fire and
      // deep-link to a book that no longer exists. Idempotent — safe even if the
      // book had no reminder. Done after the row is gone so a delete failure
      // leaves the (still-valid) reminder intact.
      await _reminderScheduler.cancelBookReminder(id);
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  @override
  Future<Result<void>> setReminder(
    int bookId, {
    required bool enabled,
    String? time,
  }) async {
    try {
      // Enabling stores the chosen HH:mm; disabling clears the time so the two
      // columns never disagree (mirrors the finishedAt set/clear discipline).
      await _bookDao.updateById(
        bookId,
        BooksCompanion(
          reminderEnabled: Value(enabled),
          reminderTime: Value(enabled ? time : null),
        ),
      );
      return const Result.success(null);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  /// The heart of the app. See [BookRepository.updateCurrentPage].
  ///
  /// Steps, ALL inside one [AppDatabase.transaction]:
  ///  1. load the book (must exist);
  ///  2. baseline = endPage of the latest entry **before** today, else
  ///     `book.startPage`;
  ///  3. `pagesRead = ProgressEngine.pagesReadForDay(baseline, newPage)`;
  ///  4. upsert today's `(book, date)` entry (endPage = newPage);
  ///  5. set `currentPage = max(startPage, newPage)` (the invariant, since
  ///     today is always the max date — today-only logging) and
  ///     `finishedAt = (newPage >= totalPages) ? (existing ?? now) : null`
  ///     (set **and** clear — F2).
  ///
  /// Any failure rolls the whole transaction back and is returned as a typed
  /// [DatabaseFailure] (F1). Returns the pages-read-today delta on success.
  @override
  Future<Result<int>> updateCurrentPage(
    int bookId,
    int newPage, {
    required DateTime now,
  }) async {
    try {
      final pagesRead = await _db.transaction(() async {
        final book = await _bookDao.getById(bookId);
        if (book == null) {
          throw const DatabaseFailure('That book no longer exists.');
        }

        final isoToday = civilDate(now);

        // Baseline = page already reached before today (start not counted).
        final prior = await _entryDao.latestEntryBefore(bookId, isoToday);
        final baseline = prior?.endPage ?? book.startPage;

        final delta = ProgressEngine.pagesReadForDay(
          baseline: baseline,
          endPage: newPage,
        );

        // 1st write: today's entry (upsert ⇒ one row per book/day).
        await _entryDao.upsertForDay(
          bookId: bookId,
          isoDate: isoToday,
          endPage: newPage,
          pagesRead: delta,
          updatedAt: now,
        );

        // Invariant: currentPage = max(startPage, latest endPage). Today is the
        // max date, so today's endPage (newPage) is the candidate latest.
        final newCurrentPage = math.max(book.startPage, newPage);

        // finishedAt SET when at/over total, CLEARED otherwise. `existing ??
        // now` keeps the original finish instant idempotent (TC-REPO-032).
        final finished = newPage >= book.totalPages;
        final finishedAt = finished ? (book.finishedAt ?? now) : null;

        // 2nd write: the book row.
        await _bookDao.updateById(
          bookId,
          BooksCompanion(
            currentPage: Value(newCurrentPage),
            finishedAt: Value(finishedAt),
          ),
        );

        return delta;
      });
      return Result.success(pagesRead);
    } on DatabaseFailure catch (failure) {
      return Result.failure(failure);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  // ---- Mapping --------------------------------------------------------------

  Book _toDomain(BookRow row) => Book(
        id: row.id,
        title: row.title,
        author: row.author,
        totalPages: row.totalPages,
        startPage: row.startPage,
        currentPage: row.currentPage,
        createdAt: row.createdAt,
        finishedAt: row.finishedAt,
        reminderEnabled: row.reminderEnabled,
        reminderTime: row.reminderTime,
      );

  BookReadingEntry _entryToDomain(ReadingEntryRow row) => BookReadingEntry(
        date: parseCivilDate(row.date),
        endPage: row.endPage,
        pagesRead: row.pagesRead,
      );
}
