import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/failures.dart';
import '../../../../core/utils/result.dart';
import '../../domain/habit.dart';
import '../../domain/habit_repository.dart';

part 'habit_form_state.dart';

/// Drives the add / edit habit form (one cubit reused for both — ACH-01/02).
///
/// Validation lives here, not in the widgets, and reuses `Habit.isValidShape`
/// so the `(type, target)` shape rule has a single source of truth:
///  * `name` is required (non-blank);
///  * a `count` habit needs a `target ≥ 1`;
///  * a `yesno` habit carries **no** target.
///
/// Switching the type to `yesno` **clears** the target (no stale value, no
/// hidden "always met"); switching to `count` shows the now-required field
/// (TC-HBLOC-FORM-007/008). On a valid submit it calls `repo.addHabit` /
/// `repo.updateHabit` and **returns the [Result]** (a synthesized
/// [ValidationFailure] result when validation fails) so the caller has the typed
/// outcome — no bespoke error strings (Eng Q-3). The same outcome is mirrored on
/// the emitted state for the page.
class HabitFormCubit extends Cubit<HabitFormState> {
  HabitFormCubit(
    this._repository, {
    Habit? editing,
    DateTime Function() clock = DateTime.now,
  })  : _editing = editing,
        _clock = clock,
        super(HabitFormState.initial(editing));

  final HabitRepository _repository;
  final Habit? _editing;
  final DateTime Function() _clock;

  /// Whether this form edits an existing habit (vs. adding a new one).
  bool get isEditing => _editing != null;

  /// The habit being edited (or null when adding) — the page uses it to decide
  /// whether a target change needs the "re-evaluates your whole history"
  /// confirm (Dec 4B).
  Habit? get editing => _editing;

  // ---- Field changes (clear that field's error as the user types) -----------

  void nameChanged(String value) {
    emit(state.copyWith(name: value, clearNameError: true, resetStatus: true));
  }

  void targetChanged(String value) {
    emit(
      state.copyWith(target: value, clearTargetError: true, resetStatus: true),
    );
  }

  /// Switches the habit type. To `yesno` clears the target (and its error); to
  /// `count` reveals the now-required target field (TC-HBLOC-FORM-007/008).
  void typeChanged(HabitType type) {
    if (type == state.type) return;
    if (type == HabitType.yesno) {
      emit(
        state.copyWith(
          type: HabitType.yesno,
          target: '',
          clearTargetError: true,
          resetStatus: true,
        ),
      );
    } else {
      emit(state.copyWith(type: HabitType.count, resetStatus: true));
    }
  }

  // ---- Submit ---------------------------------------------------------------

  /// Validates the current values and, if valid, persists via the repo. Returns
  /// the write's [Result] (or a [ValidationFailure] result when invalid).
  Future<Result<void>> submit() async {
    final name = state.name.trim();
    final isCount = state.type == HabitType.count;
    final target = isCount ? int.tryParse(state.target.trim()) : null;

    String? nameError;
    String? targetError;

    if (name.isEmpty) {
      nameError = 'Name is required';
    }
    if (isCount && (target == null || target < 1)) {
      targetError = 'Enter a daily page target of at least 1';
    }

    if (nameError != null || targetError != null) {
      emit(
        state.copyWith(
          status: HabitFormStatus.failure,
          nameError: nameError,
          targetError: targetError,
          failure: const ValidationFailure('Please fix the errors above.'),
        ),
      );
      return Result.failure(
        ValidationFailure(nameError ?? targetError ?? 'Invalid input'),
      );
    }

    emit(state.copyWith(status: HabitFormStatus.submitting));

    final Result<void> result;
    if (_editing != null) {
      result = await _repository.updateHabit(
        _editing.copyWith(name: name, type: state.type).withTarget(target),
      );
    } else {
      final added = await _repository.addHabit(
        name: name,
        type: state.type,
        targetPages: target,
        now: _clock(),
      );
      result = added.when(
        onSuccess: (_) => const Result.success(null),
        onFailure: Result.failure,
      );
    }

    result.when(
      onSuccess: (_) => emit(state.copyWith(status: HabitFormStatus.success)),
      onFailure: (failure) => emit(
        state.copyWith(status: HabitFormStatus.failure, failure: failure),
      ),
    );
    return result;
  }
}

/// Local helper so the edit path can set a target to `null` (switching count →
/// yes/no), which `Habit.copyWith` intentionally cannot do (`null` there means
/// "unchanged"). The repository also normalizes target-by-type, so this only
/// makes the in-memory habit consistent with the chosen type before the write.
extension _HabitTarget on Habit {
  Habit withTarget(int? target) => Habit(
        id: id,
        name: name,
        type: type,
        targetPages: type == HabitType.count ? target : null,
        createdAt: createdAt,
        archivedAt: archivedAt,
        sortOrder: sortOrder,
        categoryId: categoryId,
      );
}
