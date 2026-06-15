import 'package:flutter/material.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/theme/theme.dart';
import '../cubit/reader_cubit.dart';

/// Opens the TOC sheet (design-spec B.5) over the [cubit]. Tapping an entry
/// closes the sheet and jumps the canvas to its char offset — a **navigation**
/// jump (`cubit.jumpToOffset`, `isJump: true` to r7). A flat/empty book shows an
/// inline "no chapters" line.
Future<void> showReaderTocSheet(
  BuildContext context,
  ReaderCubit cubit,
  ReaderLoaded state,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (sheetContext) => _TocSheet(
      toc: state.document.toc,
      currentOffset: state.currentCharOffset,
      onJump: (offset) {
        Navigator.of(sheetContext).pop();
        cubit.jumpToOffset(offset);
      },
    ),
  );
}

/// One flattened TOC row (entry + its display indent level, capped at 1).
class _FlatTocRow {
  const _FlatTocRow(this.entry, this.level);
  final TocEntry entry;
  final int level;
}

class _TocSheet extends StatelessWidget {
  const _TocSheet({
    required this.toc,
    required this.currentOffset,
    required this.onJump,
  });

  final List<TocEntry> toc;
  final int currentOffset;
  final ValueChanged<int> onJump;

  /// Flattens the TOC tree to rows, capping the indent at level 1 (deeper
  /// levels keep the level-1 indent — never dropped; AC-CONTENT-LEGIBLE).
  List<_FlatTocRow> _flatten() {
    final rows = <_FlatTocRow>[];
    void walk(List<TocEntry> entries, int level) {
      for (final e in entries) {
        rows.add(_FlatTocRow(e, level > 1 ? 1 : level));
        if (e.children.isNotEmpty) walk(e.children, level + 1);
      }
    }

    walk(toc, 0);
    return rows;
  }

  /// The entry whose offset is the greatest one ≤ [currentOffset] (the section
  /// the reader is currently inside).
  int? _currentEntryOffset(List<_FlatTocRow> rows) {
    int? best;
    for (final r in rows) {
      if (r.entry.charOffset <= currentOffset) {
        best = r.entry.charOffset;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = _flatten();
    final currentEntryOffset = _currentEntryOffset(rows);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Text(
                'Contents',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        'This book has no chapters',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: rows.length,
                      itemBuilder: (context, i) {
                        final row = rows[i];
                        final isCurrent =
                            row.entry.charOffset == currentEntryOffset;
                        return _TocRow(
                          row: row,
                          isCurrent: isCurrent,
                          onTap: () => onJump(row.entry.charOffset),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _TocRow extends StatelessWidget {
  const _TocRow({
    required this.row,
    required this.isCurrent,
    required this.onTap,
  });

  final _FlatTocRow row;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final baseStyle = row.level == 0
        ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)
        : theme.textTheme.bodyMedium
            ?.copyWith(color: colorScheme.onSurfaceVariant);
    final style = isCurrent
        ? baseStyle?.copyWith(
            color: colorScheme.primary,
            fontWeight: FontWeight.w600,
          )
        : baseStyle;

    return ListTile(
      contentPadding: EdgeInsets.only(
        left: AppSpacing.lg + row.level * AppSpacing.lg,
        right: AppSpacing.lg,
      ),
      leading: isCurrent
          ? Icon(Icons.circle, size: AppSpacing.sm, color: colorScheme.primary)
          : null,
      title: Text(
        row.entry.title.isEmpty ? 'Untitled section' : row.entry.title,
        style: style,
      ),
      onTap: onTap,
    );
  }
}
