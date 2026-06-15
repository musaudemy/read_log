import 'package:drift/drift.dart' show Value;

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/reader_controls_dao.dart';
import '../domain/reader_controls_codec.dart';
import '../domain/reader_controls_config.dart';
import '../domain/reader_controls_store.dart';

/// [ReaderControlsStore] backed by the single-row [ReaderControlsDao].
///
/// The only place Drift (`ReaderControlsCompanion`) meets the design model
/// [ReaderControlsConfig] — it adapts via [ReaderControlsCodec] so the cubit
/// (and `domain`) never see a Drift type (ADR-A1/A2; mirrors
/// `ReaderSettingsStoreImpl`).
///
/// **Lazy default row (single-row guarantee):** the migration creates the table
/// empty and the DAO never fabricates a row, so the very first read here inserts
/// the default row exactly once. The insert is an **upsert by id = 1**
/// ([ReaderControlsDao.upsert]), so repeated/concurrent first reads converge on a
/// single row (TC-A-STORE-002).
class ReaderControlsStoreImpl implements ReaderControlsStore {
  ReaderControlsStoreImpl(this._dao);

  final ReaderControlsDao _dao;

  /// Guards the lazy default-row insert so a burst of [watch] listeners triggers
  /// at most one in-flight insert. (Even without this, the upsert-by-id-1 keeps
  /// the row count at 1; the latch just avoids redundant writes.)
  bool _ensuringDefault = false;

  @override
  Stream<ReaderControlsConfig> watch() => _dao.watchRow().asyncMap((row) async {
        if (row == null) {
          await _ensureDefaultRow();
          // The pending insert re-emits through `watchRow`; surface the default
          // immediately so the first emission is never a transient gap.
          return ReaderControlsConfig.defaults();
        }
        return _decode(row);
      });

  @override
  Future<void> save(ReaderControlsConfig config) =>
      _dao.upsert(_companion(config));

  /// Lazily inserts the default row if the table is still empty. Idempotent: the
  /// re-check + the upsert-by-id-1 mean a concurrent caller never creates a
  /// second row (TC-A-STORE-001/002).
  Future<void> _ensureDefaultRow() async {
    if (_ensuringDefault) return;
    _ensuringDefault = true;
    try {
      if (await _dao.getRow() == null) {
        await _dao.upsert(_companion(ReaderControlsConfig.defaults()));
      }
    } finally {
      _ensuringDefault = false;
    }
  }

  /// Decodes a stored row into the design model via the codec.
  ReaderControlsConfig _decode(ReaderControlsRow row) =>
      ReaderControlsCodec.decode(
        ReaderControlsFields(
          volumeKeysEnabled: row.volumeKeysEnabled,
          volumeUpAction: row.volumeUpAction,
          volumeDownAction: row.volumeDownAction,
          tapGridColumns: row.tapGridColumns,
          tapGridRows: row.tapGridRows,
          tapSingleMap: row.tapSingleMap,
          tapDoubleMap: row.tapDoubleMap,
          brightness: row.brightness,
        ),
      );

  /// Builds the full-field companion from the encoded storage fields (every
  /// write sets all value columns onto the single row).
  ReaderControlsCompanion _companion(ReaderControlsConfig config) {
    final fields = ReaderControlsCodec.encode(config);
    return ReaderControlsCompanion(
      volumeKeysEnabled: Value(fields.volumeKeysEnabled ?? true),
      volumeUpAction: Value(fields.volumeUpAction ?? 'scrollUp'),
      volumeDownAction: Value(fields.volumeDownAction ?? 'scrollDown'),
      tapGridColumns:
          Value(fields.tapGridColumns ?? ReaderControlsConfig.defaultColumns),
      tapGridRows:
          Value(fields.tapGridRows ?? ReaderControlsConfig.defaultRows),
      tapSingleMap: Value(fields.tapSingleMap ?? ''),
      tapDoubleMap: Value(fields.tapDoubleMap ?? ''),
      brightness:
          Value(fields.brightness ?? ReaderControlsConfig.brightnessMax),
    );
  }
}
