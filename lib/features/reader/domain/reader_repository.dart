import 'dart:typed_data';

import 'reader_book.dart';

/// The reader's data contract (AC-R19: an **interface**, no Drift/transport
/// types). Backed by `BookDao` + `BookFileStore` in the data layer.
///
/// Covers exactly what sp-r6 owns: load the book identity, read the FB2 bytes
/// (off which the cubit parses in an isolate), and persist the resume
/// **bookmark** offset on a throttled cadence. It does **not** touch confirmed
/// progress / `updateCurrentPage` / reset — those are sp-r7's exit-commit path
/// (kept off this surface so the r6/r7 boundary stays clean).
abstract interface class ReaderRepository {
  /// One-shot load of the book identity for [bookId] (title/author/filePath/
  /// totalChars + the restore bookmark), or `null` if the book is gone.
  Future<ReaderBook?> getReaderBook(int bookId);

  /// Reads the raw FB2 bytes for [book]. Throws [BookFileMissingFailure] when
  /// the file was deleted out-of-band (a legacy/`null` path is reported the same
  /// way) — the cubit maps it to the missing-file error state.
  Future<Uint8List> readBookBytes(ReaderBook book);

  /// Persists the resume bookmark [charOffset] for [bookId] (ADR-4 / C4).
  /// Called by the cubit on a throttled (~2–5s) cadence while scrolling, and a
  /// final time on close — never confirmed progress (that is the exit-commit).
  Future<void> saveBookmark(int bookId, int charOffset);

  /// Persists the **confirmed** reading-progress [charOffset] for [bookId]
  /// (ADR-3 / sp-r7). Written ONCE on the exit-commit alongside the
  /// `updateCurrentPage` write — the monotonic confirmed position the next
  /// session restores so re-reads never lower progress (AC-R11). Distinct from
  /// [saveBookmark] (the peek-inclusive resume position).
  Future<void> saveConfirmedOffset(int bookId, int charOffset);
}
