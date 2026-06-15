// A0b (store) — `ReaderControlsStoreImpl` specs (TC-A-STORE-001..004). Real
// in-memory DAO (no mocks) so the lazy-default-row materialisation + the
// write-through are exercised against real Drift.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/app_database.dart';
import 'package:read_log/core/database/daos/reader_controls_dao.dart';
import 'package:read_log/features/reader/data/reader_controls_store_impl.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';

import '../../../helpers/db_harness.dart';

void main() {
  group('ReaderControlsStoreImpl over a real DB (lazy default / AC-A2a)', () {
    late AppDatabase db;
    late ReaderControlsDao dao;
    late ReaderControlsStoreImpl store;

    setUp(() {
      db = newTestDatabase();
      dao = ReaderControlsDao(db);
      store = ReaderControlsStoreImpl(dao);
    });

    tearDown(() => db.close());

    Future<int> rowCount() async {
      final row = await db
          .customSelect('SELECT COUNT(*) AS c FROM reader_controls')
          .getSingle();
      return row.read<int>('c');
    }

    test(
        'TC-A-STORE-001 first watch() on an empty table yields the defaults '
        'and materialises one row', () async {
      // First emission yields the defaults...
      final first = await store.watch().first;
      expect(first, ReaderControlsConfig.defaults());
      expect(first.tapSingleActions[45], ReaderAction.toggleControls);
      expect(first.volumeKeysEnabled, isTrue);
      expect(first.brightness, 1.0);

      // ...and the read materialised exactly one row (id 1).
      // Allow the pending lazy insert to complete.
      await Future<void>.delayed(Duration.zero);
      expect(await rowCount(), 1);
      expect((await dao.getRow())!.id, ReaderControlsDao.singleRowId);
    });

    test('TC-A-STORE-002 lazy-init is idempotent (repeated reads → one row)',
        () async {
      await store.watch().first;
      await store.watch().first;
      // Two near-simultaneous reads as well.
      await Future.wait([store.watch().first, store.watch().first]);
      await Future<void>.delayed(Duration.zero);

      expect(await rowCount(), 1); // never 2.
    });

    test(
        'TC-A-STORE-003 save() persists a non-default config and watch() '
        're-emits it', () async {
      final emissions = <ReaderControlsConfig>[];
      final sub = store.watch().listen(emissions.add);
      await Future<void>.delayed(Duration.zero);

      final custom = ReaderControlsConfig.defaults().copyWith(
        brightness: 0.3,
        volumeKeysEnabled: false,
      );
      await store.save(custom);
      await Future<void>.delayed(Duration.zero);

      expect(emissions.last.brightness, 0.3);
      expect(emissions.last.volumeKeysEnabled, isFalse);
      await sub.cancel();

      // A fresh store over the SAME DB returns the persisted config ("restart").
      final reopened = ReaderControlsStoreImpl(ReaderControlsDao(db));
      final restored = await reopened.watch().first;
      expect(restored.brightness, 0.3);
      expect(restored.volumeKeysEnabled, isFalse);
      // And the row count stayed 1 (no duplicate from the second store's read).
      await Future<void>.delayed(Duration.zero);
      expect(await rowCount(), 1);
    });

    test('save → watch round-trips a customised tap map', () async {
      final cfg = ReaderControlsConfig.defaults();
      final single = List<ReaderAction>.of(cfg.tapSingleActions);
      single[0] = ReaderAction.scrollDown;
      single[89] = ReaderAction.brightnessUp;
      final custom = cfg.copyWith(tapSingleActions: single);

      await store.save(custom);
      final back = await store.watch().first;
      expect(back.tapSingleActions[0], ReaderAction.scrollDown);
      expect(back.tapSingleActions[89], ReaderAction.brightnessUp);
      expect(back.tapSingleActions[45], ReaderAction.toggleControls);
    });
  });

  group('store-interface seam grep (TC-A-STORE-004 / ADR-A2)', () {
    test(
        'production reader sources reference the store INTERFACE, never the '
        'impl', () {
      // The cubit/page must depend only on `ReaderControlsStore`, never the
      // concrete `ReaderControlsStoreImpl` (mirrors the reader-settings-store
      // interface seam). A0c's dispatcher is not built yet, so only the sources
      // that exist this stage are scanned; once `reader_action_dispatcher.dart`
      // lands it joins this list (TC-A-GREP-002).
      const sources = [
        'lib/features/reader/presentation/cubit/reader_cubit.dart',
        'lib/features/reader/presentation/pages/reader_page.dart',
      ];
      for (final path in sources) {
        final file = File(path);
        if (!file.existsSync()) continue;
        final text = file.readAsStringSync();
        expect(
          text.contains('reader_controls_store_impl.dart'),
          isFalse,
          reason: '$path must not import the concrete store impl',
        );
        expect(
          text.contains('ReaderControlsStoreImpl'),
          isFalse,
          reason: '$path must not name the concrete store impl',
        );
      }
    });
  });
}
