// A0 — `ReaderControlsCodec` specs (TC-A-CODEC-001..005). Pure unit tests
// mirroring `ReaderSettingsCodec`'s decode-anything-to-a-safe-default discipline.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';
import 'package:read_log/features/reader/domain/reader_controls_codec.dart';
import 'package:read_log/features/reader/domain/reader_controls_config.dart';

void main() {
  group('ReaderControlsCodec (A0 / AC-A2a)', () {
    test('TC-A-CODEC-001 full config round-trips (every token in both maps)',
        () {
      final defaults = ReaderControlsConfig.defaults();
      // Seed the two 90-length lists so every one of the 7 actions appears at
      // least once in each (cycle the actions across cells).
      const actions = ReaderAction.values;
      final single = List<ReaderAction>.generate(
        defaults.cellCount,
        (i) => actions[i % actions.length],
      );
      final double = List<ReaderAction>.generate(
        defaults.cellCount,
        (i) => actions[(i + 3) % actions.length],
      );
      // Sanity: every action is represented in both maps.
      for (final a in actions) {
        expect(single.contains(a), isTrue, reason: 'single missing $a');
        expect(double.contains(a), isTrue, reason: 'double missing $a');
      }

      final config = defaults.copyWith(
        volumeKeysEnabled: false,
        volumeUpAction: ReaderAction.brightnessUp,
        volumeDownAction: ReaderAction.toggleDayNight,
        tapSingleActions: single,
        tapDoubleActions: double,
        brightness: 0.4,
      );

      final decoded = ReaderControlsCodec.decode(
        ReaderControlsCodec.encode(config),
      );

      expect(decoded, config);
      // Element-for-element on both maps (Equatable already covers this, but pin
      // it for clarity).
      expect(decoded.tapSingleActions, single);
      expect(decoded.tapDoubleActions, double);
      expect(decoded.volumeUpAction, ReaderAction.brightnessUp);
      expect(decoded.volumeDownAction, ReaderAction.toggleDayNight);
      expect(decoded.volumeKeysEnabled, isFalse);
      expect(decoded.brightness, 0.4);
    });

    test('TC-A-CODEC-002 a wrong-length action map decodes to the default map',
        () {
      // A tampered single-map CSV with 50 tokens (≠ 90) — scalars still valid.
      final tampered = ReaderControlsFields(
        volumeKeysEnabled: true,
        volumeUpAction: ReaderAction.scrollUp.toStorage(),
        volumeDownAction: ReaderAction.scrollDown.toStorage(),
        tapGridColumns: 10,
        tapGridRows: 9,
        tapSingleMap: List<String>.filled(50, ReaderAction.scrollUp.toStorage())
            .join(','),
        tapDoubleMap:
            List<String>.filled(90, ReaderAction.none.toStorage()).join(','),
        brightness: 0.6,
      );

      final decoded = ReaderControlsCodec.decode(tampered);
      final defaults = ReaderControlsConfig.defaults();

      // The single map resets to the default (center = toggleControls, rest
      // none) rather than mis-indexing.
      expect(decoded.tapSingleActions, defaults.tapSingleActions);
      // Scalars decode from their own valid tokens.
      expect(decoded.brightness, 0.6);
      expect(decoded.volumeUpAction, ReaderAction.scrollUp);
    });

    test('TC-A-CODEC-003 a grid-dimension change resets the stale map', () {
      // A valid 10×9 (90-token) blob.
      final blob = ReaderControlsCodec.encode(ReaderControlsConfig.defaults());
      expect(blob.tapGridColumns, 10);
      expect(blob.tapGridRows, 9);

      // Decode under a runtime expecting 12×9 → the stored 10×9 map is stale, so
      // the tap maps reset to the new-dimension default (length 12*9 == 108).
      final decoded = ReaderControlsCodec.decode(
        blob,
        expectedColumns: 12,
        expectedRows: 9,
      );

      expect(decoded.tapGridColumns, 12);
      expect(decoded.tapGridRows, 9);
      expect(decoded.tapSingleActions, hasLength(108));
      expect(decoded.tapDoubleActions, hasLength(108));
      // The default-for-dims map: center (rows~/2)*cols+(cols~/2) == 4*12+6 == 54.
      final center = ReaderControlsConfig.centerIndex(12, 9);
      expect(center, 54);
      expect(decoded.tapSingleActions[center], ReaderAction.toggleControls);
      final nonNone = [
        for (var i = 0; i < decoded.tapSingleActions.length; i++)
          if (decoded.tapSingleActions[i] != ReaderAction.none) i,
      ];
      expect(nonNone, [center]);
    });

    test('TC-A-CODEC-004 a malformed / missing map decodes to defaults', () {
      final defaults = ReaderControlsConfig.defaults();

      // null fields object → defaults.
      expect(ReaderControlsCodec.decode(null), defaults);

      // An all-null / empty-string fields object → defaults.
      expect(
        ReaderControlsCodec.decode(const ReaderControlsFields()),
        defaults,
      );
      expect(
        ReaderControlsCodec.decode(
          const ReaderControlsFields(
            tapGridColumns: 10,
            tapGridRows: 9,
            tapSingleMap: '',
            tapDoubleMap: '',
          ),
        ),
        defaults,
      );
    });

    test('TC-A-CODEC-005 one unknown token inside a valid-length map → none',
        () {
      final defaults = ReaderControlsConfig.defaults();
      // Build a valid 90-token single map (the default), then corrupt ONE token.
      final tokens = defaults.tapSingleActions
          .map((a) => a.toStorage())
          .toList(growable: true);
      // Cell 0 is normally `none`; set cell 10 to a known action then corrupt it.
      tokens[10] = ReaderAction.scrollUp.toStorage();
      tokens[20] = 'autoscroll'; // unknown token, length still 90.

      final fields = ReaderControlsFields(
        tapGridColumns: 10,
        tapGridRows: 9,
        tapSingleMap: tokens.join(','),
        tapDoubleMap:
            List<String>.filled(90, ReaderAction.none.toStorage()).join(','),
      );

      final decoded = ReaderControlsCodec.decode(fields);
      // The map decoded normally (length match → no whole-map reset).
      expect(decoded.tapSingleActions, hasLength(90));
      // The corrupted cell is none; the other set cell kept its action; the
      // center default is preserved.
      expect(decoded.tapSingleActions[20], ReaderAction.none);
      expect(decoded.tapSingleActions[10], ReaderAction.scrollUp);
      expect(decoded.tapSingleActions[45], ReaderAction.toggleControls);
    });
  });
}
