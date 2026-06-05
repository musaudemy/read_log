import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/fb2/fb2_document.dart';

/// Owns the on-disk lifecycle of extracted **cover images** (sp-r5).
///
/// Covers are NOT a schema concern (the parent plan resolves cover handling
/// "with no schema change"): the FB2's `<coverpage>` binary is extracted once at
/// import and cached to an app-private `covers/` directory, keyed by the book's
/// **uuid** (so a cover survives a row-id change on backup/restore, and the
/// library card can load it by uuid without re-parsing the whole `.fb2`).
///
/// The library card reads [coverFile] / [readCover]; a `null` result means the
/// book has no cover and the card renders the typographic [BookCoverPlaceholder]
/// (design-spec A.3) — never a broken-image glyph.
///
/// Mirrors `BookFileStore`'s testability discipline: the covers directory is
/// **injected**, never resolved inline, so unit tests pass a `systemTemp` dir and
/// never touch `path_provider`. Production wires `<appDocs>/covers/` via [open].
class CoverStore {
  /// Creates a store over an explicit [coversDir]. Prefer [open] in production;
  /// this constructor is the test / DI seam (inject a temp dir).
  CoverStore({required Directory coversDir}) : _coversDir = coversDir;

  /// The app-private directory holding extracted cover images, named
  /// `<uuid>.img` (the bytes are the raw FB2 binary — JPEG/PNG; `Image.memory`
  /// decodes by content, so the extension is intentionally format-agnostic).
  final Directory _coversDir;

  static const String _ext = '.img';

  /// Resolves the production store: `<appDocumentsDirectory>/covers/`.
  ///
  /// Not called in unit tests (needs `path_provider`'s platform channel) —
  /// tests use the default constructor with a temp dir.
  static Future<CoverStore> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final covers = Directory(p.join(docs.path, 'covers'));
    return CoverStore(coversDir: covers);
  }

  /// Absolute path of a book's cached cover (pure — no I/O).
  String _pathFor(String uuid) => p.join(_coversDir.path, '$uuid$_ext');

  /// Extracts the `<coverpage>` binary from [doc] and caches it under [uuid].
  ///
  /// A no-op when the document ships no resolvable cover ([Fb2Document.coverId]
  /// is null) — the card then falls back to the placeholder. Returns whether a
  /// cover was written. Failures to write are swallowed (a missing cover is a
  /// cosmetic degrade, never an import-blocking error).
  Future<bool> extractFromDocument(String uuid, Fb2Document doc) async {
    final coverId = doc.coverId;
    if (coverId == null) return false;
    final bytes = doc.binaries[coverId];
    if (bytes == null || bytes.isEmpty) return false;
    try {
      await _ensureDir();
      await File(_pathFor(uuid)).writeAsBytes(bytes, flush: true);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Caches raw cover [bytes] under [uuid] (the restore path, where the cover is
  /// re-extracted from the restored `.fb2`). Returns whether bytes were written.
  Future<bool> putCover(String uuid, Uint8List bytes) async {
    if (bytes.isEmpty) return false;
    try {
      await _ensureDir();
      await File(_pathFor(uuid)).writeAsBytes(bytes, flush: true);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// The cached cover [File] for [uuid] if it exists on disk, else `null`. The
  /// card uses this with `Image.file` so decoding is lazy + `cacheWidth`-capped
  /// by the widget (the design-spec's bounded-memory discipline).
  Future<File?> coverFile(String uuid) async {
    final file = File(_pathFor(uuid));
    return await file.exists() ? file : null;
  }

  /// Reads a cached cover's bytes for [uuid], or `null` if none is cached.
  Future<Uint8List?> readCover(String uuid) async {
    final file = await coverFile(uuid);
    if (file == null) return null;
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  /// Deletes a book's cached cover if present. **Idempotent** (no throw when the
  /// cover was never cached / already removed) — called from the delete path.
  Future<void> delete(String uuid) async {
    final file = File(_pathFor(uuid));
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _ensureDir() async {
    if (!await _coversDir.exists()) {
      await _coversDir.create(recursive: true);
    }
  }
}
