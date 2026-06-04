// Civil-date helper specs (SP-04). ISO yyyy-MM-dd produce/parse, used by the
// DB layer (ReadingEntries.date TEXT). DST/timezone-proof: civil date only.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/utils/date_x.dart';

void main() {
  group('civilDate -> ISO yyyy-MM-dd string', () {
    test('zero-pads month and day', () {
      expect(civilDate(DateTime(2026, 6, 1)), '2026-06-01');
      expect(civilDate(DateTime(2026, 12, 31)), '2026-12-31');
      expect(civilDate(DateTime(2024, 2, 29)), '2024-02-29');
    });
    test('ignores time-of-day component (civil date only)', () {
      expect(civilDate(DateTime(2026, 6, 1, 23, 59, 59)), '2026-06-01');
      expect(civilDate(DateTime(2026, 6, 1, 0, 0, 0)), '2026-06-01');
    });
  });

  group('parseCivilDate -> DateTime at local midnight', () {
    test('parses ISO string to midnight DateTime', () {
      final dt = parseCivilDate('2026-06-01');
      expect([dt.year, dt.month, dt.day], [2026, 6, 1]);
      expect([dt.hour, dt.minute, dt.second], [0, 0, 0]);
    });
    test('round-trips with civilDate', () {
      const iso = '2026-03-08';
      expect(civilDate(parseCivilDate(iso)), iso);
    });
    test('DateOnly extension mirrors civilDate', () {
      expect(DateTime(2026, 6, 1, 14, 30).civilDate, '2026-06-01');
    });
    test('throws FormatException on malformed input (wrong part count)', () {
      expect(() => parseCivilDate('2026-06'), throwsFormatException);
      expect(() => parseCivilDate('not-a-date-string'), throwsFormatException);
    });
  });
}
