import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/utils/failures.dart';
import '../../../core/utils/id_generator.dart';

/// Owns the **on-disk lifecycle** of imported FB2 files: copying a picked file
/// into an **app-private** `books/` directory under a content-addressable-ish
/// `<uuid>.fb2` name, content-hashing it (sha256) for dedupe, resolving a stored
/// relative path back to an absolute one, and deleting idempotently (sp-r3).
///
/// Design for testability (micro-plan): the books directory and the id seam are
/// **injected**, never resolved inline — so unit tests pass a `Directory.systemTemp`
/// temp dir + the deterministic [FakeIdGenerator], and never touch a real device
/// path. Production wires the real `<appDocs>/books/` via [open].
///
/// The store never trusts the picked file's name — the on-disk name is always a
/// freshly-minted UUID, so two imports of identically-named files never collide
/// and a malicious name can never escape the sandbox (the only path component the
/// store writes is `<uuid>.fb2`).
class BookFileStore {
  /// Creates a store over an explicit [booksDir] using the [newId] seam to name
  /// stored files. Prefer [open] in production; this constructor is the test /
  /// DI seam (inject a temp dir + a deterministic id generator).
  BookFileStore({required Directory booksDir, required IdGenerator newId})
      : _booksDir = booksDir,
        _newId = newId;

  /// The app-private directory that holds imported `.fb2` files. Resolved once
  /// (it does not change for the life of the app sandbox); paths are stored
  /// **relative** to it so a moved sandbox still resolves.
  final Directory _booksDir;

  /// The id seam used to name stored files (`<uuid>.fb2`). The same seam used by
  /// the row's `uuid` is passed here so a file and its book share an id basis,
  /// but a fresh id is minted per `store` call (the file name need only be
  /// unique on disk).
  final IdGenerator _newId;

  /// The file extension every stored book carries (FB2-only — AC-R6).
  static const String _ext = '.fb2';

  /// The app-private `books/` directory itself — exposed so the backup v3 import
  /// can perform its **last-step atomic directory swap** (rename old → `books_old/`,
  /// the freshly-extracted tmp dir → `books/`, delete old) and the startup
  /// reconcile can inspect/clean the swap's sibling temp dirs (sp-r8 / C1). The
  /// store keeps owning resolve/read/store; the swap lives in the backup service.
  Directory get booksDir => _booksDir;

  /// Resolves the production store: `<appDocumentsDirectory>/books/`.
  ///
  /// Not called in unit tests (it needs `path_provider`'s platform channel) —
  /// tests use the default constructor with a temp dir.
  static Future<BookFileStore> open({IdGenerator newId = uuidV4}) async {
    final docs = await getApplicationDocumentsDirectory();
    final books = Directory(p.join(docs.path, 'books'));
    return BookFileStore(booksDir: books, newId: newId);
  }

  /// Copies [bytes] into `<booksDir>/<uuid>.fb2`, creating the directory if
  /// needed, and returns the **relative** path (the bare `<uuid>.fb2`, resolved
  /// against [_booksDir] by [resolve]) plus the file's **sha256** content hash.
  ///
  /// The hash is content-based (not path/name-based) so two copies of the same
  /// bytes hash identically (AC-R3 / TC-R3-FILE-002). The source file is never
  /// touched (TC-R3-FILE-001).
  Future<({String relPath, String hash})> store(List<int> bytes) async {
    await _ensureDir();
    final relPath = '${_newId()}$_ext';
    final file = File(p.join(_booksDir.path, relPath));
    await file.writeAsBytes(bytes, flush: true);
    return (relPath: relPath, hash: hashBytes(bytes));
  }

  /// The sha256 hex digest of [bytes] — the dedupe key (AC-R3). Pure + static so
  /// the repository can hash picked bytes during `previewImport` (before any
  /// copy) and pass the result to `store`/`commitImport` without re-hashing.
  static String hashBytes(List<int> bytes) => sha256.convert(bytes).toString();

  /// The absolute path of a stored file, resolving [relPath] against the books
  /// directory. Pure (no I/O) — use [exists]/[readBytes] to touch the disk.
  String resolve(String relPath) => p.join(_booksDir.path, relPath);

  /// Whether the file for [relPath] is present on disk.
  Future<bool> exists(String relPath) => File(resolve(relPath)).exists();

  /// Reads the stored file's bytes, surfacing a **typed** [BookFileMissingFailure]
  /// (never a raw `FileSystemException`) when the file was deleted out-of-band
  /// (TC-R3-FILE-005 / Eng 6C). Throws the failure so callers can map it to a
  /// `Result.failure` on the import/open path.
  Future<List<int>> readBytes(String relPath) async {
    final file = File(resolve(relPath));
    if (!await file.exists()) {
      throw BookFileMissingFailure.forPath(relPath);
    }
    try {
      return await file.readAsBytes();
    } on FileSystemException catch (e) {
      // A race (deleted between the check and the read) or a permission error —
      // still degrade to the typed missing-file failure, never a raw I/O error.
      throw BookFileMissingFailure.forPath(relPath, cause: e);
    }
  }

  /// Deletes the file for [relPath] if it exists. **Idempotent**: deleting an
  /// already-gone file is a no-op (no throw), so the delete-then-file-removal
  /// path and a double-delete are both safe (TC-R3-FILE-004 / TC-R3-IMPORT-006).
  Future<void> delete(String relPath) async {
    final file = File(resolve(relPath));
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Creates the books directory (recursively) if it is not yet present.
  Future<void> _ensureDir() async {
    if (!await _booksDir.exists()) {
      await _booksDir.create(recursive: true);
    }
  }
}
