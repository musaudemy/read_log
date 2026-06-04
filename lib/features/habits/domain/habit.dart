import 'package:equatable/equatable.dart';

/// The kind of a reading habit. Stored as TEXT (not an enum index) so the
/// enum is rename-safe; the **single** storage mapping lives here and is reused
/// by the repository mapper *and* the backup DTO (Eng Q-4 — no second parser).
enum HabitType {
  /// "Read anything today" — met when the day's total pages read is `> 0`.
  yesno,

  /// "Read ≥ N pages a day" — met when the day's total reaches the target.
  count;

  /// The canonical persisted token for this type (`'yesno'` | `'count'`).
  String toStorage() => name;

  /// Parses the persisted token back to a [HabitType].
  ///
  /// Throws a [FormatException] on an unknown value — there is no silent
  /// default, because the backup reader relies on this to reject corrupt files
  /// (TC-HENG-MAP-005).
  static HabitType fromStorage(String value) {
    switch (value) {
      case 'yesno':
        return HabitType.yesno;
      case 'count':
        return HabitType.count;
      default:
        throw FormatException('Unknown habit type: "$value"');
    }
  }
}

/// A user-defined reading **goal** — the framework-free domain entity the UI
/// and cubits consume (the repository maps Drift `HabitRow`s to this).
///
/// There is no per-day check-in: the daily ✓/✗ grid is *derived* from the
/// reading data via `HabitEngine.isMet` (parent decision: fully derived).
class Habit extends Equatable {
  const Habit({
    required this.id,
    required this.name,
    required this.type,
    required this.createdAt,
    this.targetPages,
    this.archivedAt,
    this.sortOrder = 0,
    this.categoryId,
  });

  /// Persistent id. `0` is allowed for an unsaved draft.
  final int id;

  /// Habit name (non-empty enforced at the form layer).
  final String name;

  /// `yesno` or `count`.
  final HabitType type;

  /// Daily page target — required (≥1) for [HabitType.count]; `null` for
  /// [HabitType.yesno].
  final int? targetPages;

  final DateTime createdAt;

  /// Soft-archive instant; `null` while active. Archiving keeps history but
  /// hides the habit from the active list (ACH-02).
  final DateTime? archivedAt;

  /// Stable list ordering; lower sorts first.
  final int sortOrder;

  /// Forward-compatible category hook (always `null` this iteration).
  final int? categoryId;

  /// Whether this is a count-type goal.
  bool get isCount => type == HabitType.count;

  /// Whether the habit is currently archived (hidden from the active list).
  bool get isArchived => archivedAt != null;

  /// Whether `(type, targetPages)` form a valid goal: a `count` habit requires
  /// a target `≥ 1`; a `yesno` habit must carry no target. The single shape
  /// rule, reused by the form cubit and the repository.
  bool get isValid => isValidShape(type, targetPages);

  /// Pure validity check for a `(type, target)` pair (see [isValid]). Static so
  /// the form can validate a draft before constructing a [Habit].
  static bool isValidShape(HabitType type, int? targetPages) => switch (type) {
        HabitType.yesno => targetPages == null,
        HabitType.count => targetPages != null && targetPages >= 1,
      };

  /// A copy with selected fields replaced. `archivedAt` / `targetPages` /
  /// `categoryId` cannot be *cleared* to null through this helper (a `null`
  /// argument means "unchanged"); the repository owns archive/unarchive and
  /// type-driven target clearing explicitly.
  Habit copyWith({
    int? id,
    String? name,
    HabitType? type,
    int? targetPages,
    DateTime? createdAt,
    DateTime? archivedAt,
    int? sortOrder,
    int? categoryId,
  }) =>
      Habit(
        id: id ?? this.id,
        name: name ?? this.name,
        type: type ?? this.type,
        targetPages: targetPages ?? this.targetPages,
        createdAt: createdAt ?? this.createdAt,
        archivedAt: archivedAt ?? this.archivedAt,
        sortOrder: sortOrder ?? this.sortOrder,
        categoryId: categoryId ?? this.categoryId,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        type,
        targetPages,
        createdAt,
        archivedAt,
        sortOrder,
        categoryId,
      ];
}
