import 'package:flutter/material.dart';

/// A `◂ window-label ▸` navigator for the analytics window (AC-G4/G5/G6).
///
/// Thin and stateless: it renders the current window [label] (+ optional window
/// [total]) between two stepper buttons and calls [onPrev]/[onNext] — the cubit
/// owns the anchor. The **next** button is **disabled when [canGoNext] is
/// false** (D-FUTURE: no paging into empty future windows); prev is always
/// available (history is unbounded backwards).
///
/// Tokens-only styling; built on M3 [IconButton] so it inherits theme states
/// (a disabled button greys out automatically).
class PeriodNavigator extends StatelessWidget {
  const PeriodNavigator({
    required this.label,
    required this.canGoNext,
    required this.onPrev,
    required this.onNext,
    this.total,
    super.key,
  });

  /// The current window label (e.g. `June 2026` / `Apr – Jun 2026`).
  final String label;

  /// Whether paging **forward** is allowed (false ⇒ next is disabled —
  /// D-FUTURE).
  final bool canGoNext;

  /// Called when the user taps the previous-window stepper.
  final VoidCallback onPrev;

  /// Called when the user taps the next-window stepper (only when [canGoNext]).
  final VoidCallback onNext;

  /// Optional window total pages, shown under the [label].
  final int? total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = this.total;

    return Row(
      key: const Key('period_navigator'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          key: const Key('period_nav_prev'),
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous',
          onPressed: onPrev,
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (total != null)
                Text(
                  '$total ${total == 1 ? 'page' : 'pages'}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          key: const Key('period_nav_next'),
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Next',
          // D-FUTURE: disabled (null onPressed) when already at the present.
          onPressed: canGoNext ? onNext : null,
        ),
      ],
    );
  }
}
