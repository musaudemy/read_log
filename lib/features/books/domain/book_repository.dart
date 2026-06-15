import '../../../core/notifications/reminder_scheduler.dart';
import '../../../core/utils/result.dart';
import 'book.dart';
import 'book_reading_entry.dart';
import 'import_preview.dart';

/// The books data contract consumed by the presentation layer.
///
/// Read paths expose reactive `Stream`s (Drift `.watch()`), so the UI updates
/// live on any write (AC-09). Write paths return a [Result] so failures arrive
/// as named [Failure]s, never raw Drift exceptions (AC-18).
abstract interface class BookRepository {
  /// **Every** book (active + finished), newest first; emits on every write.
  /// The 3-shelf library (sp-r5) subscribes to this single stream and derives
  /// Reading / Not started / Finished **in the cubit** (Eng C9 / L11) — never
  /// three separate DB watch queries.
  Stream<List<Book>> watchAllBooks();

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

  // ---- FB2 reader / library (v3) -------------------------------------------
  //
  // The **frozen** v3 write surface (C8 / L12): added here in sp-r1 so r3/r5/r7
  // build on a stable contract and `test/helpers/mocks.dart` is updated exactly
  // once. The implementations land in their owning subplans (import → r3,
  // reset → r7); the sp-r1 stubs throw [UnimplementedError]. `addBook` /
  // `updateBook` remain for now — their manual-UI callers (and these methods'
  // removal) are deleted in r5, not here (additive sequencing rule).
  //
  // The original sp-r1 single-step `importBook` is replaced (architect-approved
  // refinement, micro-plan) by the **two-step** flow `previewImport` →
  // `commitImport` so the UI (r5) can prompt for missing metadata *between*
  // parsing and the DB write. This still forbids any manual type-your-own-book
  // path (AC-R6); it only splits the import into parse-then-commit.

  /// **Step 1** of an import (no DB or file-store write): reads the bytes at
  /// [pickedPath], parses the FB2 (mapping a fatal parse to a typed failure —
  /// AC-PARSE-ROBUST), computes the sha256 content hash, and checks for an
  /// **existing** book with the same hash **before any copy** (AC-R3 / Eng 6A) —
  /// returning its id as [ImportPreview.duplicateBookId].
  ///
  /// On success returns the [ImportPreview] (parsed metadata + its missing
  /// fields, `totalChars`, the hash, and whether the file is a duplicate). The
  /// caller (r5) prompts for any [Fb2MissingField]s then calls [commitImport].
  Future<Result<ImportPreview>> previewImport(String pickedPath);

  /// **Step 2** of an import: copies the FB2 file at [pickedPath] into
  /// app-private storage, then inserts a single linked book row (`format:'fb2'`,
  /// `filePath`, `fileHash`, `totalChars`, `totalPages` derived from
  /// `totalChars`, a fresh `uuid`) using the [resolved] metadata.
  ///
  /// The copied file is **rolled back** (deleted) if the row insert throws, so a
  /// failure never leaves an orphan file (AC-R1 consistency / Eng 6A). On
  /// success returns the new book id. [hash] is the content hash carried from
  /// [previewImport] (computed once).
  Future<Result<int>> commitImport({
    required String pickedPath,
    required BookMetadata resolved,
    required int totalChars,
    required String hash,
  });

  /// Resets a book for a deliberate re-read (AC-R15): inside one transaction,
  /// deletes its reading entries and resets `confirmedOffset` / `bookmarkOffset`
  /// / `currentPage` to the baseline and clears `finishedAt`. Implemented in
  /// sp-r7.
  Future<Result<void>> resetReadingProgress(int bookId);

  /// Flags a book **finished** from a quick action (AC-6B / decision 4), inside
  /// **one** transaction (mirroring [resetReadingProgress]'s shape):
  /// `currentPage = totalPages`, `finishedAt = finishedAt ?? now` (idempotent —
  /// a 2nd call keeps the original instant), and `confirmedOffset =
  /// bookmarkOffset = totalChars`.
  ///
  /// It writes **no** `ReadingEntries` row, so finishing a book does **not**
  /// credit the remaining pages to today's total / streak / goal marks (AC-6D /
  /// R-G) — it is purely a state flip. There is no clamp / delta / recompute
  /// math (AC-NF5 untouched). [now] stamps the finish instant deterministically.
  /// Any failure rolls the transaction back and is returned as a typed
  /// [Failure]; a missing book is a [DatabaseFailure].
  Future<Result<void>> markFinished(int bookId, {required DateTime now});

  /// Updates a book's editable metadata (AC-6C) — only the **provided** fields
  /// (an omitted/`null` argument leaves the stored value untouched). Runs in one
  /// transaction with a book-existence guard; non-metadata fields (progress,
  /// file, offsets) are never touched. Returns a typed [Failure] on error / a
  /// missing book.
  Future<Result<void>> updateMetadata(
    int bookId, {
    String? title,
    String? author,
    String? seriesName,
    String? seriesIndex,
  });

  /// The absolute path of the book's cached cover image (extracted from the FB2
  /// `<coverpage>` at import and stored by uuid — sp-r5), or `null` when the
  /// book has no cover / no cached file. The library card (sp-r5) loads this
  /// with `Image.file`; a `null` result drives the typographic placeholder.
  /// Read-only and cosmetic — never part of the manual-write surface (AC-R6).
  Future<String?> coverPath(int bookId);
}
