import '../../../core/notifications/reminder_scheduler.dart';
import '../../../core/utils/result.dart';
import 'book.dart';
import 'book_reading_entry.dart';

/// The books data contract consumed by the presentation layer.
///
/// Read paths expose reactive `Stream`s (Drift `.watch()`), so the UI updates
/// live on any write (AC-09). Write paths return a [Result] so failures arrive
/// as named [Failure]s, never raw Drift exceptions (AC-18).
abstract interface class BookRepository {
  /// Active (unfinished) books, newest first; emits on every write.
  Stream<List<Book>> watchActiveBooks();

  /// Finished books, most recently finished first.
  Stream<List<Book>> watchFinishedBooks();

  /// A single book by id (or `null` if deleted), reactively.
  Stream<Book?> watchBook(int id);

  /// One-shot read of a book, or `null`.
  Future<Book?> getBook(int id);

  /// One-shot read of every book reduced to the minimal [ReminderBook] shape
  /// the scheduler needs (id, title, reminder fields). The app-start /
  /// post-import `rescheduleAll` source of truth (SP-H4 / ACH-08).
  Future<List<ReminderBook>> getAllReminderBooks();

  /// The book's recent reading entries, most recent day first, capped at
  /// [limit]. Reactive so the book-detail history reflects a page update live
  /// (AC-09). Powers the "recent entries" list on the detail page (SP-05).
  Stream<List<BookReadingEntry>> watchRecentEntries(int bookId, {int limit});

  /// Creates a new book; on success returns the assigned id.
  Future<Result<int>> addBook({
    required String title,
    required String author,
    required int totalPages,
    required int startPage,
    required DateTime now,
  });

  /// Updates a book's editable details (title/author/totalPages/startPage).
  /// Does not touch `currentPage`/`finishedAt` — see [updateCurrentPage].
  Future<Result<void>> updateBook(Book book);

  /// Deletes a book; its reading entries cascade-delete (AC-03). Also cancels
  /// any scheduled reminder for the book (SP-H4 AC5 / R-4 — cancel-on-delete).
  Future<Result<void>> deleteBook(int id);

  /// Persists a book's reminder intent (SP-H4): sets `reminderEnabled` and,
  /// when enabling, the canonical `HH:mm` [time] (cleared to `null` when
  /// disabling). Only the persistence — scheduling/cancelling the OS
  /// notification is the caller's job via `ReminderScheduler` (the cubit
  /// orchestrates permission → persist → schedule).
  Future<Result<void>> setReminder(
    int bookId, {
    required bool enabled,
    String? time,
  });

  /// Sets the book's current page to [newPage] for the civil day of [now],
  /// running the entire core algorithm in **one transaction**:
  /// baseline lookup → `pagesRead` delta → upsert today's entry → set
  /// `currentPage` and set/clear `finishedAt` (AC-05/12/13/17).
  ///
  /// On success returns the pages-read-today delta for this book (for the
  /// "▲ N pages today" feedback).
  Future<Result<int>> updateCurrentPage(
    int bookId,
    int newPage, {
    required DateTime now,
  });
}
