import 'dart:convert';

import '../utils/date_x.dart';

/// Versioned JSON backup envelope + raw row DTOs for ReadLog's export/import.
///
/// This is the on-disk contract for the manual backup safety net (SP-10 /
/// AC-19). It is **framework-free** (pure Dart `Map`/`List`/`jsonEncode`) so it
/// can be unit-tested without Flutter and reused by the import recompute.
///
/// Design notes:
///  * The envelope carries a [schemaVersion] so a future schema change can be
///    detected and rejected/upgraded rather than silently mis-parsed. Importing
///    an unknown version throws [BackupVersionException] (TC-BAK-003).
///  * The DTOs ([BackupBook] / [BackupReadingEntry]) carry the **stored** row
///    fields verbatim, including the derived `currentPage` / `finishedAt` /
///    `pagesRead`. On import these derived fields are **not trusted** — the
///    service recomputes them from the raw `endPage` sequences via
///    `ProgressEngine` (TC-BAK-SVC-001). They are exported anyway so the file is
///    human-readable and a round-trip is lossless once recomputed.
///  * Parsing is strict: a missing/typed-wrong required field throws
///    [FormatException] (surfaced by the service as a typed failure — TC-BAK-004)
///    rather than silently coercing to a default that would corrupt history.

/// The current backup schema version written by [BackupModel.toJson].
const int kBackupSchemaVersion = 1;

/// Thrown when an imported backup's `schemaVersion` is not one this build can
/// read. The import is refused **before any DB mutation** (TC-BAK-003 /
/// SP-10 AC4), so an incompatible file can never corrupt existing data.
class BackupVersionException implements Exception {
  const BackupVersionException(this.foundVersion);

  /// The unsupported `schemaVersion` found in the file.
  final int foundVersion;

  /// A short, user-facing explanation (the cubit shows this directly).
  String get message => 'This backup was made by a different app version '
      '(format v$foundVersion, this app reads v$kBackupSchemaVersion). '
      'It cannot be imported.';

  @override
  String toString() => 'BackupVersionException: $message';
}

/// A single book row as stored, serialized verbatim.
///
/// `currentPage` / `finishedAt` are **derived** fields included for a lossless
/// round-trip; the import recomputes them from the entry `endPage`s rather than
/// trusting these values (TC-BAK-SVC-001).
class BackupBook {
  const BackupBook({
    required this.id,
    required this.title,
    required this.author,
    required this.totalPages,
    required this.startPage,
    required this.currentPage,
    required this.createdAt,
    required this.finishedAt,
  });

  /// Parses a [BackupBook] from a decoded JSON map. Throws [FormatException] on
  /// a missing/typed-wrong required field.
  factory BackupBook.fromJson(Map<String, dynamic> json) => BackupBook(
        id: _readInt(json, 'id'),
        title: _readString(json, 'title'),
        // author defaults to '' to mirror the DB default and tolerate older
        // hand-edited files; it is non-derived so trusting it is fine.
        author: _readString(json, 'author', orDefault: ''),
        totalPages: _readInt(json, 'totalPages'),
        startPage: _readInt(json, 'startPage', orDefault: 0),
        currentPage: _readInt(json, 'currentPage', orDefault: 0),
        createdAt: _readDateTime(json, 'createdAt'),
        finishedAt: _readDateTimeOrNull(json, 'finishedAt'),
      );

  final int id;
  final String title;
  final String author;
  final int totalPages;
  final int startPage;
  final int currentPage;
  final DateTime createdAt;
  final DateTime? finishedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'totalPages': totalPages,
        'startPage': startPage,
        'currentPage': currentPage,
        'createdAt': createdAt.toIso8601String(),
        'finishedAt': finishedAt?.toIso8601String(),
      };
}

/// A single reading-entry row as stored, serialized verbatim.
///
/// `pagesRead` is the stored delta; on import it is **recomputed** from the
/// `endPage` sequence (per book, ordered by date) rather than trusted
/// (TC-BAK-SVC-001).
class BackupReadingEntry {
  const BackupReadingEntry({
    required this.id,
    required this.bookId,
    required this.date,
    required this.endPage,
    required this.pagesRead,
    required this.updatedAt,
  });

  /// Parses a [BackupReadingEntry] from a decoded JSON map. Throws
  /// [FormatException] on a missing/typed-wrong required field.
  factory BackupReadingEntry.fromJson(Map<String, dynamic> json) =>
      BackupReadingEntry(
        id: _readInt(json, 'id'),
        bookId: _readInt(json, 'bookId'),
        date: _readCivilDate(json, 'date'),
        endPage: _readInt(json, 'endPage'),
        pagesRead: _readInt(json, 'pagesRead', orDefault: 0),
        updatedAt: _readDateTime(json, 'updatedAt'),
      );

  final int id;
  final int bookId;

  /// ISO `yyyy-MM-dd` civil date (matches `ReadingEntries.date`).
  final String date;
  final int endPage;
  final int pagesRead;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookId': bookId,
        'date': date,
        'endPage': endPage,
        'pagesRead': pagesRead,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

/// The complete backup payload: a versioned envelope wrapping all books and all
/// reading entries.
class BackupModel {
  const BackupModel({
    required this.schemaVersion,
    required this.exportedAt,
    required this.books,
    required this.readingEntries,
  });

  /// Builds a payload for export with the current [kBackupSchemaVersion] and
  /// [exportedAt] timestamp.
  BackupModel.export({
    required this.exportedAt,
    required this.books,
    required this.readingEntries,
  }) : schemaVersion = kBackupSchemaVersion;

  /// Parses and validates a [BackupModel] from a raw JSON string.
  ///
  /// Throws:
  ///  * [BackupVersionException] if `schemaVersion` is not [kBackupSchemaVersion]
  ///    (checked first, so an incompatible file is rejected up-front);
  ///  * [FormatException] if the JSON is malformed or a required field is
  ///    missing / the wrong type.
  factory BackupModel.fromJsonString(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('Backup file is not valid JSON.', error.source);
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }
    return BackupModel.fromJson(decoded);
  }

  /// Parses a [BackupModel] from an already-decoded JSON map.
  ///
  /// Validates [schemaVersion] **before** reading any rows, so an unknown
  /// version aborts with [BackupVersionException] without partial parsing.
  factory BackupModel.fromJson(Map<String, dynamic> json) {
    final version = _readInt(json, 'schemaVersion');
    if (version != kBackupSchemaVersion) {
      throw BackupVersionException(version);
    }
    return BackupModel(
      schemaVersion: version,
      exportedAt: _readDateTime(json, 'exportedAt'),
      books: _readList(json, 'books')
          .map((e) => BackupBook.fromJson(_asMap(e, 'books')))
          .toList(),
      readingEntries: _readList(json, 'readingEntries')
          .map((e) => BackupReadingEntry.fromJson(_asMap(e, 'readingEntries')))
          .toList(),
    );
  }

  /// The format version of this payload.
  final int schemaVersion;

  /// When the export was produced (informational; not used by the recompute).
  final DateTime exportedAt;

  final List<BackupBook> books;
  final List<BackupReadingEntry> readingEntries;

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'books': books.map((b) => b.toJson()).toList(),
        'readingEntries': readingEntries.map((e) => e.toJson()).toList(),
      };

  /// Serializes to a pretty-printed (2-space indented) JSON string so an
  /// exported file is human-readable.
  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

// ---- Strict typed readers ---------------------------------------------------
// Centralized so parsing fails loudly (FormatException) on bad input rather
// than silently coercing — a silent default here would corrupt restored
// history. `num` is accepted for ints so a JSON `60.0` still parses.

int _readInt(Map<String, dynamic> json, String key, {int? orDefault}) {
  final value = json[key];
  if (value == null) {
    if (orDefault != null) return orDefault;
    throw FormatException('Missing required integer field "$key".');
  }
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException(
    'Field "$key" must be a number, got ${value.runtimeType}.',
  );
}

String _readString(Map<String, dynamic> json, String key, {String? orDefault}) {
  final value = json[key];
  if (value == null) {
    if (orDefault != null) return orDefault;
    throw FormatException('Missing required string field "$key".');
  }
  if (value is String) return value;
  throw FormatException(
    'Field "$key" must be a string, got ${value.runtimeType}.',
  );
}

/// Reads a required ISO `yyyy-MM-dd` civil-date string, validating its shape via
/// [parseCivilDate] (the single civil-date validator) so a malformed `date`
/// can't be imported and then throw later on the stats read path (review M1).
/// The thrown [FormatException] is mapped to a friendly failure by the cubit,
/// and the version/shape check happens before any DB mutation.
String _readCivilDate(Map<String, dynamic> json, String key) {
  final value = _readString(json, key);
  try {
    parseCivilDate(value);
  } on FormatException {
    throw FormatException(
      'Field "$key" must be an ISO yyyy-MM-dd date, got "$value".',
      value,
    );
  }
  return value;
}

DateTime _readDateTime(Map<String, dynamic> json, String key) {
  final iso = _readString(json, key);
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) {
    throw FormatException('Field "$key" is not a valid ISO-8601 date.', iso);
  }
  return parsed;
}

DateTime? _readDateTimeOrNull(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('Field "$key" must be a string or null.');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('Field "$key" is not a valid ISO-8601 date.', value);
  }
  return parsed;
}

List<dynamic> _readList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) {
    throw FormatException('Missing required array field "$key".');
  }
  if (value is List) return value;
  throw FormatException(
    'Field "$key" must be an array, got ${value.runtimeType}.',
  );
}

Map<String, dynamic> _asMap(Object? value, String context) {
  if (value is Map<String, dynamic>) return value;
  throw FormatException('Each "$context" item must be a JSON object.');
}
