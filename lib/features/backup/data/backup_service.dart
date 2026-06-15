import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/backup/backup_archive.dart';
import '../../../core/backup/snapshot.dart';
import '../../../core/database/app_database.dart';
import '../../../core/progress/progress_engine.dart';
import '../../../core/utils/failures.dart';
import '../../books/data/book_file_store.dart';

/// Thrown when an imported backup's schema version is **newer** than this build
/// can restore. The import is refused **before any DB/file mutation** (C1 /
/// TC-R8-SVC-003), so an incompatible file can never corrupt existing data.
class BackupVersionException implements Exception {
  const BackupVersionException(this.foundVersion, this.supportedVersion);

  /// The unsupported `schemaVersion` found in the backup manifest.
  final int foundVersion;

  /// The highest schema version this build can restore.
  final int supportedVersion;

  /// A short, user-facing explanation (the cubit shows this directly).
  String get message => 'This backup was made by a newer app version '
      '(schema v$foundVersion, this app restores up to v$supportedVersion). '
      'It cannot be imported.';

  @override
  String toString() => 'BackupVersionException: $message';
}

/// Full local backup & restore for ReadLog — **backup v3** (ADR-8 / sp-r8): a
/// **schema-driven full snapshot** zipped with the imported FB2 files. Replaces
/// backup v2 (curated JSON envelope) outright — no back-compat, no real backups
/// exist.
///
/// ## Export
/// [exportToBytes] builds a generic [DatabaseSnapshot] (every table/column minus
/// the reminder denylist) + bundles each book's raw `.fb2` file, and returns a
/// `.zip`. [shareBackup] writes it to a temp file and hands it to the OS share
/// sheet. **Covers are NOT bundled** — they are re-extractable from the FB2 on
/// open, so the zip stays lean (sp-r8).
///
/// ## Import (atomic, crash-safe — C1 / AC-BACKUP-CRASHSAFE)
/// [importFromBytes] is a careful pipeline because file I/O is **not**
/// transactional with the DB:
///  1. **Validate** the manifest version: a **newer** schema is rejected with a
///     [BackupVersionException] **before any mutation** (TC-R8-SVC-003); a
///     malformed manifest throws before mutation too (TC-R8-SVC-009).
///  2. **Extract** the zip's `books/*.fb2` into a sibling `books_import_tmp/`
///     dir, **sanitizing each entry against zip-slip** (1E / 5D). A failure here
///     leaves the prior `books/` + DB untouched (TC-R8-SVC-005).
///  3. **DB restore in ONE transaction**: wipe every table, generic-insert all
///     snapshot rows, then **recompute** the derived progress
///     (`pagesRead`/`currentPage`/`finishedAt`) per book from the entry `endPage`
///     sequence via [ProgressEngine.recomputeBook] — the file's derived values
///     are never trusted (TC-R8-SVC-002). A failure rolls the whole txn back; the
///     tmp dir is discarded; prior data intact (TC-R8-SVC-006). **Reminders are
///     restored OFF** (the denylist drops them from the snapshot) and there is
///     **no post-commit `rescheduleAll`** (5C) — the user re-arms them.
///  4. **Last-step atomic `books/` dir swap** (TC-R8-SVC-008): only after the DB
///     commits is the directory swapped (`books/`→`books_old/`, tmp→`books/`,
///     delete old), guarded by a `.swap_pending` marker so a crash *between*
///     commit and swap is detectable.
///  5. **Startup [reconcile]** completes a swap interrupted by a crash (the
///     crash window of step 4), so the DB (already pointing at the new library)
///     and the files end up consistent (TC-R8-SVC-007).
class BackupService {
  BackupService(
    this._db,
    this._fileStore, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;

  /// Owns the app-private `books/` dir — used to read book files for export and
  /// as the swap target on import (its [BookFileStore.booksDir]).
  final BookFileStore _fileStore;

  /// Injected clock so `exportedAt` (and the finish-instant fallback on import)
  /// are deterministic in tests. Production uses [DateTime.now].
  final DateTime Function() _clock;

  /// The base filename used for an exported backup zip (a timestamp suffix is
  /// appended by [exportToFile]).
  static const String _fileStem = 'readlog-backup';

  /// The sibling temp dir the import extracts into before the swap.
  static const String _tmpDirName = 'books_import_tmp';

  /// The sibling dir the old `books/` is moved aside to mid-swap.
  static const String _oldDirName = 'books_old';

  /// The marker written after the DB commit and removed after the swap finishes;
  /// its presence at startup means a crash happened in the swap window.
  static const String _swapMarkerName = '.swap_pending';

  // ---- Export ---------------------------------------------------------------

  /// Builds the backup zip bytes: the schema-driven snapshot manifest +
  /// every book's raw `.fb2` file (keyed by its stored `filePath`). A book with
  /// no backing file (a legacy/manual row, or a file deleted out-of-band) simply
  /// contributes no file entry — its row still round-trips.
  Future<List<int>> exportToBytes() async {
    final snapshot = await DatabaseSnapshot.build(_db, exportedAt: _clock());
    final bookFiles = <String, List<int>>{};
    for (final row in snapshot.rowsFor('books')) {
      // Snapshot keys are SQL column names (snake_case): `file_path`.
      final filePath = row['file_path'];
      if (filePath is! String || filePath.isEmpty) continue;
      try {
        bookFiles[filePath] = await _fileStore.readBytes(filePath);
      } on BookFileMissingFailure {
        // A row whose file is gone still exports its data; the file is skipped.
        continue;
      }
    }
    return BackupArchive.write(
      manifestJson: snapshot.toPrettyJson(),
      bookFiles: bookFiles,
    );
  }

  /// Writes the export zip to a uniquely-named file in the app's documents
  /// directory and returns it. The filename carries a timestamp so repeated
  /// exports don't clobber each other.
  Future<File> exportToFile() async {
    final bytes = await exportToBytes();
    final dir = await getApplicationDocumentsDirectory();
    final stamp = _fileStamp(_clock());
    final file = File(p.join(dir.path, '$_fileStem-$stamp.zip'));
    return file.writeAsBytes(bytes, flush: true);
  }

  /// Exports to a `.zip` and opens the OS share sheet so the user can save it to
  /// Drive / Files / send it elsewhere. User-initiated; never network-automatic.
  Future<void> shareBackup() async {
    final file = await exportToFile();
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/zip')],
        subject: 'ReadLog backup',
      ),
    );
  }

  // ---- Import (atomic replace) ----------------------------------------------

  /// Replaces ALL local data with the backup [zipBytes] (a confirmed destructive
  /// action). See the class doc for the 5-step atomic pipeline.
  ///
  /// Throws [BackupVersionException] for a newer-than-supported backup,
  /// [BackupFailure] for a corrupt/unsafe zip, and [FormatException] for a
  /// malformed manifest — all **before** any mutation; the cubit maps each to a
  /// friendly message.
  Future<void> importFromBytes(List<int> zipBytes) async {
    // (1) Decode + validate BEFORE any mutation.
    final archive = BackupArchive.decode(zipBytes);
    final manifestJson = BackupArchive.readManifest(archive);
    final snapshot = DatabaseSnapshot.fromJsonString(manifestJson);
    if (snapshot.schemaVersion > _db.schemaVersion) {
      throw BackupVersionException(snapshot.schemaVersion, _db.schemaVersion);
    }

    final booksDir = _fileStore.booksDir;
    final parent = booksDir.parent;
    final tmpDir = Directory(p.join(parent.path, _tmpDirName));
    final oldDir = Directory(p.join(parent.path, _oldDirName));
    final marker = File(p.join(parent.path, _swapMarkerName));

    // Clean any leftovers from a previously-aborted attempt so this run starts
    // from a known state (a prior crash is fully reconciled by `reconcile`, which
    // the bootstrap runs before any import; this is belt-and-braces).
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    if (await oldDir.exists()) await oldDir.delete(recursive: true);

    try {
      // (2) Extract the FB2 files to the sibling tmp dir (zip-slip sanitized). A
      //     failure here throws before any DB write — prior books/ + DB intact.
      await BackupArchive.extractBooksTo(archive, tmpDir);

      // (3) DB restore in ONE transaction (recompute derived progress). On any
      //     failure the txn rolls back; we discard tmp in the catch below.
      await _restoreDatabase(snapshot);
    } catch (error) {
      // Pre-swap failure: discard the staged files; DB is either untouched (step
      // 2) or rolled back (step 3). Prior library fully intact.
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
      rethrow;
    }

    // (4) DB is committed. Do the LAST-STEP atomic dir swap, marked so a crash
    //     in this window is detectable + reconcilable at next startup.
    await marker.writeAsString(_tmpDirName, flush: true);
    await _swapInStagedBooks(
      booksDir: booksDir,
      tmpDir: tmpDir,
      oldDir: oldDir,
      marker: marker,
    );
  }

  /// Performs the directory swap **idempotently** (C-1): move the live `books/`
  /// aside to `books_old/`, move the freshly-extracted `tmpDir` into place as
  /// `books/`, delete the [marker] (**right after** the tmp→books rename, before
  /// dropping `books_old/`), then delete the old dir. Each rename is atomic on
  /// the same volume; [reconcile] re-runs this if a crash interrupts it.
  ///
  /// **Idempotency (the data-loss guard, C-1).** A crash *after* the tmp→books
  /// rename but *before* the marker delete leaves the already-done state
  /// "marker present + `tmpDir` absent + `books/` present (the NEW files)". A
  /// re-run must NOT rename that NEW `books/` aside (it would then be deleted as
  /// `books_old/`, destroying every book file). So when `tmpDir` is absent we
  /// treat the swap as **already complete** and only clean up the leftovers
  /// (`books_old/` + marker) — `books/` is the authoritative new library and is
  /// never moved.
  Future<void> _swapInStagedBooks({
    required Directory booksDir,
    required Directory tmpDir,
    required Directory oldDir,
    required File marker,
  }) async {
    // Already-done path: the staged dir is gone, so the tmp→books rename has
    // already happened (only the marker delete / books_old cleanup remains).
    // Never rename the live (already-new) books/ aside — that is the C-1 bug.
    if (!await tmpDir.exists()) {
      if (await booksDir.exists()) {
        // The NEW library is in place. Just drop the leftovers + clear the marker.
        if (await marker.exists()) await marker.delete();
        if (await oldDir.exists()) await oldDir.delete(recursive: true);
        return;
      }
      // Neither tmp nor books exists (a zero-file backup whose books/ was moved
      // aside but never recreated): restore an empty books/ from books_old if
      // present, else create it empty.
      if (await oldDir.exists()) {
        await oldDir.rename(booksDir.path);
      } else {
        await booksDir.create(recursive: true);
      }
      if (await marker.exists()) await marker.delete();
      if (await oldDir.exists()) await oldDir.delete(recursive: true);
      return;
    }

    // Fresh swap path: tmpDir holds the staged NEW files.
    if (await oldDir.exists()) await oldDir.delete(recursive: true);
    if (await booksDir.exists()) {
      await booksDir.rename(oldDir.path);
    }
    await tmpDir.rename(booksDir.path);
    // Delete the marker IMMEDIATELY after the tmp→books rename succeeds (C-1):
    // from here the new library is in place, so any re-run must see "already
    // done" and never re-enter the rename-aside path above.
    if (await marker.exists()) await marker.delete();
    if (await oldDir.exists()) await oldDir.delete(recursive: true);
  }

  /// Wipes every table and generic-inserts the snapshot rows inside ONE
  /// transaction, then recomputes each book's derived progress
  /// (`pagesRead`/`currentPage`/`finishedAt`) from the raw entry `endPage`
  /// sequence (the file's derived values are not trusted — C6 / TC-R8-SVC-002).
  ///
  /// Reminders are restored **off**: the snapshot omits the reminder columns
  /// (denylist), so the generic insert leaves them at their column defaults
  /// (disabled / null) and there is **no** post-commit `rescheduleAll` (5C).
  Future<void> _restoreDatabase(DatabaseSnapshot snapshot) async {
    final fallbackFinish = _clock();

    await _db.transaction(() async {
      // Wipe in child→parent order so FK constraints never trip mid-wipe.
      await _wipeAllTables();

      // Generic-insert every table the snapshot carries (and this build knows),
      // in parent→child order (the snapshot preserves allTables order).
      for (final table in _db.allTables) {
        final name = table.actualTableName;
        final rows = snapshot.rowsFor(name);
        if (rows.isEmpty) continue;
        // Map the (denylisted-aware) snapshot columns to this table's columns.
        final columnsByName = {for (final c in table.$columns) c.$name: c};
        for (final row in rows) {
          await _insertRow(table, columnsByName, row);
        }
      }

      // Recompute each book's derived progress from its restored entries.
      await _recomputeDerivedProgress(snapshot, fallbackFinish);
    });
  }

  /// Deletes all rows from every table in **child→parent** order (reverse of the
  /// FK-safe insert order) so a delete never violates a foreign key.
  Future<void> _wipeAllTables() async {
    for (final table in _db.allTables.toList().reversed) {
      await _db.customStatement('DELETE FROM "${table.actualTableName}"');
    }
  }

  /// Inserts one snapshot [row] into [tableName] via a typed INSERT built from
  /// the row's columns (skipping any snapshot key that is not a live column of
  /// this build — a forward field this build doesn't have). Reminder columns are
  /// absent from the snapshot, so they are never set here (restored off).
  Future<void> _insertRow(
    TableInfo<Table, Object?> table,
    Map<String, GeneratedColumn<Object>> columnsByName,
    Map<String, Object?> row,
  ) async {
    final cols = <String>[];
    final placeholders = <String>[];
    final variables = <Variable<Object>>[];
    row.forEach((key, value) {
      final column = columnsByName[key];
      if (column == null) return; // forward/unknown column — skip safely.
      cols.add('"$key"');
      placeholders.add('?');
      variables.add(DatabaseSnapshot.variableFor(column, value));
    });
    if (cols.isEmpty) return;
    await _db.customInsert(
      'INSERT INTO "${table.actualTableName}" (${cols.join(', ')}) '
      'VALUES (${placeholders.join(', ')})',
      variables: variables,
      updates: {table},
    );
  }

  /// Recomputes `pagesRead`/`currentPage`/`finishedAt` per book from the
  /// snapshot's raw entry `endPage` sequence (via [ProgressEngine.recomputeBook])
  /// and writes the corrected values back — overwriting whatever derived values
  /// the file carried (TC-R8-SVC-002). Runs inside the restore transaction.
  Future<void> _recomputeDerivedProgress(
    DatabaseSnapshot snapshot,
    DateTime fallbackFinish,
  ) async {
    final books = snapshot.rowsFor('books');
    final entries = snapshot.rowsFor('reading_entries');

    // The snapshot keys are the SQL column names (snake_case) — the generic dump
    // uses each column's $name.
    final entriesByBook = <int, List<Map<String, Object?>>>{};
    for (final entry in entries) {
      final bookId = _asInt(entry['book_id']);
      if (bookId == null) continue;
      (entriesByBook[bookId] ??= []).add(entry);
    }

    for (final book in books) {
      final bookId = _asInt(book['id']);
      if (bookId == null) continue;
      final startPage = _asInt(book['start_page']) ?? 0;
      final totalPages = _asInt(book['total_pages']) ?? 0;
      final storedFinishedAt = book['finished_at'];

      final ordered = [...(entriesByBook[bookId] ?? const [])]
        ..sort((a, b) => _asString(a['date']).compareTo(_asString(b['date'])));
      final orderedEndPages =
          ordered.map((e) => _asInt(e['end_page']) ?? 0).toList();

      // Zero-entry preserve (AC-6D). `recomputeBook` over an EMPTY sequence
      // returns `currentPage = startPage`, `finished = false` — which would
      // **un-finish** a `markFinished` book (finished, but with no reading
      // entries by design — decision 4). There is nothing to recompute from, so
      // we SKIP the book-row UPDATE entirely and keep the snapshot-restored
      // `current_page` / `finished_at`. A reset book (also zero-entry, but its
      // snapshot already has `currentPage = startPage` / `finishedAt = null`) is
      // unaffected — preserving yields the identical values. Books WITH entries
      // recompute exactly as before (the "never trust derived values" rule holds
      // — TC-R8-SVC-002). No entries also means no per-entry pagesRead to write.
      if (orderedEndPages.isEmpty) {
        continue;
      }

      final result = ProgressEngine.recomputeBook(
        startPage: startPage,
        totalPages: totalPages,
        orderedEndPages: orderedEndPages,
      );

      // Write each entry's recomputed pagesRead (positionally aligned).
      for (var i = 0; i < ordered.length; i++) {
        final entryId = _asInt(ordered[i]['id']);
        if (entryId == null) continue;
        await _db.customUpdate(
          'UPDATE "reading_entries" SET "pages_read" = ? WHERE "id" = ?',
          variables: [
            Variable<int>(result.perEntryPagesRead[i]),
            Variable<int>(entryId),
          ],
          updates: {_db.readingEntries},
        );
      }

      // Derive currentPage + finishedAt (preserve a stored finish instant when
      // still finished; clear it otherwise). The stored instant in the snapshot
      // is either an ISO string (DateTime column) or already-absent.
      DateTime? finishedAt;
      if (result.finished) {
        finishedAt = storedFinishedAt is String
            ? (DateTime.tryParse(storedFinishedAt) ?? fallbackFinish)
            : fallbackFinish;
      }
      await _db.customUpdate(
        'UPDATE "books" SET "current_page" = ?, "finished_at" = ? '
        'WHERE "id" = ?',
        variables: [
          Variable<int>(result.currentPage),
          Variable<DateTime>(finishedAt),
          Variable<int>(bookId),
        ],
        updates: {_db.books},
      );
    }
  }

  // ---- Startup reconcile (crash window) -------------------------------------

  /// Completes a `books/` swap that a crash interrupted (the window between the
  /// DB commit and the dir swap finishing — TC-R8-SVC-007). Safe to call on every
  /// startup; a no-op when no swap was pending.
  ///
  /// Detection is purely filesystem-based (the `.swap_pending` marker + the
  /// presence of the sibling temp dirs), so it survives a hard crash:
  ///  * **Marker present** ⇒ the DB committed but the swap didn't finish; finish
  ///    it (move any surviving `books_import_tmp/` into `books/`, drop
  ///    `books_old/`). The DB already points at the restored library, so
  ///    swapping the staged files in makes them consistent.
  ///  * **No marker, but a stale `books_import_tmp/` exists** ⇒ a *pre-commit*
  ///    crash (step 2/3) left staged files the DB never adopted; discard them
  ///    (the live `books/` is the source of truth).
  ///  * **No marker + a `books_old/` while `books/` is present & non-empty** ⇒
  ///    the rename-aside finished and `books/` is authoritative; drop the
  ///    orphaned old dir. **But (M-2)** if `books/` is missing or empty we
  ///    *refuse* to delete `books_old/` — that would discard the only surviving
  ///    copy — and instead recover `books/` from it (belt-and-suspenders w/ C-1).
  Future<void> reconcile() async {
    final booksDir = _fileStore.booksDir;
    final parent = booksDir.parent;
    final tmpDir = Directory(p.join(parent.path, _tmpDirName));
    final oldDir = Directory(p.join(parent.path, _oldDirName));
    final marker = File(p.join(parent.path, _swapMarkerName));

    if (await marker.exists()) {
      // Post-commit crash: finish the swap deterministically.
      await _swapInStagedBooks(
        booksDir: booksDir,
        tmpDir: tmpDir,
        oldDir: oldDir,
        marker: marker,
      );
      return;
    }

    // No commit happened: clean any pre-commit leftovers.
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    if (await oldDir.exists()) {
      // M-2: only drop `books_old/` when `books/` is the authoritative library
      // (present AND non-empty). If `books/` is missing or empty, `books_old/`
      // is the only surviving copy — recover it rather than destroy data.
      if (await _isPopulatedDir(booksDir)) {
        await oldDir.delete(recursive: true);
      } else {
        if (await booksDir.exists()) await booksDir.delete(recursive: true);
        await oldDir.rename(booksDir.path);
      }
    }
  }

  /// Whether [dir] exists and contains at least one entry (M-2 emptiness check).
  Future<bool> _isPopulatedDir(Directory dir) async {
    if (!await dir.exists()) return false;
    return dir.list().isEmpty.then((empty) => !empty);
  }

  // ---- Helpers --------------------------------------------------------------

  static int? _asInt(Object? v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return null;
  }

  static String _asString(Object? v) => v is String ? v : '';

  /// A filesystem-safe `yyyyMMdd-HHmmss` stamp for the export filename.
  static String _fileStamp(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}'
        '-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }
}
