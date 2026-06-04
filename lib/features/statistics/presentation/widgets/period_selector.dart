import 'package:flutter/material.dart';

import '../../../../core/utils/date_range.dart';

/// A Day / Week / Month segmented control for the Statistics screen (AC-10).
///
/// Thin and stateless: it renders the [selected] period and calls [onChanged]
/// when the user taps a different segment — the cubit owns the selection. Built
/// on Material 3 [SegmentedButton] so it inherits theme styling (SP-02); no raw
/// colors here.
class PeriodSelector extends StatelessWidget {
  const PeriodSelector({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  /// The currently selected period (reflected as the highlighted segment).
  final Period selected;

  /// Called with the tapped period when it differs from [selected].
  final ValueChanged<Period> onChanged;

  static const Map<Period, String> _labels = {
    Period.day: 'Day',
    Period.week: 'Week',
    Period.month: 'Month',
  };

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<Period>(
      // No multi-select / no empty-select: exactly one period is always active.
      segments: [
        for (final period in Period.values)
          ButtonSegment<Period>(
            value: period,
            label: Text(_labels[period]!),
          ),
      ],
      selected: {selected},
      showSelectedIcon: false,
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}
