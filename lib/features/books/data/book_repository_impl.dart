import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/book_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/fb2/fb2_document.dart';
import '../../../core/fb2/fb2_parser.dart';
import '../../../core/fb2/synthetic_pages.dart';
import '../../../core/notifications/reminder_scheduler.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/date_x.dart';
import '../../../core/utils/failures.dart';
import '../../../core/utils/id_generator.dart';
import '../../../core/utils/result.dart';
import '../../reader/data/fb2_parse_runner.dart';
import '../domain/book.dart';
import '../domain/book_reading_entry.dart';
import '../domain/book_repository.dart';
import '../domain/import_preview.dart';
import 'book_file_store.dart';
import 'cover_store.dart';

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
    this._fileStore, {
    CoverStore? coverStore,
    IdGenerator newId = uuidV4,
    DateTime Function() clock = DateTime.now,
    Fb2ParseRunner parseRunner = isolateParseFb2,
    Duration parseTimeout = const Duration(seconds: 20),
  })  : _coverStore = coverStore,
        _newId = newId,
        _clock = clock,
        _parseRunner = parseRunner,
        _parseTimeout = parseTimeout;

  final AppDatabase _db;
  final BookDao _bookDao;
  final ReadingEntryDao _entryDao;

  /// The app-wide "now" seam (parent contract: no hidden `DateTime.now()`).
  /// Used to stamp an imported book's `createdAt` deterministically under test.
  final DateTime Function() _clock;

  /// The reminder seam (SP-H4): deleting a book cancels its OS reminder so a
  /// stale notification can never deep-link to a removed book (R-4).
  final ReminderScheduler _reminderScheduler;

  /// The FB2 file lifecycle seam (sp-r3): copies imported files into app-private
  /// storage, hashes for dedupe, resolves/deletes them.
  final BookFileStore _fileStore;

  /// The cover extract/cache seam (sp-r5): the FB2 `<coverpage>` is extracted at
  /// commit and cached by book uuid (no schema change). Nullable so a repo built
  /// without a cover store (a few legacy data-layer specs) still works — covers
  /// are a cosmetic concern, never an import-blocking dependency.
  final CoverStore? _coverStore;

  /// The id seam (ADR-7): mints the client-generated UUID stamped on a freshly
  /// imported book row (the same generator the migration backfill uses).
  final IdGenerator _newId;

  /// The FB2 parse seam (H-1 / Eng C7 / AC-PERF): the **same** isolate runner
  /// the reader-open path uses, so import parse + cover extraction run **off the
  /// UI thread** with a timeout (a large/image-heavy import can't jank/ANR).
  /// Injectable so a test can verify the seam is used (and run inline).
  final Fb2ParseRunner _parseRunner;

  /// The off-thread parse budget (H-1). On timeout the parse future completes
  /// with a [TimeoutException], mapped to a typed [ImportFailure].
  final Duration _parseTimeout;

  // ---- Reads (reactive) -----------------------------------------------------

  @override
  Stream<List<Book>> watchAllBooks() =>
      _bookDao.watchAllBooks().map((rows) => rows.map(_toDomain).toList());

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
  Future<Result<void>> deleteBook(int id) async {
    try {
      // Capture the backing file path + uuid BEFORE the row is gone (the file +
      // cached cover are removed only AFTER a successful row delete — Eng 6B).
      final row = await _bookDao.getById(id);
      final filePath = row?.filePath;
      final uuid = row?.uuid;

      await _bookDao.deleteBook(id);

      // Cancel-on-delete (R-4): drop any scheduled reminder so it can't fire and
      // deep-link to a book that no longer exists. Idempotent — safe even if the
      // book had no reminder. Done after the row is gone so a delete failure
      // leaves the (still-valid) reminder intact.
      await _reminderScheduler.cancelBookReminder(id);

      // Delete the backing FB2 file LAST (after the row + reminder are gone), so
      // a row-delete failure never strands a book without its file (Eng 6B). The
      // store's delete is idempotent — a missing/legacy (null path) file is a
      // no-op (TC-R3-IMPORT-006).
      if (filePath != null) {
        await _fileStore.delete(filePath);
      }
      // Drop the cached cover too (idempotent — a coverless / legacy book is a
      // no-op). Keyed by uuid; the cover store is a cosmetic seam (may be null).
      if (uuid != null) {
        await _coverStore?.delete(uuid);
      }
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

  // ---- FB2 reader / library (v3) — import flow (sp-r3) ---------------------

  /// See [BookRepository.previewImport]. Reads + parses + hashes the picked file
  /// and checks the dedupe-by-hash **before any copy** (Eng 6A / AC-R3); no DB or
  /// file-store write happens here.
  @override
  Future<Result<ImportPreview>> previewImport(String pickedPath) async {
    // H-2: reject an over-cap file BEFORE reading its full contents / parsing —
    // a pathologically large file can never run the parse (AC-PARSE-ROBUST). We
    // check the on-disk length first (cheap stat), so the bytes are never even
    // read into memory for an oversized file.
    final file = File(pickedPath);
    final int fileLength;
    try {
      fileLength = await file.length();
    } catch (error) {
      return const Result.failure(
        ImportFailure('That file could not be read.'),
      );
    }
    if (fileLength > kMaxFb2Bytes) {
      return const Result.failure(
        ImportFailure('That file is too large to import.'),
      );
    }

    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (error) {
      return const Result.failure(
        ImportFailure('That file could not be read.'),
      );
    }

    final Fb2Document doc;
    try {
      // H-1: parse OFF the UI thread through the same isolate seam the reader
      // open uses, so a large/image-heavy import can't jank/ANR (Eng C7).
      doc = await _parseRunner(bytes, timeout: _parseTimeout);
    } on Fb2ParseException catch (e) {
      // Map the typed, XML-free parse message to an import failure (no file
      // copied, no row inserted — TC-R3-IMPORT-008 / AC-PARSE-ROBUST).
      return Result.failure(ImportFailure(e.message, cause: e.cause));
    } on TimeoutException {
      const message = 'That file is taking too long to read. Please try again.';
      return const Result.failure(ImportFailure(message));
    }

    // Hash ONCE here (carried into commitImport so the copy step never re-hashes).
    final hash = BookFileStore.hashBytes(bytes);

    // Dedupe-by-content-hash BEFORE any copy (Eng 6A / AC-R3): a re-import of the
    // same bytes — regardless of source filename — surfaces the existing book id.
    int? duplicateId;
    try {
      duplicateId = (await _bookDao.findByFileHash(hash))?.id;
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }

    return Result.success(
      ImportPreview(
        pickedPath: pickedPath,
        metadata: doc.metadata,
        totalChars: doc.totalChars,
        hash: hash,
        hasCover: doc.coverId != null,
        duplicateBookId: duplicateId,
      ),
    );
  }

  /// See [BookRepository.commitImport]. Copies the file into app-private storage,
  /// then inserts the linked book row; **rolls back the copied file** if the
  /// insert throws so no orphan file is ever left (Eng 6A / TC-R3-IMPORT-005).
  @override
  Future<Result<int>> commitImport({
    required String pickedPath,
    required BookMetadata resolved,
    required int totalChars,
    required String hash,
  }) async {
    // 1. Read the picked bytes (the file may have vanished since the preview).
    final Uint8List bytes;
    try {
      bytes = await File(pickedPath).readAsBytes();
    } catch (error) {
      return const Result.failure(
        ImportFailure('That file could not be read.'),
      );
    }
    // H-2: the file could have grown since the preview — re-guard the cap here
    // before any copy/parse so an over-cap file is still rejected on commit.
    if (bytes.length > kMaxFb2Bytes) {
      return const Result.failure(
        ImportFailure('That file is too large to import.'),
      );
    }

    // 2. Copy into app-private storage (returns the stored rel path; the hash it
    //    recomputes equals the carried `hash`).
    final String relPath;
    try {
      relPath = (await _fileStore.store(bytes)).relPath;
    } catch (error) {
      return const Result.failure(
        ImportFailure('Could not save the book file.'),
      );
    }

    // 3. Insert the linked row. If this throws, roll the copied file back so the
    //    copy-then-insert order never leaves an orphan file (Eng 6A).
    final uuid = _newId();
    try {
      final id = await _bookDao.insertBook(
        BooksCompanion.insert(
          title: resolved.title,
          author: Value(resolved.author),
          // `totalPages` is DERIVED from `totalChars` (never hand-entered —
          // AC-R6); the synthetic-page engine is the single home of the math.
          totalPages: SyntheticPages.totalPages(totalChars),
          createdAt: _clock(),
          uuid: Value(uuid),
          format: const Value('fb2'),
          filePath: Value(relPath),
          fileHash: Value(hash),
          totalChars: Value(totalChars),
          seriesName: Value(resolved.seriesName),
          seriesIndex: Value(resolved.seriesIndex),
        ),
      );
      // 4. Extract + cache the FB2 cover keyed by the book uuid (no schema
      //    change — sp-r5). Best-effort: a parse/decode/write failure here is a
      //    cosmetic degrade (the card shows the placeholder), never an
      //    import-blocking error, so it is swallowed inside the store.
      await _cacheCover(uuid, bytes);
      return Result.success(id);
    } catch (error) {
      // Orphan avoidance: the row insert failed → remove the file we just copied
      // so the library is left exactly as it was (no orphan file, no row).
      await _fileStore.delete(relPath);
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  /// See [BookRepository.resetReadingProgress]. Wipes a book back to its baseline
  /// for a deliberate re-read (AC-R15), inside **one** [AppDatabase.transaction]
  /// so the entry-wipe and the book-row reset can never desync (a failure rolls
  /// the whole thing back — TC-R7-RESET-002). After it: the book has no reading
  /// entries (so it no longer contributes to today's total / streak / goal marks
  /// — AC-R16), `currentPage == startPage`, `finishedAt == null`, and both reading
  /// positions (`confirmedOffset` / `bookmarkOffset`) are back at the start.
  /// No clamp / delta math here — reset is a wipe, not a write (AC-NF5 untouched).
  @override
  Future<Result<void>> resetReadingProgress(int bookId) async {
    try {
      await _db.transaction(() async {
        final book = await _bookDao.getById(bookId);
        if (book == null) {
          throw const DatabaseFailure('That book no longer exists.');
        }

        // 1st write: clear this book's reading history (only this book's rows).
        await _entryDao.deleteForBook(bookId);

        // 2nd write: reset the derived book row to its baseline — currentPage to
        // the start page, finishedAt cleared, both char-offset positions to 0.
        await _bookDao.updateById(
          bookId,
          BooksCompanion(
            currentPage: Value(book.startPage),
            finishedAt: const Value(null),
            confirmedOffset: const Value(0),
            bookmarkOffset: const Value(0),
          ),
        );
      });
      return const Result.success(null);
    } on DatabaseFailure catch (failure) {
      return Result.failure(failure);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  /// See [BookRepository.markFinished]. Mirrors [resetReadingProgress] exactly
  /// (R-G): **one** [AppDatabase.transaction], a book-existence guard, then a
  /// single book-row write — no `ReadingEntries` row is written, so finishing a
  /// book never bumps today's total / streak / goal marks (AC-6B/6D / decision 4).
  ///
  /// The row write sets `currentPage = totalPages`, `confirmedOffset =
  /// bookmarkOffset = totalChars` (both reading positions at the tail), and
  /// `finishedAt = book.finishedAt ?? now` — idempotent, so a 2nd call keeps the
  /// original finish instant (the same `?? now` discipline as
  /// [updateCurrentPage]). No clamp / delta / offset→page math here (AC-NF5
  /// untouched — finishing is a literal state flip, not a write through the
  /// engine). Any failure rolls the whole transaction back as a typed
  /// [DatabaseFailure] (F1).
  @override
  Future<Result<void>> markFinished(int bookId, {required DateTime now}) async {
    try {
      await _db.transaction(() async {
        final book = await _bookDao.getById(bookId);
        if (book == null) {
          throw const DatabaseFailure('That book no longer exists.');
        }

        // Idempotent finish instant: keep the original when already finished.
        final finishedAt = book.finishedAt ?? now;

        // Single write: flag finished + both positions at the tail. NO entry
        // write — the remaining pages are NOT credited to stats (decision 4).
        await _bookDao.updateById(
          bookId,
          BooksCompanion(
            currentPage: Value(book.totalPages),
            finishedAt: Value(finishedAt),
            confirmedOffset: Value(book.totalChars),
            bookmarkOffset: Value(book.totalChars),
          ),
        );
      });
      return const Result.success(null);
    } on DatabaseFailure catch (failure) {
      return Result.failure(failure);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  /// See [BookRepository.updateMetadata]. One transaction with a book-existence
  /// guard; only the **provided** fields are written (an omitted argument means
  /// "leave as-is" — a `Value.absent()` column is not touched by Drift's
  /// partial `write`). Non-metadata fields (progress, file, offsets) are never
  /// included, so an edit can't perturb reading state. Typed failure on error /
  /// a missing book.
  @override
  Future<Result<void>> updateMetadata(
    int bookId, {
    String? title,
    String? author,
    String? seriesName,
    String? seriesIndex,
  }) async {
    try {
      await _db.transaction(() async {
        final book = await _bookDao.getById(bookId);
        if (book == null) {
          throw const DatabaseFailure('That book no longer exists.');
        }

        await _bookDao.updateById(
          bookId,
          BooksCompanion(
            // Absent (omitted/null) ⇒ leave the column untouched.
            title: title == null ? const Value.absent() : Value(title),
            author: author == null ? const Value.absent() : Value(author),
            seriesName:
                seriesName == null ? const Value.absent() : Value(seriesName),
            seriesIndex:
                seriesIndex == null ? const Value.absent() : Value(seriesIndex),
          ),
        );
      });
      return const Result.success(null);
    } on DatabaseFailure catch (failure) {
      return Result.failure(failure);
    } catch (error) {
      return Result.failure(DatabaseFailure.from(error));
    }
  }

  /// Parses [bytes] (already in memory from the copy step) and caches the FB2
  /// cover under [uuid]. The parse runs OFF the UI thread via the same isolate
  /// seam as import/open (H-1 / Eng C7) — an image-heavy cover extraction can't
  /// jank the UI. Best-effort: a malformed file, a missing/decode-bad cover, or
  /// a parse timeout simply leaves no cached cover (the card falls back to the
  /// placeholder). Never throws — covers are cosmetic.
  Future<void> _cacheCover(String uuid, Uint8List bytes) async {
    final store = _coverStore;
    if (store == null) return;
    try {
      final doc = await _parseRunner(bytes, timeout: _parseTimeout);
      await store.extractFromDocument(uuid, doc);
    } on Fb2ParseException {
      // Already imported successfully above (the metadata parsed in
      // previewImport); a re-parse hiccup just means no cover. Swallow.
    } catch (_) {
      // Any other cover-extraction failure (incl. a timeout) is non-fatal.
    }
  }

  @override
  Future<String?> coverPath(int bookId) async {
    final store = _coverStore;
    if (store == null) return null;
    final uuid = (await _bookDao.getById(bookId))?.uuid;
    if (uuid == null) return null;
    final file = await store.coverFile(uuid);
    return file?.path;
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
        uuid: row.uuid,
        format: row.format,
        filePath: row.filePath,
        fileHash: row.fileHash,
        totalChars: row.totalChars,
        seriesName: row.seriesName,
        seriesIndex: row.seriesIndex,
        bookmarkOffset: row.bookmarkOffset,
        confirmedOffset: row.confirmedOffset,
      );

  BookReadingEntry _entryToDomain(ReadingEntryRow row) => BookReadingEntry(
        date: parseCivilDate(row.date),
        endPage: row.endPage,
        pagesRead: row.pagesRead,
      );
}
