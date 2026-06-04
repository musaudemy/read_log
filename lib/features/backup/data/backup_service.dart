import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/backup/backup_model.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/daos/book_dao.dart';
import '../../../core/database/daos/reading_entry_dao.dart';
import '../../../core/progress/progress_engine.dart';

/// Full local backup & restore for ReadLog — the manual data-safety net for a
/// no-backend app (SP-10 / AC-19).
///
/// Responsibilities:
///  * [exportToJson] — serialize **all** books + entries to a pretty JSON string
///    (the versioned [BackupModel] envelope).
///  * [exportToFile] / [shareBackup] — persist that JSON to a file and hand it to
///    the OS share sheet (user-initiated; no network).
///  * [importReplace] — validate the file's `schemaVersion`, then inside ONE
///    [AppDatabase.transaction] wipe both tables and reinsert, **recomputing**
///    every `pagesRead` / `currentPage` / `finishedAt` from the raw `endPage`
///    sequences via [ProgressEngine] (the file's derived values are never
///    trusted — TC-BAK-SVC-001). The transaction makes replace all-or-nothing,
///    so a mid-import failure leaves the existing data fully intact
///    (TC-BAK-SVC-002).
///
/// The round-trip is lossless: export → wipe → import yields identical books,
/// per-day `pagesRead`, `currentPage`, `finishedAt` and streak (TC-BAK-SVC-003).
class BackupService {
  BackupService(
    this._db,
    this._bookDao,
    this._entryDao, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final BookDao _bookDao;
  final ReadingEntryDao _entryDao;

  /// Injected clock so `exportedAt` (and the finish-instant fallback on import)
  /// are deterministic in tests. Production uses [DateTime.now].
  final DateTime Function() _clock;

  /// The base filename used for an exported backup (a timestamp suffix is
  /// appended by [exportToFile]).
  static const String _fileStem = 'readlog-backup';

  // ---- Export ---------------------------------------------------------------

  /// Serializes every book and reading entry to a pretty-printed JSON string
  /// using the current [kBackupSchemaVersion] envelope.
  Future<String> exportToJson() async {
    final books = await _bookDao.getAllBooks();
    final entries = await _entryDao.getAllEntries();

    final model = BackupModel.export(
      exportedAt: _clock(),
      books: books.map(_bookToDto).toList(),
      readingEntries: entries.map(_entryToDto).toList(),
    );
    return model.toPrettyJson();
  }

  /// Writes the export JSON to a uniquely-named file in the app's documents
  /// directory and returns it. The filename carries a timestamp so repeated
  /// exports don't clobber each other.
  Future<File> exportToFile() async {
    final json = await exportToJson();
    final dir = await getApplicationDocumentsDirectory();
    final stamp = _fileStamp(_clock());
    final file = File(p.join(dir.path, '$_fileStem-$stamp.json'));
    return file.writeAsString(json);
  }

  /// Exports to a file and opens the OS share sheet so the user can save it to
  /// Drive / Files / send it elsewhere. User-initiated; never network-automatic.
  Future<void> shareBackup() async {
    final file = await exportToFile();
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'ReadLog backup',
      ),
    );
  }

  // ---- Import (replace) -----------------------------------------------------

  /// Replaces all local data with the backup in [json].
  ///
  /// Validation (`schemaVersion`, JSON shape) happens **before** any DB access,
  /// so an incompatible/malformed file is rejected with no mutation
  /// (TC-BAK-003/004). The wipe + reinsert then run inside ONE transaction so a
  /// failure rolls everything back (TC-BAK-SVC-002).
  ///
  /// For each book the entries are processed in **date order**, recomputing
  /// `pagesRead = ProgressEngine.pagesReadForDay(baseline, endPage)` (baseline =
  /// `startPage`, then the prior entry's `endPage`) and deriving
  /// `currentPage = max(startPage, lastEndPage)` and `finishedAt` — the file's
  /// stored derived values are ignored (TC-BAK-SVC-001).
  ///
  /// Throws [BackupVersionException] for an unknown version and [FormatException]
  /// for malformed JSON; the cubit maps both to a friendly [BackupFailure].
  Future<void> importReplace(String json) async {
    // Parse + version-check OUTSIDE the transaction: a bad file must not even
    // open a write transaction, let alone mutate (TC-BAK-003/004).
    final model = BackupModel.fromJsonString(json);

    // Group entries by book so each book's sequence can be recomputed in
    // isolation. Entries whose bookId is absent from `books` are dropped (an
    // orphan can't exist under the FK anyway).
    final entriesByBook = <int, List<BackupReadingEntry>>{};
    for (final entry in model.readingEntries) {
      (entriesByBook[entry.bookId] ??= []).add(entry);
    }

    final fallbackFinish = model.exportedAt;

    await _db.transaction(() async {
      // Wipe entries first, then books (entries also cascade with books, but
      // explicit is clearer and order-independent here).
      await _entryDao.deleteAllEntries();
      await _bookDao.deleteAllBooks();

      for (final book in model.books) {
        final entries = entriesByBook[book.id] ?? const [];
        // Process this book's entries in civil-date order so each delta's
        // baseline is the previous day's endPage.
        final ordered = [...entries]..sort((a, b) => a.date.compareTo(b.date));

        var baseline = book.startPage;
        var lastEndPage = book.startPage;

        // Reinsert the book first so the entries' FK resolves. currentPage /
        // finishedAt are placeholders here; corrected after the walk via the
        // recomputed lastEndPage. (Insert-then-update keeps the FK satisfied
        // without needing deferred constraints.)
        await _bookDao.insertBookWithId(
          BooksCompanion(
            id: Value(book.id),
            title: Value(book.title),
            author: Value(book.author),
            totalPages: Value(book.totalPages),
            startPage: Value(book.startPage),
            currentPage: Value(book.startPage),
            createdAt: Value(book.createdAt),
            finishedAt: const Value(null),
          ),
        );

        for (final entry in ordered) {
          // RECOMPUTE the delta from raw endPage — never trust entry.pagesRead.
          final pagesRead = ProgressEngine.pagesReadForDay(
            baseline: baseline,
            endPage: entry.endPage,
          );
          await _entryDao.insertEntry(
            ReadingEntriesCompanion(
              id: Value(entry.id),
              bookId: Value(book.id),
              date: Value(entry.date),
              endPage: Value(entry.endPage),
              pagesRead: Value(pagesRead),
              updatedAt: Value(entry.updatedAt),
            ),
          );
          baseline = entry.endPage;
          lastEndPage = entry.endPage;
        }

        // Derive the book invariants from the recomputed sequence (not the
        // file): currentPage = max(startPage, latest endPage); finishedAt set
        // iff finished, preserving the imported instant when present.
        final currentPage =
            lastEndPage > book.startPage ? lastEndPage : book.startPage;
        final finished =
            ProgressEngine.isFinished(currentPage, book.totalPages);
        final finishedAt =
            finished ? (book.finishedAt ?? fallbackFinish) : null;

        await _bookDao.updateById(
          book.id,
          BooksCompanion(
            currentPage: Value(currentPage),
            finishedAt: Value(finishedAt),
          ),
        );
      }
    });
  }

  // ---- Mapping --------------------------------------------------------------

  BackupBook _bookToDto(BookRow row) => BackupBook(
        id: row.id,
        title: row.title,
        author: row.author,
        totalPages: row.totalPages,
        startPage: row.startPage,
        currentPage: row.currentPage,
        createdAt: row.createdAt,
        finishedAt: row.finishedAt,
      );

  BackupReadingEntry _entryToDto(ReadingEntryRow row) => BackupReadingEntry(
        id: row.id,
        bookId: row.bookId,
        date: row.date,
        endPage: row.endPage,
        pagesRead: row.pagesRead,
        updatedAt: row.updatedAt,
      );

  /// A filesystem-safe `yyyyMMdd-HHmmss` stamp for the export filename.
  static String _fileStamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}'
        '-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }
}
