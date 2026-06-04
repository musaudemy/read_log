// ReadingEntry value-object specs (SP-04). Equatable value semantics.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/progress/reading_entry.dart';

void main() {
  final date = DateTime(2026, 6, 1);

  ReadingEntry make({
    int bookId = 1,
    DateTime? date,
    int endPage = 60,
    int pagesRead = 40,
  }) =>
      ReadingEntry(
        bookId: bookId,
        date: date ?? DateTime(2026, 6, 1),
        endPage: endPage,
        pagesRead: pagesRead,
      );

  test('holds its fields', () {
    final e = make();
    expect(e.bookId, 1);
    expect(e.date, date);
    expect(e.endPage, 60);
    expect(e.pagesRead, 40);
  });

  test('equal entries are == and share hashCode', () {
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
  });

  test('differing field breaks equality (props complete)', () {
    expect(make(bookId: 2), isNot(make(bookId: 1)));
    expect(make(endPage: 61), isNot(make(endPage: 60)));
    expect(make(pagesRead: 41), isNot(make(pagesRead: 40)));
    expect(make(date: DateTime(2026, 6, 2)), isNot(make(date: date)));
  });
}
