import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import '../utils/failures.dart';

/// Reads/writes the **backup v3 zip** — the on-disk container for a backup
/// (ADR-8 / sp-r8). A backup zip holds:
///  * `backup.json` — the schema-driven [DatabaseSnapshot] manifest;
///  * `books/<key>.fb2` — the raw imported FB2 files (key = the book's stored
///    `filePath`, i.e. `<uuid>.fb2`). **Covers are NOT bundled** — they are
///    derivable (re-extracted from the FB2 on import), so the zip stays lean.
///
/// Pure transport: it neither parses the manifest nor touches the DB. The
/// service composes it with [DatabaseSnapshot] + `BookFileStore`.
///
/// ## Zip-slip safety (1E / 5D / TC-R8-ZIP-003)
/// On [extractBooksTo] every entry name is **sanitized before any write**: an
/// absolute path, a Windows drive/UNC path, or any `..` traversal segment is
/// rejected with a typed [BackupFailure] — so a malicious zip can never write a
/// file outside the destination directory. Only well-formed entries **under**
/// `books/` are extracted (an unexpected top-level entry is ignored, not fatal —
/// TC-R8-ZIP-004); the `backup.json` manifest is read separately via [readManifest].
class BackupArchive {
  const BackupArchive._();

  /// The manifest entry name inside the zip.
  static const String manifestEntry = 'backup.json';

  /// The directory prefix (inside the zip) under which book files live.
  static const String booksPrefix = 'books/';

  // ---- Write ----------------------------------------------------------------

  /// Encodes a backup zip from the [manifestJson] string and the [bookFiles]
  /// (entry name → raw bytes; the entry name is the book's stored `filePath`,
  /// e.g. `uuid-1.fb2`). Returns the zip bytes (the service writes them to a temp
  /// file and hands that to the OS share sheet).
  static Uint8List write({
    required String manifestJson,
    required Map<String, List<int>> bookFiles,
  }) {
    final archive = Archive()
      ..addFile(ArchiveFile.string(manifestEntry, manifestJson));
    for (final entry in bookFiles.entries) {
      // Store each book under `books/<filePath>`; the basename keeps the entry
      // path flat + traversal-free on the WRITE side too.
      final name = '$booksPrefix${p.basename(entry.key)}';
      archive.addFile(ArchiveFile.bytes(name, entry.value));
    }
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  // ---- Read -----------------------------------------------------------------

  /// Decodes [zipBytes] into an in-memory [Archive]. Throws a typed
  /// [BackupFailure] (never a raw archive error) when the bytes are not a valid
  /// zip — so a corrupt file fails loudly before any mutation (TC-R8-SVC-009).
  ///
  /// The `archive` decoder is lenient: it returns an **empty** [Archive] for
  /// bytes that aren't a zip rather than throwing. We treat an empty archive as
  /// invalid too (a real backup always carries at least [manifestEntry]), so a
  /// non-zip blob is rejected here regardless of the decoder's leniency.
  static Archive decode(List<int> zipBytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (error) {
      throw BackupFailure(
        'That file is not a valid ReadLog backup.',
        cause: error,
      );
    }
    if (archive.isEmpty) {
      throw const BackupFailure('That file is not a valid ReadLog backup.');
    }
    return archive;
  }

  /// Reads the `backup.json` manifest string from a decoded [archive]. Throws a
  /// typed [BackupFailure] when the manifest entry is absent (a zip that isn't a
  /// ReadLog backup).
  static String readManifest(Archive archive) {
    for (final file in archive.files) {
      if (file.isFile && file.name == manifestEntry) {
        // Decode as UTF-8 so multi-byte titles/authors survive the round-trip
        // (the manifest is written via ArchiveFile.string, which utf8-encodes).
        return utf8.decode(file.readBytes() ?? const []);
      }
    }
    throw const BackupFailure(
      'That file is not a valid ReadLog backup (no backup.json).',
    );
  }

  /// Extracts every `books/<name>.fb2` entry of [archive] into [destDir]
  /// (creating it), returning the map of sanitized **basename → absolute path**
  /// of each written file. The manifest entry and any non-`books/` top-level
  /// entry are skipped (TC-R8-ZIP-004).
  ///
  /// **Zip-slip guard (TC-R8-ZIP-003):** each entry name is validated *before*
  /// writing — an absolute path, a drive/UNC path, or any `..` segment throws a
  /// typed [BackupFailure] and writes nothing further; the final resolved path is
  /// re-checked to be inside [destDir] as defence-in-depth.
  static Future<Map<String, String>> extractBooksTo(
    Archive archive,
    Directory destDir,
  ) async {
    await destDir.create(recursive: true);
    final destPath = destDir.absolute.path;
    final written = <String, String>{};

    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name;
      if (name == manifestEntry) continue;
      // Only entries under `books/` are book files; ignore anything else safely.
      if (!name.startsWith(booksPrefix)) continue;

      final inner = name.substring(booksPrefix.length);
      _assertSafeEntry(name, inner);

      final base = p.basename(inner);
      final target = p.join(destPath, base);
      // Defence-in-depth: the resolved target must stay inside destDir.
      if (!p.isWithin(destPath, target) && p.normalize(target) != destPath) {
        throw BackupFailure(
          'Backup contains an unsafe file path and was rejected.',
          cause: name,
        );
      }
      final out = File(target);
      await out.writeAsBytes(file.readBytes() ?? const [], flush: true);
      written[base] = target;
    }
    return written;
  }

  /// Rejects a zip entry whose path could escape the extraction directory
  /// (zip-slip): an absolute path, a Windows drive/UNC root, or any `..`
  /// traversal segment. Throws a typed [BackupFailure] carrying the offending
  /// entry on [Failure.cause] (never surfaced to the user).
  static void _assertSafeEntry(String fullEntry, String inner) {
    final normalized = inner.replaceAll('\\', '/');
    final segments = normalized.split('/');
    final unsafe = inner.isEmpty ||
        p.isAbsolute(inner) ||
        p.isAbsolute(normalized) ||
        normalized.startsWith('/') ||
        // Windows drive (`C:`) or UNC (`\\host`) roots.
        RegExp(r'^[a-zA-Z]:').hasMatch(normalized) ||
        segments.contains('..');
    if (unsafe) {
      throw BackupFailure(
        'Backup contains an unsafe file path and was rejected.',
        cause: fullEntry,
      );
    }
  }
}
