import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'reader_controls_dao.g.dart';

/// Data-access object for the single-row [ReaderControls] table (Epic A / A0b).
///
/// The table holds **at most one** row, keyed `id == 1`: every [upsert] targets
/// that id so a write either inserts the single row or overwrites it (no second
/// row is ever created). The DAO is deliberately **row-agnostic** — it does NOT
/// fabricate a default row when the table is empty ([watchRow]/[getRow] return
/// `null`); materialising the default row is the `ReaderControlsStore`'s job
/// (lazy-init on first read), so the migration, the DAO and the store can never
/// double-insert (ADR-A2 / TC-A-DAO-003).
@DriftAccessor(tables: [ReaderControls])
class ReaderControlsDao extends DatabaseAccessor<AppDatabase>
    with _$ReaderControlsDaoMixin {
  ReaderControlsDao(super.db);

  /// The fixed primary-key id of the one global row.
  static const int singleRowId = 1;

  /// The single global row, or `null` if the table is still empty (the store
  /// has not lazily initialised it yet). Does **not** insert a default.
  Future<ReaderControlsRow?> getRow() =>
      (select(readerControls)..where((r) => r.id.equals(singleRowId)))
          .getSingleOrNull();

  /// Reactive single global row — re-emits on every [upsert] (`null` until the
  /// store lazily inserts the default row). The store/cubit watch this.
  Stream<ReaderControlsRow?> watchRow() =>
      (select(readerControls)..where((r) => r.id.equals(singleRowId)))
          .watchSingleOrNull();

  /// Inserts or overwrites the single global row at [singleRowId]. Idempotent —
  /// re-upserting keeps exactly one row (conflict-targets the primary key), so a
  /// concurrent/repeated lazy-init can never create a second row.
  Future<void> upsert(ReaderControlsCompanion values) =>
      into(readerControls).insert(
        values.copyWith(id: const Value(singleRowId)),
        onConflict: DoUpdate(
          (_) => values.copyWith(id: const Value(singleRowId)),
          target: [readerControls.id],
        ),
      );
}
