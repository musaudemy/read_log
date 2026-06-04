// zeroFillByDate specs (test-specs §5 RDU Q-2) — the shared
// `sumByDateInRange → byDate map → daysIn zero-fill` skeleton extracted to
// core/utils and reused by HabitRepositoryImpl.watchHistory AND
// StatisticsRepositoryImpl.seriesForPeriod.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/database/daos/reading_entry_dao.dart';
import 'package:read_log/core/utils/date_range.dart';
import 'package:read_log/core/utils/date_x.dart';
import 'package:read_log/core/utils/zero_fill.dart';

void main() {
  DateRange range(String start, String end) =>
      DateRange(parseCivilDate(start), parseCivilDate(end));

  test('zero-fills every civil day in the range, ascending', () {
    const rows = [
      DatePagesRow('2026-06-02', 20),
      DatePagesRow('2026-06-04', 35),
    ];
    final filled = zeroFillByDate(rows, range('2026-06-01', '2026-06-05'));

    expect(filled.map((e) => e.date.civilDate).toList(), [
      '2026-06-01',
      '2026-06-02',
      '2026-06-03',
      '2026-06-04',
      '2026-06-05',
    ]);
    expect(filled.map((e) => e.pages).toList(), [0, 20, 0, 35, 0]);
  });

  test('empty rows → every day zero-filled', () {
    final r = range('2026-06-01', '2026-06-03');
    final filled = zeroFillByDate(const <DatePagesRow>[], r);
    expect(filled.length, 3);
    expect(filled.every((e) => e.pages == 0), isTrue);
  });

  test('rows outside the range are ignored (only the range axis is produced)',
      () {
    const rows = [
      DatePagesRow('2026-05-20', 99), // before range
      DatePagesRow('2026-06-02', 10),
      DatePagesRow('2026-07-01', 99), // after range
    ];
    final filled = zeroFillByDate(rows, range('2026-06-01', '2026-06-03'));
    expect(filled.length, 3);
    final byIso = {for (final e in filled) e.date.civilDate: e.pages};
    expect(byIso, {
      '2026-06-01': 0,
      '2026-06-02': 10,
      '2026-06-03': 0,
    });
  });

  test('DST week (US 2026-03-08) yields exactly 7 civil days', () {
    final filled = zeroFillByDate(
      const <DatePagesRow>[],
      range('2026-03-08', '2026-03-14'),
    );
    expect(filled.length, 7);
    expect(filled.first.date.civilDate, '2026-03-08');
    expect(filled.last.date.civilDate, '2026-03-14');
  });
}
