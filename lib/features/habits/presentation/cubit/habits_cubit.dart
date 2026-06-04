import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/database/daos/reading_entry_dao.dart';
import '../../../../core/progress/progress_engine.dart';
import '../../../../core/utils/date_range.dart';
import '../../../../core/utils/date_x.dart';
import '../../../../core/utils/zero_fill.dart';
import '../../../statistics/presentation/cubit/today_total_cubit.dart';
import '../../domain/habit.dart';
import '../../domain/habit_day.dart';
import '../../domain/habit_engine.dart';
import '../../domain/habit_repository.dart';

part 'habits_state.dart';

/// How many recent ✓/✗ cells each tile shows (newest→oldest).
const int kHabitTileRecentDays = 14;

/// The civil-day window the **single** shared per-day-totals subscription spans,
/// ending today. Wide enough to render the recent run *and* compute a tile-level
/// current streak from the met-days inside it (the detail page shows the full
/// current/best streak). A streak longer than this window is clamped at the
/// window length for the tile glance — an intentional, cheap approximation that
/// keeps the list to **one** stream (P-1) instead of one per habit.
const int kHabitListWindowDays = 60;

/// Drives the **Habits tab**: the list of active habits, each with its recent
/// ✓/✗ run, current streak, and a "pages to go today" nudge.
///
/// **Single subscription (Eng P-1):** the cubit watches `watchActiveHabits()`
/// for the list **and** opens exactly **one** subscription to the shared
/// per-day-totals stream (`ReadingEntryDao.watchSumByDateInRange`) for the list
/// window — *not* one DAO stream per tile. Each habit's ✓/✗ and streak are then
/// computed **in-memory** by applying `HabitEngine.isMet` to that one shared
/// per-day total. Both sources are merged on every emission so a row always
/// carries the latest habits *and* the latest totals (one firing never blanks
/// the other), which is also what makes the tiles update live when a page is
/// logged elsewhere (ACH-12).
///
/// **Midnight rollover (CEO E-3):** "today" is the civil date of the injected
/// [clock]. The cubit re-anchors the window on `AppLifecycleState.resumed`
/// **and** via the **same** next-local-midnight [MidnightScheduler] seam
/// `TodayTotalCubit` uses (the shared [scheduleWithRealTimer] default; tests
/// inject an inert one) — it does **not** duplicate that Timer mechanism. On
/// rollover the per-day-totals subscription is cancelled-before-resubscribe so
/// subscriptions never stack.
class HabitsCubit extends Cubit<HabitsState> with WidgetsBindingObserver {
  HabitsCubit(
    this._repository,
    this._entryDao, {
    DateTime Function() clock = DateTime.now,
    MidnightScheduler scheduler = scheduleWithRealTimer,
    bool observeLifecycle = true,
  })  : _clock = clock,
        _scheduler = scheduler,
        super(const HabitsLoading()) {
    if (observeLifecycle) {
      WidgetsBinding.instance.addObserver(this);
      _observingLifecycle = true;
    }
    _subscribeHabits();
    _resubscribeTotals();
  }

  final HabitRepository _repository;
  final ReadingEntryDao _entryDao;
  final DateTime Function() _clock;
  final MidnightScheduler _scheduler;

  StreamSubscription<List<Habit>>? _habitsSub;
  StreamSubscription<List<DatePagesRow>>? _totalsSub;
  TimerHandle? _midnightTimer;
  bool _observingLifecycle = false;

  /// Latest values from each source, merged on every emission so a row always
  /// carries both (one stream firing must not blank the other).
  List<Habit>? _habits;
  List<DatePagesRow>? _totals;

  /// The civil day the totals window is anchored on; used to detect a rollover.
  DateTime? _windowDay;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Resumed across midnight while backgrounded → re-anchor the window.
    if (state == AppLifecycleState.resumed) _maybeRollOver();
  }

  /// Re-anchor only if the civil day actually changed (a same-day resume is a
  /// no-op and never blanks the list).
  void _maybeRollOver() {
    final today = DateRange.startOfDay(_clock());
    if (_windowDay == null || today != _windowDay) _resubscribeTotals();
  }

  // ---- Subscriptions --------------------------------------------------------

  void _subscribeHabits() {
    _habitsSub = _repository.watchActiveHabits().listen(
      (habits) {
        _habits = habits;
        _emit();
      },
      onError: _onError,
    );
  }

  /// (Re)subscribes the **one** shared per-day-totals stream for the current
  /// window and arms the next-midnight timer. Cancels any prior subscription
  /// first, so exactly one totals listener is ever active (TC-HBLOC-LIST-006).
  void _resubscribeTotals() {
    final window = _window();
    final today = window.endInclusive;
    _windowDay = today;

    _totalsSub?.cancel();
    _totalsSub = _entryDao
        .watchSumByDateInRange(civilDate(window.start), civilDate(today))
        .listen(
      (rows) {
        _totals = rows;
        _emit();
      },
      onError: _onError,
    );

    _armMidnightTimer(today);
  }

  void _armMidnightTimer(DateTime today) {
    _midnightTimer?.cancel();
    final nextMidnight = DateTime(today.year, today.month, today.day + 1);
    _midnightTimer = _scheduler(nextMidnight, _resubscribeTotals);
  }

  // ---- Merge → state --------------------------------------------------------

  /// Builds the list once both sources have produced a value, so the first
  /// [HabitsLoaded] is complete rather than half-populated.
  void _emit() {
    final habits = _habits;
    final totals = _totals;
    if (habits == null || totals == null) return;

    final window = _window();
    // Zero-fill the shared per-day totals **once** for the whole window; every
    // habit reads its `isMet` from this same per-day series (P-1 — no per-tile
    // stream, no per-tile query).
    final points = zeroFillByDate(totals, window);

    final items = [
      for (final habit in habits) _itemFor(habit, points, window.endInclusive),
    ];
    emit(HabitsLoaded(items));
  }

  /// The list window: the last [kHabitListWindowDays] civil days ending today
  /// (today = the injected clock's civil date). The single source of the window
  /// bounds, shared by the totals subscription and the per-item build.
  DateRange _window() {
    final today = DateRange.startOfDay(_clock());
    final start = DateTime(
      today.year,
      today.month,
      today.day - (kHabitListWindowDays - 1),
    );
    return DateRange(start, today);
  }

  /// Computes one [HabitListItem] from the shared per-day [points] (ascending,
  /// zero-filled): the met grid (bounded at `archivedAt` for safety), the recent
  /// newest→oldest run, the current streak over the window's met-days, and the
  /// "pages to go today" nudge.
  HabitListItem _itemFor(
    Habit habit,
    List<DatePoint> points,
    DateTime today,
  ) {
    final todayIso = civilDate(today);
    // The full window grid for this habit (ascending), applying isMet in-memory.
    final grid = <HabitDay>[
      for (final p in points)
        if (!_isAfterArchive(habit, p.date))
          HabitDay(
            p.date,
            met: HabitEngine.isMet(habit.type, habit.targetPages, p.pages),
            isToday: civilDate(p.date) == todayIso,
          ),
    ];

    // Current streak from the SAME met-days the grid shows (never raw entry
    // dates — the documented anti-pattern). Clamped to the window length.
    final metDates = grid.where((d) => d.met).map((d) => d.date);
    final streak = ProgressEngine.currentStreak(metDates, today: today);

    // Recent run newest→oldest (today first), capped at the tile length.
    final recent = grid.reversed.take(kHabitTileRecentDays).toList();

    // Today's cell + the page nudge derive from the same met(today) boolean.
    final todayCell = grid.isNotEmpty && grid.last.isToday ? grid.last : null;
    final todayMet = todayCell?.met ?? false;
    final todayPages = points.isEmpty ? 0 : points.last.pages;
    final pagesToGo = (habit.isCount && !todayMet)
        ? ((habit.targetPages ?? 0) - todayPages).clamp(0, 1 << 31).toInt()
        : 0;

    return HabitListItem(
      habit: habit,
      recent: recent,
      streak: streak,
      todayMet: todayMet,
      pagesToGoToday: pagesToGo,
    );
  }

  /// Whether [date] falls strictly after the habit's archive civil day (so an
  /// archived habit's row shows no days after it was archived, mirroring the
  /// repository's bounded history).
  bool _isAfterArchive(Habit habit, DateTime date) {
    final archivedAt = habit.archivedAt;
    if (archivedAt == null) return false;
    return DateRange.startOfDay(date).isAfter(DateRange.startOfDay(archivedAt));
  }

  void _onError(Object error, StackTrace _) {
    emit(const HabitsError('Could not load your habits.'));
  }

  @override
  Future<void> close() async {
    if (_observingLifecycle) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _midnightTimer?.cancel();
    await _habitsSub?.cancel();
    await _totalsSub?.cancel();
    return super.close();
  }
}
