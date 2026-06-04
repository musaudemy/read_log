import 'dart:convert';

import '../../features/habits/domain/habit.dart';
import '../utils/date_x.dart';
import '../utils/hhmm.dart';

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
///
/// ## v2 (Habits + Reminders — SP-H5 / ACH-10)
/// The envelope is **v2**: it adds a top-level [BackupModel.habits] list
/// ([BackupHabit] DTOs) and three per-book fields ([BackupBook.reminderEnabled],
/// [BackupBook.reminderTime], [BackupBook.categoryId]); [BackupHabit] likewise
/// carries a nullable `categoryId` (the forward category hook — always `null`
/// this iteration). Reads are **backward-compatible**: a **v1** file (no
/// `habits` key, books without reminder/category fields) imports cleanly —
/// `habits` becomes `[]`, reminders default off and `categoryId` null (via
/// `orDefault: null`). Only a version **> [kBackupSchemaVersion]** is rejected
/// (TC-HBAK-003/004/005). The habit `type` reuses the single
/// [HabitType.fromStorage] mapping and `reminderTime` the single [isValidHhmm]
/// validator — no second parser (Eng Q-3/Q-4).

/// The current backup schema version written by [BackupModel.toJson].
const int kBackupSchemaVersion = 2;

/// The oldest schema version this build can still **read** (import). Versions
/// in `[_kMinReadableVersion, kBackupSchemaVersion]` are accepted; a higher
/// version is refused with [BackupVersionException] (forward files can't be
/// trusted), an older-than-min one likewise (none exists below v1).
const int _kMinReadableVersion = 1;

/// Thrown when an imported backup's `schemaVersion` is not one this build can
/// read. The import is refused **before any DB mutation** (TC-BAK-003 /
/// SP-10 AC4), so an incompatible file can never corrupt existing data.
class BackupVersionException implements Exception {
  const BackupVersionException(this.foundVersion);

  /// The unsupported `schemaVersion` found in the file.
  final int foundVersion;

  /// A short, user-facing explanation (the cubit shows this directly).
  String get message => 'This backup was made by a newer app version '
      '(format v$foundVersion, this app reads up to v$kBackupSchemaVersion). '
      'It cannot be imported.';

  @override
  String toString() => 'BackupVersionException: $message';
}

/// A single book row as stored, serialized verbatim.
///
/// `currentPage` / `finishedAt` are **derived** fields included for a lossless
/// round-trip; the import recomputes them from the entry `endPage`s rather than
/// trusting these values (TC-BAK-SVC-001).
///
/// v2 adds the per-book reminder settings ([reminderEnabled] / [reminderTime])
/// and the forward category hook ([categoryId]). All three are **back-readable**:
/// a v1 file omits them, so they default to off / null (TC-HBAK-005/007). When
/// [reminderEnabled] is false the [reminderTime] is normalized to `null` so the
/// two never disagree (mirrors the DB write discipline).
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
    this.reminderEnabled = false,
    this.reminderTime,
    this.categoryId,
  });

  /// Parses a [BackupBook] from a decoded JSON map. Throws [FormatException] on
  /// a missing/typed-wrong required field.
  factory BackupBook.fromJson(Map<String, dynamic> json) {
    final reminderEnabled =
        _readBool(json, 'reminderEnabled', orDefault: false);
    // Read the time strictly (a present bad HH:mm → FormatException, reusing the
    // shared validator — TC-HBAK-006b); then normalize to null when disabled so
    // the two columns never disagree on import.
    final reminderTime = _readHhmmOrNull(json, 'reminderTime');
    return BackupBook(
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
      reminderEnabled: reminderEnabled,
      reminderTime: reminderEnabled ? reminderTime : null,
      // Forward category hook: absent (v1) or null tolerated via orDefault.
      categoryId: _readIntOrNull(json, 'categoryId'),
    );
  }

  final int id;
  final String title;
  final String author;
  final int totalPages;
  final int startPage;
  final int currentPage;
  final DateTime createdAt;
  final DateTime? finishedAt;

  /// Whether a daily reading reminder is scheduled for this book.
  final bool reminderEnabled;

  /// The reminder fire time as canonical `HH:mm`; `null` when disabled.
  final String? reminderTime;

  /// Forward-compatible category hook (always `null` this iteration).
  final int? categoryId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'totalPages': totalPages,
        'startPage': startPage,
        'currentPage': currentPage,
        'createdAt': createdAt.toIso8601String(),
        'finishedAt': finishedAt?.toIso8601String(),
        'reminderEnabled': reminderEnabled,
        // Persist null when disabled so an exported file mirrors the DB invariant.
        'reminderTime': reminderEnabled ? reminderTime : null,
        'categoryId': categoryId,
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

/// A single habit (reading **goal**) row as stored, serialized verbatim (v2 —
/// SP-H5 / ACH-10).
///
/// Unlike [BackupBook] / [BackupReadingEntry], a habit carries **no derived
/// fields**: its daily ✓/✗ grid + streak derive from the (recomputed)
/// `ReadingEntries`, so the import inserts the habit row exactly as written
/// (TC-HBAK-SVC-006). Parsing is strict and reuses the **single**
/// [HabitType.fromStorage] mapping (a bad `type` → [FormatException], shared
/// with TC-HENG-MAP-005); a `count` habit must carry `targetPages >= 1`
/// (TC-HBAK-006a/006c). `categoryId` is the forward category hook (null this
/// iteration), tolerated absent or null (TC-HBAK-007).
class BackupHabit {
  const BackupHabit({
    required this.id,
    required this.name,
    required this.type,
    required this.createdAt,
    this.targetPages,
    this.archivedAt,
    this.sortOrder = 0,
    this.categoryId,
  });

  /// Parses a [BackupHabit] from a decoded JSON map. Throws [FormatException] on
  /// a missing/typed-wrong required field, an unknown `type`, or a `count` habit
  /// whose `targetPages` is missing / `< 1`.
  factory BackupHabit.fromJson(Map<String, dynamic> json) {
    // Reuse the one storage mapping — no second parser (Eng Q-4). An unknown
    // token throws FormatException (TC-HBAK-006a), matching the strict-reader
    // contract used everywhere else here.
    final type = HabitType.fromStorage(_readString(json, 'type'));
    final targetPages = _readIntOrNull(json, 'targetPages');
    // Enforce the same shape the form/repo guarantee: count ⇒ target ≥ 1, so a
    // hand-edited file can't restore an illegal goal (TC-HBAK-006c).
    if (type == HabitType.count && (targetPages == null || targetPages < 1)) {
      throw const FormatException(
        'A count habit requires "targetPages" >= 1.',
      );
    }
    return BackupHabit(
      id: _readInt(json, 'id'),
      name: _readString(json, 'name'),
      type: type,
      targetPages: targetPages,
      createdAt: _readDateTime(json, 'createdAt'),
      archivedAt: _readDateTimeOrNull(json, 'archivedAt'),
      sortOrder: _readInt(json, 'sortOrder', orDefault: 0),
      categoryId: _readIntOrNull(json, 'categoryId'),
    );
  }

  final int id;
  final String name;
  final HabitType type;

  /// Daily page target — required (`>= 1`) for [HabitType.count]; `null` for
  /// [HabitType.yesno].
  final int? targetPages;
  final DateTime createdAt;

  /// Soft-archive instant; `null` while active.
  final DateTime? archivedAt;
  final int sortOrder;

  /// Forward-compatible category hook (always `null` this iteration).
  final int? categoryId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        // Single storage mapping (round-trips with fromStorage).
        'type': type.toStorage(),
        'targetPages': targetPages,
        'createdAt': createdAt.toIso8601String(),
        'archivedAt': archivedAt?.toIso8601String(),
        'sortOrder': sortOrder,
        'categoryId': categoryId,
      };
}

/// The complete backup payload: a versioned envelope wrapping all books, all
/// reading entries and (v2) all habits.
class BackupModel {
  const BackupModel({
    required this.schemaVersion,
    required this.exportedAt,
    required this.books,
    required this.readingEntries,
    this.habits = const [],
  });

  /// Builds a payload for export with the current [kBackupSchemaVersion] and
  /// [exportedAt] timestamp.
  BackupModel.export({
    required this.exportedAt,
    required this.books,
    required this.readingEntries,
    this.habits = const [],
  }) : schemaVersion = kBackupSchemaVersion;

  /// Parses and validates a [BackupModel] from a raw JSON string.
  ///
  /// Throws:
  ///  * [BackupVersionException] if `schemaVersion` is outside the readable
  ///    range `[1, kBackupSchemaVersion]` (checked first, so an incompatible
  ///    file is rejected up-front);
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
  /// Validates [schemaVersion] **before** reading any rows, so an out-of-range
  /// version aborts with [BackupVersionException] without partial parsing. A
  /// version in `[1, kBackupSchemaVersion]` is read; a **v1** file (no `habits`
  /// key, books without reminder/category fields) imports cleanly — `habits`
  /// becomes `[]` and the new book fields default off / null (TC-HBAK-005).
  factory BackupModel.fromJson(Map<String, dynamic> json) {
    final version = _readInt(json, 'schemaVersion');
    if (version < _kMinReadableVersion || version > kBackupSchemaVersion) {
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
      // Backward read: a v1 file has no `habits` key ⇒ empty list (not an
      // error). A v2 file with a present-but-malformed habit still throws.
      habits: _readListOrEmpty(json, 'habits')
          .map((e) => BackupHabit.fromJson(_asMap(e, 'habits')))
          .toList(),
    );
  }

  /// The format version of this payload.
  final int schemaVersion;

  /// When the export was produced (informational; not used by the recompute).
  final DateTime exportedAt;

  final List<BackupBook> books;
  final List<BackupReadingEntry> readingEntries;

  /// All habit (goal) rows (v2). Empty for a v1 file (TC-HBAK-005).
  final List<BackupHabit> habits;

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'books': books.map((b) => b.toJson()).toList(),
        'readingEntries': readingEntries.map((e) => e.toJson()).toList(),
        'habits': habits.map((h) => h.toJson()).toList(),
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

/// Reads an **optional** integer: `null`/absent ⇒ `null` (the forward-hook
/// `categoryId` and the nullable `targetPages` use this), but a present
/// wrong-typed value still throws (TC-HBAK-007 tolerates null/absent only).
int? _readIntOrNull(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException(
    'Field "$key" must be a number or null, got ${value.runtimeType}.',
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

/// Reads an optional boolean (the v2 `reminderEnabled`): `null`/absent ⇒
/// [orDefault] so a v1 file (no key) reads as disabled (TC-HBAK-005); a present
/// non-bool throws.
bool _readBool(
  Map<String, dynamic> json,
  String key, {
  required bool orDefault,
}) {
  final value = json[key];
  if (value == null) return orDefault;
  if (value is bool) return value;
  throw FormatException(
    'Field "$key" must be a boolean, got ${value.runtimeType}.',
  );
}

/// Reads an optional canonical `HH:mm` string: `null`/absent ⇒ `null` (a v1
/// file or a disabled reminder); a present value is validated by the **single**
/// shared [isValidHhmm] validator, so a bad `HH:mm` (e.g. `"8am"`) throws
/// [FormatException] (TC-HBAK-006b — no second time parser, Eng Q-3).
String? _readHhmmOrNull(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException(
      'Field "$key" must be a string or null, got ${value.runtimeType}.',
    );
  }
  if (!isValidHhmm(value)) {
    throw FormatException('Field "$key" must be a canonical HH:mm.', value);
  }
  return value;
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

/// Reads an **optional** array: `null`/absent ⇒ `const []` (the v2 `habits`
/// list is absent in a v1 file — TC-HBAK-005); a present non-array still throws.
List<dynamic> _readListOrEmpty(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return const [];
  if (value is List) return value;
  throw FormatException(
    'Field "$key" must be an array, got ${value.runtimeType}.',
  );
}

Map<String, dynamic> _asMap(Object? value, String context) {
  if (value is Map<String, dynamic>) return value;
  throw FormatException('Each "$context" item must be a JSON object.');
}
