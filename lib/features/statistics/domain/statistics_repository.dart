import 'package:equatable/equatable.dart';

import '../../../core/utils/date_range.dart';

/// Pages read on one civil day, for the chart series.
///
/// [Equatable] so two series with the same days/values compare equal — this
/// lets [StatisticsState] suppress an identical re-emit and avoid rebuilding
/// the chart (AC-NF3).
class DayPages extends Equatable {
  const DayPages(this.date, this.pages);

  /// Civil date (local midnight).
  final DateTime date;

  /// Pages read that day (zero-filled days included by the repository).
  final int pages;

  @override
  List<Object?> get props => [date, pages];
}

/// Pages read by one book within a period, for the per-book breakdown.
///
/// [Equatable] so an identical breakdown compares equal (see [DayPages]).
class BookPages extends Equatable {
  const BookPages(this.bookId, this.title, this.pages);

  final int bookId;
  final String title;
  final int pages;

  @override
  List<Object?> get props => [bookId, title, pages];
}

/// The statistics data contract consumed by the statistics cubits.
///
/// All queries are anchored on an **injected** `now`/`anchor` (no hidden
/// `DateTime.now()`). The today-total is a reactive `Stream` so the headline
/// updates live (AC-08/09). Aggregation SUMs come pre-computed from the DAO.
abstract interface class StatisticsRepository {
  /// Reactive total pages read **today** (the civil day of [now]) across all
  /// books — the app-bar headline. Emits on every relevant write.
  Stream<int> watchTodayTotal(DateTime now);

  /// One-shot total pages read across all books for [period] anchored at
  /// [anchor].
  Future<int> totalForPeriod(Period period, {required DateTime anchor});

  /// Per-day series for [period] anchored at [anchor], **zero-filled** across
  /// every civil day in the range (ascending) so charts render a continuous
  /// axis (AC-10).
  Future<List<DayPages>> seriesForPeriod(
    Period period, {
    required DateTime anchor,
  });

  /// Per-book breakdown for [period] anchored at [anchor], descending by pages,
  /// resolving each book's title (AC-11).
  Future<List<BookPages>> breakdownForPeriod(
    Period period, {
    required DateTime anchor,
  });

  /// The current reading streak as of [now] — consecutive logged days ending
  /// today (if logged) else yesterday (AC-20).
  Future<int> currentStreak(DateTime now);

  /// Reactive variant of [currentStreak] so the chip updates live on writes.
  Stream<int> watchCurrentStreak(DateTime now);
}
