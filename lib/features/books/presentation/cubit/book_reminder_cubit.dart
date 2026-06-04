import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/notifications/reminder_scheduler.dart';
import '../../domain/book.dart';
import '../../domain/book_repository.dart';

part 'book_reminder_state.dart';

/// Drives the per-book "Daily reminder" switch + time picker (SP-H4 / §7.4).
///
/// Orchestrates the three sides of a reminder so the widget stays dumb:
///  1. **permission** — on the first *enable*, ask the OS
///     (`scheduler.requestPermission`). Denied ⇒ emit a [BookReminderDenied]
///     hint and **leave the toggle off** (nothing persisted, nothing scheduled
///     — TC-HBLOC-REM-002/003);
///  2. **persistence** — `repo.setReminder(enabled, time)` writes the intent so
///     it survives reschedule-on-start/boot;
///  3. **scheduling** — `scheduler.scheduleBookReminder` / `cancelBookReminder`
///     arms or drops the OS notification, keyed by the book's stable id (so a
///     time change overwrites rather than duplicates — TC-HBLOC-REM-005).
///
/// State carries the *current* `enabled`/`time` so the switch + picker render
/// from the cubit, and the transient last-action ([BookReminderStatus]) so the
/// page can surface a denied/error hint without rebuilding the controls.
class BookReminderCubit extends Cubit<BookReminderState> {
  BookReminderCubit(
    this._repository,
    this._scheduler, {
    required Book book,
  })  : _book = book,
        super(BookReminderState.initial(book));

  final BookRepository _repository;
  final ReminderScheduler _scheduler;
  Book _book;

  /// Enables (or re-times) the reminder at canonical `HH:mm` [time].
  ///
  /// Asks for permission only when turning the reminder **on** from off; a
  /// time-change while already enabled skips the prompt (permission is already
  /// held). On denial nothing is persisted/scheduled and the toggle stays off.
  Future<void> enable(String time) async {
    final wasEnabled = state.enabled;

    if (!wasEnabled) {
      final granted = await _scheduler.requestPermission();
      if (!granted) {
        // Degrade: keep it off, tell the user where to enable it. No throw.
        emit(
          state.copyWith(
            enabled: false,
            status: BookReminderStatus.permissionDenied,
          ),
        );
        return;
      }
    }

    final result = await _repository.setReminder(
      _book.id,
      enabled: true,
      time: time,
    );

    await result.when(
      onSuccess: (_) async {
        await _scheduler.scheduleBookReminder(_book.id, _book.title, time);
        _book = _book.copyWith(reminderEnabled: true, reminderTime: time);
        emit(
          state.copyWith(
            enabled: true,
            time: time,
            status: BookReminderStatus.idle,
          ),
        );
      },
      onFailure: (failure) async => emit(
        state.copyWith(
          status: BookReminderStatus.error,
          errorMessage: failure.message,
        ),
      ),
    );
  }

  /// Disables the reminder: clears the persisted intent and cancels the OS
  /// notification (TC-HBLOC-REM-004 / AC5).
  Future<void> disable() async {
    final result = await _repository.setReminder(_book.id, enabled: false);

    await result.when(
      onSuccess: (_) async {
        await _scheduler.cancelBookReminder(_book.id);
        _book = _book.copyWith(reminderEnabled: false, clearReminderTime: true);
        emit(
          state.copyWith(
            enabled: false,
            clearTime: true,
            status: BookReminderStatus.idle,
          ),
        );
      },
      onFailure: (failure) async => emit(
        state.copyWith(
          status: BookReminderStatus.error,
          errorMessage: failure.message,
        ),
      ),
    );
  }

  /// Convenience for the switch: route to [enable]/[disable] by [on], using
  /// [time] (the picker's current value) when turning on.
  Future<void> toggle({required bool on, required String time}) =>
      on ? enable(time) : disable();
}
