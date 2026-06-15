import 'reader_controls_config.dart';

/// The reading-controls persistence contract the reader depends on (Epic A /
/// ADR-A2) — an **interface** only: no Drift / `Companion` types leak into
/// presentation (mirrors `ReaderSettingsStore`; enforced by the store-interface
/// grep, TC-A-STORE-004 / TC-A-GREP-002).
///
/// Backed by the single-row `ReaderControls` table + `ReaderControlsCodec`. The
/// **store** is the only place the default row is materialised: the migration
/// creates the table empty, the DAO is row-agnostic, and the first read here
/// lazily inserts the default row (idempotent, single row id = 1).
abstract interface class ReaderControlsStore {
  /// Reactive global controls config — re-emits on every write. On the **first**
  /// emission over an empty table it lazily inserts (and yields) the default row
  /// (single-row guarantee, AC-A2a).
  Stream<ReaderControlsConfig> watch();

  /// Persists [config] as the (single) global controls row (write-through). The
  /// watch stream re-emits the new config.
  Future<void> save(ReaderControlsConfig config);
}
