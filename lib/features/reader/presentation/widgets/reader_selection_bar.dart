import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../cubit/reader_cubit.dart';
import '../reader_selection_tracker.dart';

/// The selection-mode **top bar** (Epic C / C-S2 / AC-C5 — replaces the old slim
/// `_SelectingTextBar`): `← back · [copy] · [highlight ▾] · [add-bookmark]` on the
/// app chrome `ColorScheme`, with a 4-swatch highlight color row.
///
/// It listens to the [ReaderSelectionTracker]'s aggregated [ReaderSelection]
/// (the per-node `SelectionListener` capture — C-CRIT-1) so the copy / highlight
/// / add-bookmark actions are **enabled only when the selection is non-empty**
/// (TC-C-BAR-004); each acts on the CURRENT captured global range / model text:
///  * **back** → [ReaderCubit.exitSelectionMode] (returns to reading; no commit);
///  * **copy** → `Clipboard.setData` with the tracker's MODEL-reconstructed text
///    (not the clipboard / not a whitespace indent — TC-C-BAR-003);
///  * **highlight** → [ReaderCubit.addHighlight] with the **last-used color**;
///    the swatch row recolors with any of the 4 palette colors (ADR-C4);
///  * **add-bookmark** → [ReaderCubit.bookmarkSelection] (offset = selection
///    start, label = snippet).
///
/// Tokens-only (the swatch colors come from [HighlightPalette] — the single
/// day/night-aware color source).
class ReaderSelectionBar extends StatelessWidget {
  const ReaderSelectionBar({
    required this.cubit,
    required this.tracker,
    required this.palette,
    super.key,
  });

  /// The cubit the actions drive.
  final ReaderCubit cubit;

  /// The aggregating selection tracker (the live global range + model text).
  final ReaderSelectionTracker tracker;

  /// The active reading palette — drives the day/night-aware swatch colors.
  final ReadingPalette palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Positioned(
      key: const Key('reader_selection_bar'),
      top: 0,
      left: 0,
      right: 0,
      child: Material(
        color: colorScheme.surface,
        child: SafeArea(
          bottom: false,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: ValueListenableBuilder<ReaderSelection>(
              valueListenable: tracker.selection,
              builder: (context, selection, _) {
                // Actions act only on a NON-empty selection (TC-C-BAR-004).
                final enabled = !selection.isCollapsed;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      height: kToolbarHeight,
                      child: Row(
                        children: [
                          IconButton(
                            key: const Key('reader_selection_back'),
                            icon: const Icon(Icons.arrow_back),
                            tooltip: 'Done',
                            onPressed: cubit.exitSelectionMode,
                          ),
                          const Spacer(),
                          IconButton(
                            key: const Key('reader_selection_copy'),
                            icon: const Icon(Icons.copy_outlined),
                            tooltip: 'Copy',
                            onPressed: enabled
                                ? () => _copy(context, selection)
                                : null,
                          ),
                          IconButton(
                            key: const Key('reader_selection_highlight'),
                            icon: const Icon(Icons.brush_outlined),
                            tooltip: 'Highlight',
                            onPressed: enabled
                                ? () =>
                                    _highlight(selection, cubit.lastUsedColorId)
                                : null,
                          ),
                          IconButton(
                            key: const Key('reader_selection_bookmark'),
                            icon: const Icon(Icons.bookmark_add_outlined),
                            tooltip: 'Bookmark selection',
                            onPressed:
                                enabled ? () => _bookmark(selection) : null,
                          ),
                        ],
                      ),
                    ),
                    // The 4-swatch recolor row — tap a swatch to highlight the
                    // current selection with that color (it becomes last-used).
                    _SwatchRow(
                      palette: palette,
                      enabled: enabled,
                      onPick: (colorId) => _highlight(selection, colorId),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void _copy(BuildContext context, ReaderSelection selection) {
    Clipboard.setData(ClipboardData(text: selection.text));
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('Copied'),
        duration: Duration(milliseconds: 900),
      ),
    );
  }

  void _highlight(ReaderSelection selection, int colorId) {
    cubit.addHighlight(
      selection.startOffset,
      selection.endOffset,
      colorId,
      selection.text,
    );
  }

  void _bookmark(ReaderSelection selection) {
    cubit.bookmarkSelection(selection.startOffset, selection.text);
  }
}

/// The 4-color swatch row (Epic C / ADR-C4): yellow/green/blue/pink (colorId
/// 0..3) from the single [HighlightPalette] source. Tapping a swatch highlights
/// the current selection with that color (it becomes the last-used color).
class _SwatchRow extends StatelessWidget {
  const _SwatchRow({
    required this.palette,
    required this.enabled,
    required this.onPick,
  });

  final ReadingPalette palette;
  final bool enabled;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var colorId = 0; colorId < HighlightColor.count; colorId++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: InkResponse(
                key: Key('reader_selection_swatch_$colorId'),
                onTap: enabled ? () => onPick(colorId) : null,
                radius: AppSpacing.lg,
                child: Container(
                  width: ReadingTokens.highlightSwatchSize,
                  height: ReadingTokens.highlightSwatchSize,
                  decoration: BoxDecoration(
                    color: HighlightPalette.paletteColor(colorId, palette),
                    shape: BoxShape.circle,
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
