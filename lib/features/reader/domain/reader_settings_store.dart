import 'reader_settings.dart';

/// The reader-settings contract the [ReaderCubit] depends on — an **interface**
/// only (AC-R19): no Drift / `Companion` types leak into presentation.
///
/// Backed by the sp-r1 `ReaderSettingsDao` (the field-level global+per-book
/// merge); the [ReaderSettingsStoreImpl] adapter translates the design-token
/// [ReaderSettings] to/from the stored columns via `ReaderSettingsCodec`.
abstract interface class ReaderSettingsStore {
  /// One-shot **effective** settings for [bookId] (per-book override merged over
  /// the global default, field by field). Falls back to [ReaderSettings.defaults]
  /// when no row exists.
  Future<ReaderSettings> effectiveFor(int bookId);

  /// Reactive **effective** settings for [bookId] — re-emits on any write to the
  /// global row or this book's override row (so a setting applies live).
  Stream<ReaderSettings> watchEffectiveFor(int bookId);

  /// Writes [settings] as the **per-book override** for [bookId] (design-spec
  /// B.4: the sheet edits the per-book row). Applies live via the watch stream.
  Future<void> saveForBook(int bookId, ReaderSettings settings);

  /// Writes [settings] as the **global default** (the "Use as default for new
  /// books" affordance, design-spec B.4 — `bookId == null` row).
  Future<void> saveGlobal(ReaderSettings settings);
}
