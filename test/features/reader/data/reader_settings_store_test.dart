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
    // TC-ORIENT-LEGACY-002: the exhaustive matrix now loops the 3-value
    // ReaderOrientation enum (was the old bool lock). Every combination must
    // round-trip through encode/decode unchanged.
    test(
        'every (palette, family, step, orientation, margin) combination '
        'round-trips', () {
      for (final palette in ReadingPalette.values) {
        for (final family in ReadingFontFamily.values) {
          for (final step in ReadingFontSizeStep.values) {
            for (final orientation in ReaderOrientation.values) {
              for (final margin in ReadingMargin.values) {
                final s = ReaderSettings(
                  palette: palette,
                  dayPalette: palette == ReadingPalette.night
                      ? ReadingPalette.paper
                      : palette,
                  fontFamily: family,
                  fontSizeStep: step,
                  orientation: orientation,
                  readingMargin: margin,
                );
                final fields = ReaderSettingsCodec.encode(s);
                // Encode never emits the legacy 'none'/'locked' tokens again —
                // it only ever writes one of the three new orientation tokens.
                expect(
                  fields.orientationLock,
                  isIn(const ['auto', 'portrait', 'landscape']),
                  reason: '$s',
                );
                // Margin encodes to exactly one of the four tokens.
                expect(
                  fields.readingMargin,
                  isIn(const ['none', 'small', 'medium', 'large']),
                  reason: '$s',
                );
                final back = ReaderSettingsCodec.decode(
                  ResolvedReaderSettings(
                    fontScale: fields.fontScale,
                    fontFamily: fields.fontFamily,
                    themeMode: fields.themeMode,
                    orientationLock: fields.orientationLock,
                    readingMargin: fields.readingMargin,
                  ),
                );
                expect(back.palette, palette, reason: '$s');
                expect(back.fontFamily, family, reason: '$s');
                expect(back.fontSizeStep, step, reason: '$s');
                expect(back.orientation, orientation, reason: '$s');
                expect(back.readingMargin, margin, reason: '$s');
              }
            }
          }
        }
      }
    });

    // TC-ORIENT-LEGACY-001: the corrected legacy mapping. The real sp-r1 stored
    // tokens were 'none' and 'locked'; both — and any unknown token — decode to
    // ReaderOrientation.auto ("lock to current" has no faithful enum form). The
    // new tokens round-trip exactly.
    test(
        'legacy/unknown orientation tokens decode to auto; new tokens '
        'round-trip', () {
      ReaderOrientation decodeToken(String token) => ReaderSettingsCodec.decode(
            ResolvedReaderSettings(
              fontScale: 1.0,
              fontFamily: 'serif',
              themeMode: 'paper',
              orientationLock: token,
            ),
          ).orientation;

      // Legacy + unknown → auto.
      expect(decodeToken('none'), ReaderOrientation.auto);
      expect(decodeToken('locked'), ReaderOrientation.auto);
      expect(decodeToken('garbage'), ReaderOrientation.auto);
      expect(decodeToken(''), ReaderOrientation.auto);

      // New tokens round-trip both directions, for every enum value.
      for (final o in ReaderOrientation.values) {
        final token = ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withOrientation(o),
        ).orientationLock;
        expect(decodeToken(token), o, reason: 'token=$token');
      }
      // Pin the forward token vocabulary explicitly.
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withOrientation(ReaderOrientation.auto),
        ).orientationLock,
        'auto',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withOrientation(ReaderOrientation.portrait),
        ).orientationLock,
        'portrait',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withOrientation(ReaderOrientation.landscape),
        ).orientationLock,
        'landscape',
      );
    });

    // reader-display-2: the font-weight token round-trips for every enum value,
    // and any unknown/empty token decodes to `regular` (the default).
    test('font-weight round-trips; unknown/empty token decodes to regular', () {
      ReadingFontWeight decodeWeightToken(String token) =>
          ReaderSettingsCodec.decode(
            ResolvedReaderSettings(
              fontScale: 1.0,
              fontFamily: 'serif',
              themeMode: 'paper',
              orientationLock: 'auto',
              fontWeight: token,
            ),
          ).fontWeight;

      // Every enum value round-trips through encode → decode unchanged, and
      // encode only ever emits one of the four tokens.
      for (final w in ReadingFontWeight.values) {
        final token = ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withFontWeight(w),
        ).fontWeight;
        expect(
          token,
          isIn(const ['light', 'regular', 'medium', 'semibold']),
          reason: '$w',
        );
        expect(decodeWeightToken(token), w, reason: 'token=$token');
      }

      // The forward token vocabulary is pinned explicitly.
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withFontWeight(ReadingFontWeight.light),
        ).fontWeight,
        'light',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withFontWeight(ReadingFontWeight.semibold),
        ).fontWeight,
        'semibold',
      );

      // Unknown / empty → regular (the default).
      expect(decodeWeightToken('garbage'), ReadingFontWeight.regular);
      expect(decodeWeightToken(''), ReadingFontWeight.regular);
    });

    // reader-display-2: the line-spacing token round-trips for every enum value,
    // and any unknown/empty token decodes to `normal` (the default).
    test('line-spacing round-trips; unknown/empty token decodes to normal', () {
      ReadingLineSpacing decodeSpacingToken(String token) =>
          ReaderSettingsCodec.decode(
            ResolvedReaderSettings(
              fontScale: 1.0,
              fontFamily: 'serif',
              themeMode: 'paper',
              orientationLock: 'auto',
              lineSpacing: token,
            ),
          ).lineSpacing;

      for (final s in ReadingLineSpacing.values) {
        final token = ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withLineSpacing(s),
        ).lineSpacing;
        expect(
          token,
          isIn(const ['compact', 'tight', 'normal', 'relaxed', 'loose']),
          reason: '$s',
        );
        expect(decodeSpacingToken(token), s, reason: 'token=$token');
      }

      // The new `compact` step round-trips through its own token (no schema
      // change — the column is free-text TEXT).
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withLineSpacing(ReadingLineSpacing.compact),
        ).lineSpacing,
        'compact',
      );
      expect(decodeSpacingToken('compact'), ReadingLineSpacing.compact);

      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withLineSpacing(ReadingLineSpacing.tight),
        ).lineSpacing,
        'tight',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withLineSpacing(ReadingLineSpacing.loose),
        ).lineSpacing,
        'loose',
      );

      // Unknown / empty → normal (the default).
      expect(decodeSpacingToken('garbage'), ReadingLineSpacing.normal);
      expect(decodeSpacingToken(''), ReadingLineSpacing.normal);
    });

    // reader-display-2: weight + spacing survive the FULL encode→decode round
    // alongside the other fields (they don't perturb the existing tokens).
    test('weight + spacing round-trip together with the other fields', () {
      const s = ReaderSettings(
        palette: ReadingPalette.sepia,
        dayPalette: ReadingPalette.sepia,
        fontFamily: ReadingFontFamily.sans,
        fontSizeStep: ReadingFontSizeStep.lg,
        orientation: ReaderOrientation.portrait,
        readingMargin: ReadingMargin.large,
        fontWeight: ReadingFontWeight.medium,
        lineSpacing: ReadingLineSpacing.relaxed,
      );
      final fields = ReaderSettingsCodec.encode(s);
      final back = ReaderSettingsCodec.decode(
        ResolvedReaderSettings(
          fontScale: fields.fontScale,
          fontFamily: fields.fontFamily,
          themeMode: fields.themeMode,
          orientationLock: fields.orientationLock,
          readingMargin: fields.readingMargin,
          fontWeight: fields.fontWeight,
          lineSpacing: fields.lineSpacing,
        ),
      );
      expect(back, s);
    });

    // reader-polish-2 AC-P3/P4: the reading-margin token round-trips for every
    // enum value, and any unknown/empty token decodes to `none` (the default).
    test('reading-margin round-trips; unknown/empty token decodes to none', () {
      ReadingMargin decodeMarginToken(String token) =>
          ReaderSettingsCodec.decode(
            ResolvedReaderSettings(
              fontScale: 1.0,
              fontFamily: 'serif',
              themeMode: 'paper',
              orientationLock: 'auto',
              readingMargin: token,
            ),
          ).readingMargin;

      // Every enum value round-trips through encode → decode unchanged.
      for (final m in ReadingMargin.values) {
        final token = ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withMargin(m),
        ).readingMargin;
        expect(decodeMarginToken(token), m, reason: 'token=$token');
      }

      // The forward token vocabulary is pinned explicitly.
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withMargin(ReadingMargin.none),
        ).readingMargin,
        'none',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withMargin(ReadingMargin.small),
        ).readingMargin,
        'small',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withMargin(ReadingMargin.medium),
        ).readingMargin,
        'medium',
      );
      expect(
        ReaderSettingsCodec.encode(
          ReaderSettings.defaults.withMargin(ReadingMargin.large),
        ).readingMargin,
        'large',
      );

      // Unknown / empty → none (AC-P4 default).
      expect(decodeMarginToken('garbage'), ReadingMargin.none);
      expect(decodeMarginToken(''), ReadingMargin.none);
    });

    test('night remembers the day palette across encode/decode', () {
      const s = ReaderSettings(
        palette: ReadingPalette.night,
        dayPalette: ReadingPalette.sepia,
        fontFamily: ReadingFontFamily.serif,
        fontSizeStep: ReadingFontSizeStep.md,
        orientation: ReaderOrientation.auto,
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

    test('defaults decode to paper/serif/md/auto (legacy "none" token → auto)',
        () {
      final back = ReaderSettingsCodec.decode(
        const ResolvedReaderSettings(
          fontScale: ReaderSettingsDefaults.fontScale,
          fontFamily: ReaderSettingsDefaults.fontFamily,
          themeMode: ReaderSettingsDefaults.themeMode,
          // The storage default token is the legacy 'none' — it must decode to
          // the auto orientation (AC-7C) so `ReaderSettings.defaults` holds.
          orientationLock: ReaderSettingsDefaults.orientationLock,
        ),
      );
      expect(back, ReaderSettings.defaults);
      expect(back.orientation, ReaderOrientation.auto);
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

    // reader-polish-2 AC-P4: with no rows the resolved margin is `none`.
    test('no rows → margin none (AC-P4 default)', () async {
      expect(
        (await store.effectiveFor(bookA)).readingMargin,
        ReadingMargin.none,
      );
    });

    // reader-polish-2 AC-P3: a per-book margin overrides the global; a book with
    // no override inherits the global margin; both persist + round-trip.
    test('per-book margin overrides the global; others inherit', () async {
      await store.saveGlobal(
        ReaderSettings.defaults.withMargin(ReadingMargin.small),
      );
      await store.saveForBook(
        bookA,
        ReaderSettings.defaults.withMargin(ReadingMargin.large),
      );

      expect(
        (await store.effectiveFor(bookA)).readingMargin,
        ReadingMargin.large,
      );
      expect(
        (await store.effectiveFor(bookB)).readingMargin,
        ReadingMargin.small,
      );
    });

    // reader-display-2: with no rows the resolved weight/spacing are the
    // defaults (regular / normal).
    test('no rows → weight regular + spacing normal (defaults)', () async {
      final eff = await store.effectiveFor(bookA);
      expect(eff.fontWeight, ReadingFontWeight.regular);
      expect(eff.lineSpacing, ReadingLineSpacing.normal);
    });

    // reader-display-2: a per-book weight/spacing overrides the global; a book
    // with no override inherits the global; both persist + round-trip.
    test('per-book weight + spacing override the global; others inherit',
        () async {
      await store.saveGlobal(
        ReaderSettings.defaults
            .withFontWeight(ReadingFontWeight.medium)
            .withLineSpacing(ReadingLineSpacing.relaxed),
      );
      await store.saveForBook(
        bookA,
        ReaderSettings.defaults
            .withFontWeight(ReadingFontWeight.semibold)
            .withLineSpacing(ReadingLineSpacing.loose),
      );

      final effA = await store.effectiveFor(bookA);
      expect(effA.fontWeight, ReadingFontWeight.semibold);
      expect(effA.lineSpacing, ReadingLineSpacing.loose);

      final effB = await store.effectiveFor(bookB);
      expect(effB.fontWeight, ReadingFontWeight.medium);
      expect(effB.lineSpacing, ReadingLineSpacing.relaxed);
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

    // TC-ORIENT-LEGACY-002 (store half): orientation resolves field-by-field —
    // a per-book `landscape` overrides a global `auto`; a book with no override
    // inherits the global.
    test('per-book orientation overrides the global; others inherit', () async {
      await store.saveGlobal(
        ReaderSettings.defaults.withOrientation(ReaderOrientation.auto),
      );
      await store.saveForBook(
        bookA,
        ReaderSettings.defaults.withOrientation(ReaderOrientation.landscape),
      );

      expect(
        (await store.effectiveFor(bookA)).orientation,
        ReaderOrientation.landscape,
      );
      expect(
        (await store.effectiveFor(bookB)).orientation,
        ReaderOrientation.auto,
      );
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
