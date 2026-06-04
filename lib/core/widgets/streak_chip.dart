import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A read-only "🔥 N days" pill showing the current reading streak (AC-20),
/// shown on the Statistics screen (SP-06). It is informational only — not a
/// goal and not interactive.
///
/// Copy follows the streak semantics in the test specs: the run ending today
/// (or yesterday if today isn't logged yet) — the widget just renders the
/// [count] it is handed. Grammar is singular-aware: *"🔥 1 day"* vs
/// *"🔥 3 days"*.
///
/// A zero streak is **hidden by default** ([hideWhenZero]) so an empty streak
/// doesn't add chrome to a fresh account (TC-WID-STREAK-001, "renders/hidden
/// per spec"). Pass `hideWhenZero: false` to always render the pill.
///
/// Colors use the semantic *success* family from [AppSemanticColors] so the
/// flame pill stays legible in both themes (SP-02 AC-3).
///
/// ```dart
/// StreakChip(count: state.streak)
/// ```
class StreakChip extends StatelessWidget {
  const StreakChip({
    required this.count,
    this.hideWhenZero = true,
    super.key,
  });

  /// Number of consecutive logged days.
  final int count;

  /// When true (default), a [count] of 0 renders nothing.
  final bool hideWhenZero;

  @override
  Widget build(BuildContext context) {
    if (count <= 0 && hideWhenZero) {
      return const SizedBox.shrink();
    }

    final semantic = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final dayWord = count == 1 ? 'day' : 'days';
    final label = '$count $dayWord';

    return Semantics(
      label: 'Reading streak: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: semantic.successContainer,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The flame is decorative; the count carries the meaning.
            const Text('🔥', style: TextStyle(fontSize: 14)),
            const SizedBox(width: AppSpacing.xs),
            Text(
              label,
              style: textTheme.labelMedium?.copyWith(
                color: semantic.onSuccessContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
