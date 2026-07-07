import 'package:equatable/equatable.dart';

import '../../../core/utils/date_range.dart';
import '../../../core/utils/date_x.dart';
import 'statistics_repository.dart';

/// One book's contribution to a stacked bucket bar (the Week view): its [pages]
/// in the bucket plus a stable [colorIndex] — the book's rank among the window's
/// books — so the SAME book paints the same color in every week bar and the
/// legend. Framework-free; the widget resolves [colorIndex] → a color via the
/// book-bar palette.
class StackSegment extends Equatable {
  const StackSegment({
    required this.bookId,
    required this.title,
    required this.pages,
    required this.colorIndex,
  });

  final int bookId;
  final String title;
  final int pages;
  final int colorIndex;

  @override
  List<Object?> get props => [bookId, title, pages, colorIndex];
}

/// A week bucket broken down by book — the Week view's stacked bar. [segments]
/// are ordered by descending pages (so the biggest contributor leads the bar);
/// [total] is their sum. Framework-free value type. [Equatable] so an identical
/// fold compares equal (suppresses redundant rebuilds).
class StackedBucket extends Equatable {
  const StackedBucket({
    required this.range,
    required this.total,
    required this.segments,
  });

  /// The civil-date sub-range this bucket spans (a whole Mon–Sun week).
  final DateRange range;

  /// Total pages read across every book in [range].
  final int total;

  /// Per-book contributions, descending by pages.
  final List<StackSegment> segments;

  @override
  List<Object?> get props => [range, total, segments];
}

/// Folds per-`(book, day)` [rows] into the whole Mon–Sun weeks of [span] — one
/// [StackedBucket] per week, each carrying its books' summed pages as descending
/// [StackSegment]s. [colorIndexByBook] assigns each book its stable color rank
/// (typically its index in the window's per-book breakdown). A week with no
/// reading yields an empty-segment, zero-total bucket (the axis stays continuous).
///
/// A pure fold of an already-queried list (≤ books × days rows) — no SQL, no
/// business rule. DST-safe via [DateRange.weeksIn] / [DateRange.startOfWeek].
List<StackedBucket> foldStacksByWeek(
  List<BookDayPages> rows,
  DateRange span,
  Map<int, int> colorIndexByBook,
) {
  // weekStartIso → bookId → accumulated (title, pages) for that book that week.
  final byWeek = <String, Map<int, BookDayPages>>{};
  for (final r in rows) {
    final weekStart = civilDate(DateRange.startOfWeek(r.date));
    final books = byWeek.putIfAbsent(weekStart, () => <int, BookDayPages>{});
    final existing = books[r.bookId];
    books[r.bookId] = existing == null
        ? r
        : BookDayPages(r.bookId, r.title, r.date, existing.pages + r.pages);
  }

  return [
    for (final week in DateRange.weeksIn(span))
      _bucketFor(week, byWeek[civilDate(week.start)], colorIndexByBook),
  ];
}

StackedBucket _bucketFor(
  DateRange week,
  Map<int, BookDayPages>? books,
  Map<int, int> colorIndexByBook,
) {
  final segments = <StackSegment>[
    if (books != null)
      for (final b in books.values)
        if (b.pages > 0)
          StackSegment(
            bookId: b.bookId,
            title: b.title,
            pages: b.pages,
            colorIndex: colorIndexByBook[b.bookId] ?? 0,
          ),
  ]..sort((a, c) => c.pages.compareTo(a.pages));
  final total = segments.fold<int>(0, (sum, s) => sum + s.pages);
  return StackedBucket(range: week, total: total, segments: segments);
}
