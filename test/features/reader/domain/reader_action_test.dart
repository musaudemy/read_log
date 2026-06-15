// A0 — `ReaderAction` enum specs (TC-A-ENUM-001/002/003). Pure unit tests (no
// widget pump) — the enum is framework-free.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/features/reader/domain/reader_action.dart';

void main() {
  group('ReaderAction enum (A0 / ADR-A6)', () {
    test('TC-A-ENUM-001 has exactly the 7 spec cases, no autoscroll', () {
      // Exactly 7 cases.
      expect(ReaderAction.values, hasLength(7));

      // The set of names is exactly the spec vocabulary.
      final names = ReaderAction.values.map((a) => a.name).toSet();
      expect(
        names,
        {
          'none',
          'toggleControls',
          'scrollUp',
          'scrollDown',
          'brightnessUp',
          'brightnessDown',
          'toggleDayNight',
        },
      );

      // No reserved autoscroll slot (ADR-A6: a future re-add is additive, never
      // a placeholder now). Assert by name absence.
      expect(names.contains('autoscroll'), isFalse);
      expect(names.contains('autoScroll'), isFalse);
    });

    test('TC-A-ENUM-002 every action round-trips through toStorage/fromStorage',
        () {
      for (final action in ReaderAction.values) {
        expect(
          ReaderAction.fromStorage(action.toStorage()),
          action,
          reason: 'round-trip failed for $action',
        );
        // Each token is non-empty.
        expect(action.toStorage(), isNotEmpty, reason: '$action');
      }

      // The 7 tokens are unique (no collision that would silently remap a cell).
      final tokens = ReaderAction.values.map((a) => a.toStorage()).toList();
      expect(tokens.toSet(), hasLength(7));
    });

    test('TC-A-ENUM-003 unknown / empty token decodes to none (forward-compat)',
        () {
      // A future/removed name, junk, and the empty string all decode to the safe
      // no-op — never throwing.
      expect(ReaderAction.fromStorage('autoscroll'), ReaderAction.none);
      expect(ReaderAction.fromStorage('garbage'), ReaderAction.none);
      expect(ReaderAction.fromStorage(''), ReaderAction.none);
    });
  });
}
