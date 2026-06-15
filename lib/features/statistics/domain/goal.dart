import 'package:equatable/equatable.dart';

/// A reading **goal** value object (schema v8 — goals-and-analytics).
///
/// Framework-free (no Flutter/Drift import — `statistics/domain` is covered by
/// the purity grep gate). A goal is just a [period]-keyed target whose daily
/// achievement is derived from reading via `GoalEngine.isMet`.
///
/// [period] is a stable string token (`'daily'` for now). `targetPages >= 1` is
/// validated at the repository/form layer (mirroring the old `Habit`); this
/// value object holds whatever the store returned. [Equatable] so two identical
/// goals compare equal (lets cubit states suppress an identical re-emit).
class Goal extends Equatable {
  const Goal({
    required this.period,
    required this.targetPages,
    required this.createdAt,
    required this.updatedAt,
  });

  /// The (only-for-now) daily goal period token.
  static const String dailyPeriod = 'daily';

  /// The goal period as a stable token (`'daily'`).
  final String period;

  /// The daily page target (`>= 1`, enforced at the repo/form layer).
  final int targetPages;

  /// When the goal row was created.
  final DateTime createdAt;

  /// When the goal row was last written.
  final DateTime updatedAt;

  @override
  List<Object?> get props => [period, targetPages, createdAt, updatedAt];
}
