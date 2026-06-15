import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'reader_settings_dao.g.dart';

/// The hardcoded reader-setting fallbacks — the bottom of the field-level merge
/// chain (`perBook ?? global ?? default`). Public + named so the one canonical
/// default lives in exactly one place (C5).
class ReaderSettingsDefaults {
  const ReaderSettingsDefaults._();

  /// Default font scale multiplier.
  static const double fontScale = 1.0;

  /// Default font family (`'serif'` | `'sans'`).
  static const String fontFamily = 'serif';

  /// Default reader theme (`'day'` | `'night'` | `'system'`).
  static const String themeMode = 'system';

  /// Default orientation lock token.
  static const String orientationLock = 'none';

  /// Default reading-margin token (reader-polish-2 AC-P4 — no side gutter). Note
  /// `readingMargin` is the one **NON-NULL** reader-settings column (it carries a
  /// SQL default), so a stored row always supplies a value; this hardcoded
  /// fallback only ever applies when BOTH the per-book and global rows are
  /// absent (the merge's bottom rung — kept for symmetry with the other fields).
  static const String readingMargin = 'none';

  /// Default font-weight token (reader-display-2). `fontWeight` is NULLABLE
  /// (inherit semantics), so this fallback fires whenever the per-book AND global
  /// rows both leave it `null` — the codec maps `'regular'` back to the default
  /// [ReadingFontWeight.regular].
  static const String fontWeight = 'regular';

  /// Default line-spacing token (reader-display-2). `lineSpacing` is NULLABLE
  /// (inherit semantics); `'normal'` is the codec default [ReadingLineSpacing.normal].
  static const String lineSpacing = 'normal';
}

/// The fully-resolved reader settings for a book — every field non-null. Built
/// by [ReaderSettingsResolver.resolve] from the (optional) per-book override row
/// and the (optional) global-default row, falling back to
/// [ReaderSettingsDefaults] field by field.
class ResolvedReaderSettings {
  const ResolvedReaderSettings({
    required this.fontScale,
    required this.fontFamily,
    required this.themeMode,
    required this.orientationLock,
    this.readingMargin = ReaderSettingsDefaults.readingMargin,
    this.fontWeight = ReaderSettingsDefaults.fontWeight,
    this.lineSpacing = ReaderSettingsDefaults.lineSpacing,
  });

  final double fontScale;
  final String fontFamily;
  final String themeMode;
  final String orientationLock;

  /// The resolved reading-margin token (reader-polish-2 v4). Defaulted so the
  /// many existing call sites that build a [ResolvedReaderSettings] without a
  /// margin (e.g. codec round-trip tests) keep compiling and get the AC-P4
  /// `'none'` default.
  final String readingMargin;

  /// The resolved font-weight token (reader-display-2 v7). Defaulted so existing
  /// call sites that omit it keep compiling and get the `'regular'` default.
  final String fontWeight;

  /// The resolved line-spacing token (reader-display-2 v7). Defaulted so existing
  /// call sites that omit it keep compiling and get the `'normal'` default.
  final String lineSpacing;

  @override
  bool operator ==(Object other) =>
      other is ResolvedReaderSettings &&
      other.fontScale == fontScale &&
      other.fontFamily == fontFamily &&
      other.themeMode == themeMode &&
      other.orientationLock == orientationLock &&
      other.readingMargin == readingMargin &&
      other.fontWeight == fontWeight &&
      other.lineSpacing == lineSpacing;

  @override
  int get hashCode => Object.hash(
        fontScale,
        fontFamily,
        themeMode,
        orientationLock,
        readingMargin,
        fontWeight,
        lineSpacing,
      );

  @override
  String toString() =>
      'ResolvedReaderSettings(fontScale: $fontScale, fontFamily: $fontFamily, '
      'themeMode: $themeMode, orientationLock: $orientationLock, '
      'readingMargin: $readingMargin, fontWeight: $fontWeight, '
      'lineSpacing: $lineSpacing)';
}

/// The **locked field-level merge rule** (C5 / TC-R1-RS-003), kept pure and in
/// one place so both the DAO's reactive reads and any caller resolve settings
/// identically.
///
/// For each field independently:
/// `effective = perBookRow.field ?? globalRow.field ?? hardcoded default`.
///
/// This is deliberately **field-level**, not whole-row: a per-book row that
/// overrides only `themeMode` still inherits the global `fontScale`/`fontFamily`
/// (and any field the global row leaves null falls through to the hardcoded
/// default). A `null` field on the per-book row means "inherit", never "clear to
/// default".
abstract final class ReaderSettingsResolver {
  /// Resolves the effective settings from an optional [perBook] override row and
  /// an optional [global] default row. Either/both may be `null` (no row yet).
  static ResolvedReaderSettings resolve({
    ReaderSettingsRow? perBook,
    ReaderSettingsRow? global,
  }) =>
      ResolvedReaderSettings(
        fontScale: perBook?.fontScale ??
            global?.fontScale ??
            ReaderSettingsDefaults.fontScale,
        fontFamily: perBook?.fontFamily ??
            global?.fontFamily ??
            ReaderSettingsDefaults.fontFamily,
        themeMode: perBook?.themeMode ??
            global?.themeMode ??
            ReaderSettingsDefaults.themeMode,
        orientationLock: perBook?.orientationLock ??
            global?.orientationLock ??
            ReaderSettingsDefaults.orientationLock,
        // `readingMargin` is NOT NULL on the row (carries a SQL default), so a
        // present row always supplies a token: a per-book row wins, else the
        // global row, else the hardcoded default (the bottom rung fires only
        // when BOTH rows are absent).
        readingMargin: perBook?.readingMargin ??
            global?.readingMargin ??
            ReaderSettingsDefaults.readingMargin,
        // `fontWeight` / `lineSpacing` are NULLABLE (inherit semantics): a
        // per-book non-null token wins, else the global non-null token, else the
        // hardcoded default — exactly the field-level merge the other nullable
        // fields use (reader-display-2 v7).
        fontWeight: perBook?.fontWeight ??
            global?.fontWeight ??
            ReaderSettingsDefaults.fontWeight,
        lineSpacing: perBook?.lineSpacing ??
            global?.lineSpacing ??
            ReaderSettingsDefaults.lineSpacing,
      );
}

/// Data-access object for the [ReaderSettings] table (C5 / L8).
///
/// Rows are keyed by **nullable `bookId`**: the single `bookId IS NULL` row holds
/// the global defaults; a row with a concrete `bookId` holds that book's
/// overrides. `effectiveFor` / `watchEffectiveFor` apply the field-level merge
/// ([ReaderSettingsResolver]) so callers always get fully-resolved settings.
@DriftAccessor(tables: [ReaderSettings])
class ReaderSettingsDao extends DatabaseAccessor<AppDatabase>
    with _$ReaderSettingsDaoMixin {
  ReaderSettingsDao(super.db);

  /// The global-default row (`bookId IS NULL`), or `null` if none set yet.
  Future<ReaderSettingsRow?> globalRow() =>
      (select(readerSettings)..where((s) => s.bookId.isNull()))
          .getSingleOrNull();

  /// The per-book override row for [bookId], or `null` if none set.
  Future<ReaderSettingsRow?> rowForBook(int bookId) =>
      (select(readerSettings)..where((s) => s.bookId.equals(bookId)))
          .getSingleOrNull();

  /// Inserts or updates the global-default row (`bookId == null`). At most one
  /// global row exists (the migration's UNIQUE index on `book_id` enforces it).
  Future<void> upsertGlobal(ReaderSettingsCompanion values) =>
      _upsert(values.copyWith(bookId: const Value(null)));

  /// Inserts or updates the per-book override row for [bookId]. Idempotent —
  /// re-upserting the same book keeps exactly one row (TC-R1-RS-004).
  Future<void> upsertForBook(int bookId, ReaderSettingsCompanion values) =>
      _upsert(values.copyWith(bookId: Value(bookId)));

  /// Upserts [values] (which must carry an explicit `bookId`, possibly `null`),
  /// conflict-targeting the unique `book_id` index so the global row and each
  /// per-book row collapse onto a single row.
  Future<void> _upsert(ReaderSettingsCompanion values) =>
      into(readerSettings).insert(
        values,
        onConflict: DoUpdate(
          (_) => values,
          target: [readerSettings.bookId],
        ),
      );

  /// One-shot **effective** settings for [bookId] — the per-book override merged
  /// over the global defaults, field by field (TC-R1-RS-001/002/003). A per-book
  /// row that points at a non-existent book simply contributes its (override)
  /// fields; a missing per-book row falls back to global (TC-R1-RS-006).
  Future<ResolvedReaderSettings> effectiveFor(int bookId) async {
    final perBook = await rowForBook(bookId);
    final global = await globalRow();
    return ReaderSettingsResolver.resolve(perBook: perBook, global: global);
  }

  /// Reactive **effective** settings for [bookId]: re-emits whenever the global
  /// row or this book's override row changes (TC-R1-RS-005). Watches the two
  /// candidate rows and re-merges on every write.
  Stream<ResolvedReaderSettings> watchEffectiveFor(int bookId) {
    final query = select(readerSettings)
      ..where((s) => s.bookId.isNull() | s.bookId.equals(bookId));
    return query.watch().map((rows) {
      ReaderSettingsRow? perBook;
      ReaderSettingsRow? global;
      for (final row in rows) {
        if (row.bookId == null) {
          global = row;
        } else if (row.bookId == bookId) {
          perBook = row;
        }
      }
      return ReaderSettingsResolver.resolve(perBook: perBook, global: global);
    });
  }
}
