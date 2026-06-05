// ReaderSettings codec + store specs (sp-r6). Verifies the design-token ⇄ sp-r1
// storage mapping round-trips, and (over a REAL in-memory DB) that the store's
// global-default vs per-book-override merge is applied field by field
// (TC-R6-CUBIT-005 storage half / AC-R8).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/book_dao.dart';
import 'package:read_log/core/database/daos/reader_settings_dao.dart';
import 'package:read_log/core/theme/reading_theme.dart';
import 'package:read_log/features/reader/data/reader_settings_store_impl.dart';
import 'package:read_log/features/reader/domain/reader_settings.dart';
import 'package:read_log/features/reader/domain/reader_settings_codec.dart';

import '../../../helpers/db_harness.dart';

void main() {
  group('ReaderSettingsCodec round-trip', () {
    test('every (palette, family, step, lock) combination round-trips', () {
      for (final palette in ReadingPalette.values) {
        for (final family in ReadingFontFamily.values) {
          for (final step in ReadingFontSizeStep.values) {
            for (final lock in const [true, false]) {
              final s = ReaderSettings(
                palette: palette,
                dayPalette: palette == ReadingPalette.night
                    ? ReadingPalette.paper
                    : palette,
                fontFamily: family,
                fontSizeStep: step,
                orientationLock: lock,
              );
              final fields = ReaderSettingsCodec.encode(s);
              final back = ReaderSettingsCodec.decode(
                ResolvedReaderSettings(
                  fontScale: fields.fontScale,
                  fontFamily: fields.fontFamily,
                  themeMode: fields.themeMode,
                  orientationLock: fields.orientationLock,
                ),
              );
              expect(back.palette, palette, reason: '$s');
              expect(back.fontFamily, family, reason: '$s');
              expect(back.fontSizeStep, step, reason: '$s');
              expect(back.orientationLock, lock, reason: '$s');
            }
          }
        }
      }
    });

    test('night remembers the day palette across encode/decode', () {
      const s = ReaderSettings(
        palette: ReadingPalette.night,
        dayPalette: ReadingPalette.sepia,
        fontFamily: ReadingFontFamily.serif,
        fontSizeStep: ReadingFontSizeStep.md,
        orientationLock: false,
      );
      final fields = ReaderSettingsCodec.encode(s);
      final back = ReaderSettingsCodec.decode(
        ResolvedReaderSettings(
          fontScale: fields.fontScale,
          fontFamily: fields.fontFamily,
          themeMode: fields.themeMode,
          orientationLock: fields.orientationLock,
        ),
      );
      expect(back.palette, ReadingPalette.night);
      expect(back.dayPalette, ReadingPalette.sepia);
    });

    test('sp-r1 legacy themeMode defaults decode to paper', () {
      for (final legacy in const ['day', 'system', '']) {
        final back = ReaderSettingsCodec.decode(
          ResolvedReaderSettings(
            fontScale: 1.0,
            fontFamily: 'serif',
            themeMode: legacy,
            orientationLock: 'none',
          ),
        );
        expect(back.palette, ReadingPalette.paper);
      }
    });

    test('defaults decode to paper/serif/md/unlocked', () {
      final back = ReaderSettingsCodec.decode(
        const ResolvedReaderSettings(
          fontScale: ReaderSettingsDefaults.fontScale,
          fontFamily: ReaderSettingsDefaults.fontFamily,
          themeMode: ReaderSettingsDefaults.themeMode,
          orientationLock: ReaderSettingsDefaults.orientationLock,
        ),
      );
      expect(back, ReaderSettings.defaults);
    });
  });

  group('ReaderSettingsStoreImpl over a real DB (merge / AC-R8)', () {
    late AppDatabase db;
    late BookDao bookDao;
    late ReaderSettingsStoreImpl store;
    // Real book ids (the per-book settings row FK-references Books).
    late int bookA;
    late int bookB;

    setUp(() async {
      db = newTestDatabase();
      bookDao = BookDao(db);
      store = ReaderSettingsStoreImpl(ReaderSettingsDao(db));
      bookA = await seedBook(bookDao, title: 'A');
      bookB = await seedBook(bookDao, title: 'B');
    });

    tearDown(() => db.close());

    test('no rows → defaults', () async {
      expect(await store.effectiveFor(bookA), ReaderSettings.defaults);
    });

    test('global default applies to a book with no override', () async {
      await store.saveGlobal(
        ReaderSettings.defaults.copyWith(fontSizeStep: ReadingFontSizeStep.xl),
      );
      final eff = await store.effectiveFor(bookA);
      expect(eff.fontSizeStep, ReadingFontSizeStep.xl);
    });

    test('per-book override wins over the global default', () async {
      await store.saveGlobal(
        ReaderSettings.defaults.copyWith(palette: ReadingPalette.sepia),
      );
      await store.saveForBook(
        bookA,
        ReaderSettings.defaults.withPalette(ReadingPalette.night),
      );

      // Book A uses its OWN override; book B uses the global default.
      expect((await store.effectiveFor(bookA)).palette, ReadingPalette.night);
      expect((await store.effectiveFor(bookB)).palette, ReadingPalette.sepia);
    });

    test('watchEffectiveFor re-emits on a write', () async {
      final emissions = <ReaderSettings>[];
      final sub = store.watchEffectiveFor(bookA).listen(emissions.add);
      await Future<void>.delayed(Duration.zero);
      await store.saveForBook(
        bookA,
        ReaderSettings.defaults.copyWith(fontFamily: ReadingFontFamily.sans),
      );
      await Future<void>.delayed(Duration.zero);
      expect(emissions.last.fontFamily, ReadingFontFamily.sans);
      await sub.cancel();
    });
  });
}
