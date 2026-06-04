import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A thin, fully-rounded linear progress indicator for a book's percent read
/// (AC-04). Takes a [value] fraction in `[0, 1]`; out-of-range inputs are
/// **clamped** defensively so callers can pass raw `current / total` without a
/// guard and the bar never renders past its track (TC-WID-PROG-001).
///
/// Colors come from the theme — the track is a muted
/// `surfaceContainerHighest`, the fill is the brand `primary` — so it reads
/// correctly in both light and dark (SP-02 AC-3). Height defaults to a slim
/// 6dp to keep the list rows airy.
///
/// ```dart
/// ProgressBar(value: ProgressEngine.progressFraction(current, total))
/// ```
class ProgressBar extends StatelessWidget {
  const ProgressBar({
    required this.value,
    this.height = 6,
    this.semanticLabel,
    super.key,
  });

  /// Progress fraction; values outside `[0, 1]` are clamped.
  final double value;

  /// Track thickness in logical pixels.
  final double height;

  /// Optional screen-reader label (e.g. "50% read").
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final clamped = value.clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(AppRadius.pill)),
      child: LinearProgressIndicator(
        value: clamped,
        minHeight: height,
        backgroundColor: colorScheme.surfaceContainerHighest,
        color: colorScheme.primary,
        semanticsLabel: semanticLabel,
        // Express the value textually for screen readers when a label is set.
        semanticsValue:
            semanticLabel == null ? null : '${(clamped * 100).round()}%',
      ),
    );
  }
}
