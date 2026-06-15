import 'package:drift/drift.dart' show Value;

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/reader_settings_dao.dart';
import '../domain/reader_settings.dart';
import '../domain/reader_settings_codec.dart';
import '../domain/reader_settings_store.dart';

/// [ReaderSettingsStore] backed by the sp-r1 [ReaderSettingsDao].
///
/// The only place Drift (`ReaderSettingsCompanion`) meets the reader's
/// design-token [ReaderSettings] — it adapts via [ReaderSettingsCodec] so the
/// cubit (and `domain`) never see a Drift type (AC-R19). Read paths reuse the
/// DAO's field-level `perBook ?? global ?? default` merge; the decode then maps
/// the resolved tokens to the design model.
class ReaderSettingsStoreImpl implements ReaderSettingsStore {
  ReaderSettingsStoreImpl(this._dao);

  final ReaderSettingsDao _dao;

  @override
  Future<ReaderSettings> effectiveFor(int bookId) async =>
      ReaderSettingsCodec.decode(await _dao.effectiveFor(bookId));

  @override
  Stream<ReaderSettings> watchEffectiveFor(int bookId) =>
      _dao.watchEffectiveFor(bookId).map(ReaderSettingsCodec.decode);

  @override
  Future<void> saveForBook(int bookId, ReaderSettings settings) =>
      _dao.upsertForBook(bookId, _companion(settings));

  @override
  Future<void> saveGlobal(ReaderSettings settings) =>
      _dao.upsertGlobal(_companion(settings));

  /// Builds the full-field companion from the encoded storage tokens. Every
  /// reader write sets all value columns (a per-book row that carries the
  /// complete selection), which the DAO upserts onto the single row for the key.
  ReaderSettingsCompanion _companion(ReaderSettings settings) {
    final fields = ReaderSettingsCodec.encode(settings);
    return ReaderSettingsCompanion(
      fontScale: Value(fields.fontScale),
      fontFamily: Value(fields.fontFamily),
      themeMode: Value(fields.themeMode),
      orientationLock: Value(fields.orientationLock),
      readingMargin: Value(fields.readingMargin),
      fontWeight: Value(fields.fontWeight),
      lineSpacing: Value(fields.lineSpacing),
    );
  }
}
