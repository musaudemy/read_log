// Shared HH:mm validator specs (test-specs §8.1 — TC-REM-VAL-001..005).
//
// One canonical, zero-padded 24-hour format reused by the reminder form and the
// backup reader. `isValidHhmm` is the non-throwing predicate; `parseHhmm` is the
// strict reader that throws FormatException (the backup-reader contract).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/hhmm.dart';

void main() {
  group('isValidHhmm', () {
    test('TC-REM-VAL-001 "20:30" is valid', () {
      expect(isValidHhmm('20:30'), isTrue);
    });

    test('TC-REM-VAL-002 boundaries "00:00" and "23:59" are valid', () {
      expect(isValidHhmm('00:00'), isTrue);
      expect(isValidHhmm('23:59'), isTrue);
    });

    test('TC-REM-VAL-003 "24:00" is invalid (hour out of range)', () {
      expect(isValidHhmm('24:00'), isFalse);
    });

    test(
      'TC-REM-VAL-004 zero-padded required: "7:5" and "7:05" are invalid; '
      'only "07:05" is valid',
      () {
        expect(isValidHhmm('7:5'), isFalse);
        expect(isValidHhmm('7:05'), isFalse);
        expect(isValidHhmm('07:05'), isTrue);
      },
    );

    test('TC-REM-VAL-005 "8am" / "" / "20-30" are invalid', () {
      expect(isValidHhmm('8am'), isFalse);
      expect(isValidHhmm(''), isFalse);
      expect(isValidHhmm('20-30'), isFalse);
    });

    test('null is invalid (null-safe)', () {
      expect(isValidHhmm(null), isFalse);
    });

    test('trailing junk is rejected (anchored)', () {
      expect(isValidHhmm('20:30x'), isFalse);
      expect(isValidHhmm(' 20:30'), isFalse);
    });
  });

  group('parseHhmm', () {
    test('parses a canonical value into hour/minute', () {
      final t = parseHhmm('07:05');
      expect(t.hour, 7);
      expect(t.minute, 5);
      expect(t.formatted, '07:05');
    });

    test('round-trips through formatted', () {
      expect(parseHhmm('23:59').formatted, '23:59');
      expect(parseHhmm('00:00').formatted, '00:00');
    });

    test('TC-REM-VAL-005 throws FormatException on a bad value', () {
      expect(() => parseHhmm('8am'), throwsFormatException);
      expect(() => parseHhmm('7:05'), throwsFormatException);
      expect(() => parseHhmm('24:00'), throwsFormatException);
      expect(() => parseHhmm(''), throwsFormatException);
    });

    test('HhmmTime equality + hashCode', () {
      expect(const HhmmTime(20, 30), const HhmmTime(20, 30));
      expect(
        const HhmmTime(20, 30).hashCode,
        const HhmmTime(20, 30).hashCode,
      );
      expect(const HhmmTime(20, 30) == const HhmmTime(7, 5), isFalse);
    });
  });
}
