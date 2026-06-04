part of 'habit_form_cubit.dart';

/// Where the submit currently is, so the page can show a spinner / pop / snack.
enum HabitFormStatus { editing, submitting, success, failure }

/// Immutable form snapshot for [HabitFormCubit] (add **and** edit).
///
/// Mirrors `BookFormState`: the raw field values plus externally-driven,
/// per-field error strings (the cubit owns validation — inline errors, no
/// silent clamp). [Equatable] so identical states don't rebuild.
class HabitFormState extends Equatable {
  const HabitFormState({
    required this.name,
    required this.type,
    required this.target,
    this.nameError,
    this.targetError,
    this.status = HabitFormStatus.editing,
    this.failure,
  });

  /// The empty add form (yes/no by default — the simplest habit).
  factory HabitFormState.initial(Habit? editing) {
    if (editing == null) {
      return const HabitFormState(name: '', type: HabitType.yesno, target: '');
    }
    return HabitFormState(
      name: editing.name,
      type: editing.type,
      target: editing.targetPages?.toString() ?? '',
    );
  }

  /// Current habit name.
  final String name;

  /// Selected habit type (Yes/No · Count).
  final HabitType type;

  /// Raw target text (only meaningful for [HabitType.count]); empty for yes/no.
  final String target;

  /// Inline error for the name field, or null when valid/pristine.
  final String? nameError;

  /// Inline error for the target field, or null when valid/pristine/hidden.
  final String? targetError;

  /// Submit lifecycle.
  final HabitFormStatus status;

  /// The non-field failure from the repo (surfaced as a snackbar), if any.
  final Failure? failure;

  /// Whether the target field is shown (count only).
  bool get showsTarget => type == HabitType.count;

  bool get isSubmitting => status == HabitFormStatus.submitting;
  bool get isSuccess => status == HabitFormStatus.success;

  HabitFormState copyWith({
    String? name,
    HabitType? type,
    String? target,
    String? nameError,
    String? targetError,
    HabitFormStatus? status,
    Failure? failure,
    bool clearNameError = false,
    bool clearTargetError = false,
    bool resetStatus = false,
  }) {
    return HabitFormState(
      name: name ?? this.name,
      type: type ?? this.type,
      target: target ?? this.target,
      nameError: clearNameError ? null : (nameError ?? this.nameError),
      targetError: clearTargetError ? null : (targetError ?? this.targetError),
      status: resetStatus ? HabitFormStatus.editing : (status ?? this.status),
      failure: failure ?? this.failure,
    );
  }

  @override
  List<Object?> get props =>
      [name, type, target, nameError, targetError, status, failure];
}
