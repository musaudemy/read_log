import 'dart:convert';

import 'package:drift/drift.dart';

/// A **fully-generic, schema-driven** snapshot of the ReadLog database — the
/// version-tagged manifest at the heart of backup v3 (ADR-8 / D-D, the user's
/// "fully-generic snapshot" decision). It replaces the curated v2 `BackupModel`
/// envelope outright (no back-compat — no real backups exist).
///
/// ## Why generic
/// The snapshot is built by **introspecting the live Drift schema**
/// ([GeneratedDatabase.allTables]) and dumping *every* table's *every* column —
/// so a future column or table flows through with **no backup-code change**
/// (TC-R8-SNAP-002). The only exceptions are the explicit [denylistedColumns]:
/// device-local fields that must never travel between devices (the per-book
/// **reminders**, 5C / TC-R8-SNAP-003). A `schemaVersion`-tag (the DB's own
/// [GeneratedDatabase.schemaVersion]) lets the import reject a **newer** backup
/// before any mutation (TC-R8-SVC-003).
///
/// ## Why the import still recomputes
/// Eng's caveat about generic snapshots — that the *import* side can't be generic
/// because the derived progress (`pagesRead`/`currentPage`/`finishedAt`) must be
/// table-aware — is handled by a **post-restore recompute** (`ProgressEngine.
/// recomputeBook`) in `backup_service.dart`, NOT here. This file's job is purely
/// the lossless, schema-shaped *transport*: it dumps the raw rows (including the
/// derived columns, so the file is human-readable + round-trips) and the import
/// overwrites the derived columns from the raw `endPage` sequence. The file's
/// derived values are never trusted (TC-R8-SVC-002).
///
/// ## On-disk shape (`backup.json`)
/// ```json
/// {
///   "formatVersion": 3,
///   "schemaVersion": 3,
///   "exportedAt": "2026-06-05T09:00:00.000",
///   "tables": {
///     "books":           [ { "id": 1, "title": "…", … }, … ],
///     "reading_entries": [ { … }, … ],
///     "habits":          [ … ],
///     "reader_settings": [ … ]
///   }
/// }
/// ```
/// Per-column JSON encoding is by the column's [DriftSqlType]: int/bigInt →
/// number, bool → bool, double → number, string → string, `dateTime` → ISO-8601
/// string, `blob` → base64 string; SQL `NULL` → JSON `null`. Reads are **strict**
/// (a present-but-wrong-typed value throws [FormatException]) so a corrupt file
/// fails loudly rather than silently corrupting restored history (the same
/// loud-failure discipline the v2 readers had).
class DatabaseSnapshot {
  const DatabaseSnapshot({
    required this.formatVersion,
    required this.schemaVersion,
    required this.exportedAt,
    required this.tables,
    Map<String, Set<String>> coveredColumns = const {},
  }) : _coveredColumns = coveredColumns;

  /// The backup *format* version written by [build]. Distinct from
  /// [schemaVersion]: the format is the manifest layout; the schema is the DB.
  /// Bumped only if the manifest shape itself changes. Always [currentFormatVersion]
  /// on export.
  final int formatVersion;

  /// The DB schema version this snapshot was taken from (the live
  /// [GeneratedDatabase.schemaVersion]). The import rejects a snapshot whose
  /// [schemaVersion] is **greater** than the running app's — a newer backup
  /// can't be trusted (TC-R8-SVC-003).
  final int schemaVersion;

  /// When the export was produced (informational; not used by the recompute).
  final DateTime exportedAt;

  /// Per-table rows: table SQL name → list of column-name → JSON-value maps.
  /// Insertion order is the table order from [GeneratedDatabase.allTables]
  /// (parents before children — the FK insert order the import relies on).
  final Map<String, List<Map<String, Object?>>> tables;

  /// Per-table set of columns the dump is contractually expected to carry,
  /// captured at [build] time directly from the **live schema** (each table's
  /// `$columns` minus the denylist) — so it is the full column set **even for a
  /// table that held zero rows**. [coveredColumns] reads this so the schema-
  /// coverage guard (TC-R8-SNAP-004) never depends on a present row (M-3): a
  /// row-keys-derived coverage set would be empty for an empty table and let a
  /// new column slip through silently. Empty for a parsed snapshot (no live
  /// schema is available), where [coveredColumns] falls back to the dumped keys.
  final Map<String, Set<String>> _coveredColumns;

  /// The current backup *format* version.
  static const int currentFormatVersion = 3;

  /// Columns that are **never** snapshotted (the denylist): per-book reminders
  /// are device-local (a restore on another device must NOT carry them; reminders
  /// default off and are re-armed by the user — 5C / TC-R8-SNAP-003). Keyed by
  /// `<tableSqlName>.<columnSqlName>`.
  ///
  /// The schema-coverage guard test (TC-R8-SNAP-004) asserts every live column is
  /// **either** in the snapshot **or** in this set — so a future field can never
  /// be silently dropped.
  static const Set<String> denylistedColumns = {
    'books.reminder_enabled',
    'books.reminder_time',
  };

  /// Whether `<tableName>.<columnName>` is on the [denylistedColumns].
  static bool isDenylisted(String tableName, String columnName) =>
      denylistedColumns.contains('$tableName.$columnName');

  // ---- Build (export) -------------------------------------------------------

  /// Builds a snapshot of [db] by introspecting its schema and dumping every
  /// table's every (non-denylisted) column. [exportedAt] stamps the manifest.
  ///
  /// Generic: iterates [GeneratedDatabase.allTables] and, per table, runs a
  /// `SELECT *` and reads each column by its [DriftSqlType]. A new column/table
  /// is picked up automatically (TC-R8-SNAP-001/002).
  static Future<DatabaseSnapshot> build(
    GeneratedDatabase db, {
    required DateTime exportedAt,
  }) async {
    final tables = <String, List<Map<String, Object?>>>{};
    final covered = <String, Set<String>>{};
    for (final table in db.allTables) {
      final name = table.actualTableName;
      // Keep only the columns we snapshot (drop the denylist) — and remember
      // their type so we read each value with the right SQL type.
      final columns = [
        for (final c in table.$columns)
          if (!isDenylisted(name, c.$name)) c,
      ];
      // Record the covered column set from the LIVE SCHEMA — present even when
      // the table holds zero rows (M-3 / the schema-coverage guard).
      covered[name] = {for (final c in columns) c.$name};
      final rows = await db
          .customSelect('SELECT * FROM "$name"', readsFrom: {table}).get();
      tables[name] = [
        for (final row in rows)
          {
            for (final col in columns) col.$name: _columnToJson(row, col),
          },
      ];
    }
    return DatabaseSnapshot(
      formatVersion: currentFormatVersion,
      schemaVersion: db.schemaVersion,
      exportedAt: exportedAt,
      tables: tables,
      coveredColumns: covered,
    );
  }

  /// The columns the snapshot is contractually expected to carry for
  /// [tableName] — captured from the **live schema** at [build] time (so it is
  /// the full non-denylist column set even for a table that held zero rows;
  /// M-3). For a parsed snapshot (no live schema), falls back to the union of
  /// keys actually present across the dumped rows.
  Set<String> coveredColumns(String tableName) {
    final recorded = _coveredColumns[tableName];
    if (recorded != null) return recorded;
    return {
      for (final row in rowsFor(tableName)) ...row.keys,
    };
  }

  /// The manifest as a pretty-printed JSON string (human-readable file).
  String toPrettyJson() =>
      const JsonEncoder.withIndent('  ').convert(_toJsonMap());

  Map<String, Object?> _toJsonMap() => {
        'formatVersion': formatVersion,
        'schemaVersion': schemaVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'tables': {
          for (final entry in tables.entries) entry.key: entry.value,
        },
      };

  // ---- Parse (import) -------------------------------------------------------

  /// Parses + validates a snapshot from a raw `backup.json` [source] string.
  ///
  /// Validation happens **before any DB/file mutation** (the service calls this
  /// up-front): malformed JSON or a missing/wrong-typed required field throws
  /// [FormatException]; the service maps it to a friendly failure. The
  /// schema-version *range* check is the service's job (it owns the
  /// [BackupVersionException]) so this parser stays pure-shape.
  factory DatabaseSnapshot.fromJsonString(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException('Backup manifest is not valid JSON.', error.source);
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup manifest must be a JSON object.');
    }
    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const FormatException(
        'Backup manifest "tables" must be an object.',
      );
    }
    final tables = <String, List<Map<String, Object?>>>{};
    for (final entry in rawTables.entries) {
      final value = entry.value;
      if (value is! List) {
        throw FormatException(
          'Table "${entry.key}" must be a JSON array of rows.',
        );
      }
      tables[entry.key] = [
        for (final row in value)
          if (row is Map<String, dynamic>)
            row
          else
            throw FormatException(
              'Each row of table "${entry.key}" must be a JSON object.',
            ),
      ];
    }
    return DatabaseSnapshot(
      formatVersion: _readInt(decoded, 'formatVersion'),
      schemaVersion: _readInt(decoded, 'schemaVersion'),
      exportedAt: _readDateTime(decoded, 'exportedAt'),
      tables: tables,
    );
  }

  /// The rows for [tableName], or an empty list if the table is absent (a forward
  /// snapshot may carry a table this build doesn't restore; the service decides
  /// which tables it knows how to insert).
  List<Map<String, Object?>> rowsFor(String tableName) =>
      tables[tableName] ?? const [];

  // ---- Generic per-column codec --------------------------------------------

  /// Reads [col] from [row] and converts it to a JSON-safe value by the column's
  /// [DriftSqlType]: a SQL `NULL` → `null`; `dateTime` → ISO-8601 string; `blob`
  /// → base64 string; everything else (int/bigInt/bool/double/string) → its
  /// natural JSON scalar.
  static Object? _columnToJson(QueryRow row, GeneratedColumn<Object> col) {
    final type = col.type;
    if (type is! DriftSqlType) return row.data[col.$name];
    switch (type) {
      case DriftSqlType.dateTime:
        final v = row.readNullableWithType<DateTime>(
          DriftSqlType.dateTime,
          col.$name,
        );
        return v?.toIso8601String();
      case DriftSqlType.blob:
        final v = row.data[col.$name];
        if (v == null) return null;
        if (v is List<int>) return base64Encode(v);
        return v;
      case DriftSqlType.bigInt:
        final v =
            row.readNullableWithType<BigInt>(DriftSqlType.bigInt, col.$name);
        return v?.toString();
      case DriftSqlType.bool:
        return row.readNullableWithType<bool>(DriftSqlType.bool, col.$name);
      case DriftSqlType.int:
        return row.readNullableWithType<int>(DriftSqlType.int, col.$name);
      case DriftSqlType.double:
        return row.readNullableWithType<double>(DriftSqlType.double, col.$name);
      case DriftSqlType.string:
        return row.readNullableWithType<String>(DriftSqlType.string, col.$name);
      case DriftSqlType.any:
        return row.data[col.$name];
    }
  }

  /// Builds the typed [Variable] for [col] from a snapshot JSON [value], so the
  /// import can INSERT it back with the column's SQL type. Strict: a present
  /// value of the wrong JSON type throws [FormatException] (loud failure).
  static Variable<Object> variableFor(
    GeneratedColumn<Object> col,
    Object? value,
  ) {
    final type = col.type;
    if (type is! DriftSqlType) return Variable<Object>(value);
    switch (type) {
      case DriftSqlType.dateTime:
        if (value == null) return const Variable<DateTime>(null);
        if (value is! String) {
          throw FormatException(
            'Column "${col.$name}" must be an ISO date string.',
          );
        }
        final parsed = DateTime.tryParse(value);
        if (parsed == null) {
          throw FormatException(
            'Column "${col.$name}" is not a valid ISO date: "$value".',
          );
        }
        return Variable<DateTime>(parsed);
      case DriftSqlType.blob:
        if (value == null) return const Variable<Uint8List>(null);
        if (value is! String) {
          throw FormatException('Column "${col.$name}" must be base64.');
        }
        return Variable<Uint8List>(base64Decode(value));
      case DriftSqlType.bigInt:
        if (value == null) return const Variable<BigInt>(null);
        final parsed = value is String
            ? BigInt.tryParse(value)
            : (value is num ? BigInt.from(value) : null);
        if (parsed == null) {
          throw FormatException('Column "${col.$name}" must be an integer.');
        }
        return Variable<BigInt>(parsed);
      case DriftSqlType.bool:
        if (value == null) return const Variable<bool>(null);
        if (value is bool) return Variable<bool>(value);
        // Tolerate the SQLite 0/1 a hand-edited file might carry.
        if (value is num) return Variable<bool>(value != 0);
        throw FormatException('Column "${col.$name}" must be a boolean.');
      case DriftSqlType.int:
        if (value == null) return const Variable<int>(null);
        if (value is int) return Variable<int>(value);
        if (value is num) return Variable<int>(value.toInt());
        throw FormatException('Column "${col.$name}" must be a number.');
      case DriftSqlType.double:
        if (value == null) return const Variable<double>(null);
        if (value is num) return Variable<double>(value.toDouble());
        throw FormatException('Column "${col.$name}" must be a number.');
      case DriftSqlType.string:
        if (value == null) return const Variable<String>(null);
        if (value is String) return Variable<String>(value);
        throw FormatException('Column "${col.$name}" must be a string.');
      case DriftSqlType.any:
        return Variable<Object>(value);
    }
  }

  // ---- Strict typed readers (mirror the v2 loud-failure discipline) ---------

  static int _readInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) {
      throw FormatException('Missing required integer field "$key".');
    }
    if (value is int) return value;
    if (value is num) return value.toInt();
    throw FormatException(
      'Field "$key" must be a number, got ${value.runtimeType}.',
    );
  }

  static DateTime _readDateTime(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String) {
      throw FormatException('Field "$key" must be an ISO date string.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException(
        'Field "$key" is not a valid ISO-8601 date.',
        value,
      );
    }
    return parsed;
  }
}
