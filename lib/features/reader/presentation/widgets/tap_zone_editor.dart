import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../domain/reader_action.dart';
import '../../domain/reader_controls_config.dart';
import '../../domain/reader_tap_geometry.dart';
import '../cubit/reader_cubit.dart';
import '../reader_action_labels.dart';

/// The reworked **tap-zone editor** (P5 / AC-P5) over the reader [cubit], seeded
/// from [config].
///
/// It renders a STATIC [snapshot] of the live reading canvas (captured by the
/// reader before this route is pushed — Eng HIGH-1/2) at the SAME [snapshotSize]
/// as the runtime tap box, so the translucent grid drawn over it is **1:1 with
/// the runtime cells** (`cellForLocal` over the same box — AC-P5a / TC-A-TAP-006)
/// and the user sees exactly which on-screen area each cell covers. Because the
/// backdrop is a static image (no live `ScrollablePositionedList` / `Selection
/// Area`), the single drag-select gesture has **no scroll/selection recognizer to
/// fight** — it can never scroll the content (Eng HIGH-3 / R-P5).
///
/// Interaction (one exclusive [GestureDetector], `HitTestBehavior.opaque`):
///  * **tap** → select the single hit cell → open the action dialog;
///  * **drag** → a rectangular range from the start cell to the current cell,
///    snapped to whole cells, highlighted live → dialog on release for the range.
///
/// The action dialog appears **only after a selection** (AC-P5b): two action
/// dropdowns (Single / Double, all 7 actions) pre-filled with the selection's
/// uniform current actions. **Assign** writes them to every selected cell via
/// [ReaderCubit.setTapMaps]. When a single already-assigned cell is tapped the
/// dialog also offers **"Reset this area"** — it clears the flood-filled
/// connected same-action region ([ReaderControlsConfig.connectedAreaOf]) back to
/// `none` (AC-P5d). A global **"Reset all zones"** restores the spec defaults.
class TapZoneEditor extends StatefulWidget {
  const TapZoneEditor({
    required this.cubit,
    required this.config,
    required this.snapshotSize,
    this.snapshot,
    super.key,
  });

  /// The reader cubit every write (assign / reset) persists through.
  final ReaderCubit cubit;

  /// The current global controls config — the editor seeds its working maps +
  /// grid dims from it.
  final ReaderControlsConfig config;

  /// The static raster of the reading canvas to render under the grid (P5 /
  /// AC-P5a). `null` if capture failed / unavailable (e.g. headless) — the grid
  /// then overlays a plain reading-background box (the feature degrades, it does
  /// not crash). The reader OWNS this image's lifecycle (it disposes it when this
  /// route pops); the editor only renders it.
  final ui.Image? snapshot;

  /// The exact size of the runtime tap box (the SafeArea/full-canvas box
  /// `cellForLocal` partitions). The grid box is laid out to this size so a
  /// screen location maps to the same cell in the editor and at runtime.
  final Size snapshotSize;

  @override
  State<TapZoneEditor> createState() => _TapZoneEditorState();
}

class _TapZoneEditorState extends State<TapZoneEditor> {
  late int _cols;
  late int _rows;

  /// The working copies of the two row-major action maps (length `cols*rows`).
  /// Kept in sync with each write so the dialog pre-fills from the latest maps.
  late List<ReaderAction> _single;
  late List<ReaderAction> _double;

  @override
  void initState() {
    super.initState();
    _cols = widget.config.tapGridColumns;
    _rows = widget.config.tapGridRows;
    _single = List<ReaderAction>.of(widget.config.tapSingleActions);
    _double = List<ReaderAction>.of(widget.config.tapDoubleActions);
  }

  // ---- writes (immediate write-through — the new model has no "Done") --------

  /// Assigns [single] / [double] to every cell in [cells] and persists the maps
  /// (P5 / AC-P5c). A `null` action leaves that map untouched (so a dialog that
  /// only changed one dropdown still writes the other through unchanged).
  Future<void> _assign(
    Set<int> cells, {
    required ReaderAction single,
    required ReaderAction double,
  }) async {
    setState(() {
      for (final i in cells) {
        _single[i] = single;
        _double[i] = double;
      }
    });
    await widget.cubit.setTapMaps(_single, _double);
  }

  /// Clears the flood-filled connected same-action region around [cellIndex]
  /// (P5 / AC-P5d) back to `none` (single AND double) and persists.
  Future<void> _resetArea(int cellIndex) async {
    final area = widget.config
        .copyWith(
          tapSingleActions: _single,
          tapDoubleActions: _double,
        )
        .connectedAreaOf(cellIndex);
    await _assign(area, single: ReaderAction.none, double: ReaderAction.none);
  }

  /// Restores the spec default maps for the current grid dims and persists (the
  /// global "Reset all zones").
  Future<void> _resetAll() async {
    setState(() {
      _single = ReaderControlsConfig.defaultSingleMap(_cols, _rows);
      _double = ReaderControlsConfig.defaultDoubleMap(_cols, _rows);
    });
    await widget.cubit.setTapMaps(_single, _double);
  }

  // ---- selection → dialog ----------------------------------------------------

  /// Opens the assign dialog for [cells] (P5 / AC-P5b). The dropdowns pre-fill
  /// from the selection's uniform actions (or `null` when mixed). "Reset this
  /// area" is offered only for a **single already-assigned** cell.
  Future<void> _openActionDialog(Set<int> cells) async {
    if (cells.isEmpty || !mounted) return;
    final singleSeed = _uniformOf(_single, cells);
    final doubleSeed = _uniformOf(_double, cells);

    // "Reset this area" applies to a single assigned cell (its flood-fill).
    final singleCell = cells.length == 1 ? cells.first : null;
    final canResetArea = singleCell != null &&
        (_single[singleCell] != ReaderAction.none ||
            _double[singleCell] != ReaderAction.none);

    final result = await showModalBottomSheet<_TapZoneDialogResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TapZoneActionDialog(
        selectedCount: cells.length,
        initialSingle: singleSeed,
        initialDouble: doubleSeed,
        canResetArea: canResetArea,
      ),
    );
    if (result == null || !mounted) return;

    switch (result) {
      case _AssignResult(:final single, :final double):
        await _assign(cells, single: single, double: double);
      case _ResetAreaResult():
        if (singleCell != null) await _resetArea(singleCell);
    }
  }

  /// The action shared by every cell in [cells] for [map], or `null` if mixed —
  /// drives the dialog's pre-filled dropdown value.
  ReaderAction? _uniformOf(List<ReaderAction> map, Set<int> cells) {
    final first = map[cells.first];
    for (final i in cells) {
      if (map[i] != first) return null;
    }
    return first;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        // Zero horizontal padding so the grid box is full-bleed — 1:1 with the
        // runtime tap box (which is also a full-width SafeArea box). The help
        // text + dialog float as overlays (they do NOT consume grid layout).
        child: Stack(
          children: [
            // The grid box: the static snapshot (IgnorePointer) under a
            // translucent grid + ONE exclusive gesture layer.
            Positioned.fill(
              child: _TapZoneGridBox(
                cols: _cols,
                rows: _rows,
                single: _single,
                double: _double,
                snapshot: widget.snapshot,
                onSelection: _openActionDialog,
              ),
            ),
            // A floating help banner (overlay — never steals grid layout space).
            const _EditorHelpBanner(),
            // A floating close + "Reset all zones" toolbar (top-right).
            _EditorToolbar(onResetAll: _resetAll),
          ],
        ),
      ),
    );
  }
}

/// The grid box (P5 / AC-P5a/c): a [LayoutBuilder]-sized box (its constraints are
/// the runtime tap box) that paints the static [snapshot] (or a plain backdrop),
/// a translucent grid + the live selection highlight, and hosts the ONE exclusive
/// tap/drag [GestureDetector]. The `cellForLocal` mapping uses the SAME box size
/// the builder lays out, so a screen location resolves to the same cell index the
/// runtime dispatch fires (TC-A-TAP-006).
class _TapZoneGridBox extends StatefulWidget {
  const _TapZoneGridBox({
    required this.cols,
    required this.rows,
    required this.single,
    required this.double,
    required this.snapshot,
    required this.onSelection,
  });

  final int cols;
  final int rows;
  final List<ReaderAction> single;
  final List<ReaderAction> double;
  final ui.Image? snapshot;

  /// Called with the selected cell set when a tap/drag completes.
  final ValueChanged<Set<int>> onSelection;

  @override
  State<_TapZoneGridBox> createState() => _TapZoneGridBoxState();
}

class _TapZoneGridBoxState extends State<_TapZoneGridBox> {
  /// The cell the current drag started on (`null` when not dragging).
  int? _dragStartCell;

  /// The cell the current drag is over (drives the live highlight rectangle).
  int? _dragCurrentCell;

  /// The box size laid out by the builder — the box `cellForLocal` partitions
  /// (1:1 with the runtime tap box). Captured each build.
  Size _boxSize = Size.zero;

  int _cellAt(Offset local) => cellForLocal(
        local.dx,
        local.dy,
        _boxSize,
        widget.cols,
        widget.rows,
      );

  /// The rectangular cell range (inclusive) between [a] and [b], snapped to whole
  /// cells — the drag selection (P5 / AC-P5c).
  Set<int> _rangeBetween(int a, int b) {
    final colA = a % widget.cols;
    final rowA = a ~/ widget.cols;
    final colB = b % widget.cols;
    final rowB = b ~/ widget.cols;
    final c0 = colA < colB ? colA : colB;
    final c1 = colA < colB ? colB : colA;
    final r0 = rowA < rowB ? rowA : rowB;
    final r1 = rowA < rowB ? rowB : rowA;
    final cells = <int>{};
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        cells.add(r * widget.cols + c);
      }
    }
    return cells;
  }

  /// The set currently highlighted during a drag (empty when not dragging).
  Set<int> get _liveSelection {
    final start = _dragStartCell;
    final current = _dragCurrentCell;
    if (start == null || current == null) return const <int>{};
    return _rangeBetween(start, current);
  }

  void _onTapUp(TapUpDetails d) {
    final cell = _cellAt(d.localPosition);
    widget.onSelection(<int>{cell});
  }

  void _onPanStart(DragStartDetails d) {
    setState(() {
      _dragStartCell = _cellAt(d.localPosition);
      _dragCurrentCell = _dragStartCell;
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final cell = _cellAt(d.localPosition);
    if (cell == _dragCurrentCell) return;
    setState(() => _dragCurrentCell = cell);
  }

  void _onPanEnd(DragEndDetails d) {
    final selection = _liveSelection;
    setState(() {
      _dragStartCell = null;
      _dragCurrentCell = null;
    });
    if (selection.isNotEmpty) widget.onSelection(selection);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.biggest.isFinite) _boxSize = constraints.biggest;
        return GestureDetector(
          key: const Key('tap_zone_gesture_layer'),
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTapUp,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The static reading-canvas snapshot (or a plain backdrop). It
              // NEVER intercepts a touch (the gesture layer owns input).
              IgnorePointer(
                child: widget.snapshot != null
                    ? RawImage(
                        image: widget.snapshot,
                        fit: BoxFit.fill,
                      )
                    : ColoredBox(color: colorScheme.surface),
              ),
              // The translucent grid + live selection highlight, painted over the
              // image so the user sees which on-screen area each cell covers.
              IgnorePointer(
                child: CustomPaint(
                  painter: _TapZoneGridPainter(
                    cols: widget.cols,
                    rows: widget.rows,
                    singleMap: widget.single,
                    doubleMap: widget.double,
                    selection: _liveSelection,
                    lineColor: colorScheme.onSurface
                        .withValues(alpha: _gridLineOpacity),
                    scrimColor: colorScheme.surface
                        .withValues(alpha: _gridScrimOpacity),
                    assignedColor: colorScheme.primary
                        .withValues(alpha: _assignedCellOpacity),
                    selectionColor: colorScheme.primary
                        .withValues(alpha: _selectionOpacity),
                  ),
                  size: Size.infinite,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The grid hairline opacity — a faint lattice that reads over any palette.
  static const double _gridLineOpacity = 0.35;

  /// A low-opacity scrim over the snapshot so the grid + highlights stay legible
  /// without hiding the reading content.
  static const double _gridScrimOpacity = 0.25;

  /// The tint marking an already-assigned (non-none) cell.
  static const double _assignedCellOpacity = 0.18;

  /// The live drag-selection / tapped-cell highlight tint.
  static const double _selectionOpacity = 0.40;
}

/// Paints the translucent tap-zone grid (P5 / AC-P5a): a low-opacity scrim, the
/// cell hairlines, a subtle tint on already-assigned cells, and the live
/// selection-rectangle highlight. Pure paint — no hit-testing (the gesture layer
/// above owns input).
class _TapZoneGridPainter extends CustomPainter {
  _TapZoneGridPainter({
    required this.cols,
    required this.rows,
    required this.singleMap,
    required this.doubleMap,
    required this.selection,
    required this.lineColor,
    required this.scrimColor,
    required this.assignedColor,
    required this.selectionColor,
  });

  final int cols;
  final int rows;
  final List<ReaderAction> singleMap;
  final List<ReaderAction> doubleMap;
  final Set<int> selection;
  final Color lineColor;
  final Color scrimColor;
  final Color assignedColor;
  final Color selectionColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / cols;
    final cellH = size.height / rows;

    // A faint scrim so the grid + tints read over the snapshot.
    canvas.drawRect(Offset.zero & size, Paint()..color = scrimColor);

    // Tint already-assigned cells (single OR double non-none) so the current map
    // is visible at a glance.
    final assignedPaint = Paint()..color = assignedColor;
    for (var i = 0; i < cols * rows; i++) {
      final isAssigned = singleMap[i] != ReaderAction.none ||
          doubleMap[i] != ReaderAction.none;
      if (!isAssigned) continue;
      canvas.drawRect(_cellRect(i, cellW, cellH), assignedPaint);
    }

    // Highlight the live selection rectangle.
    final selectionPaint = Paint()..color = selectionColor;
    for (final i in selection) {
      canvas.drawRect(_cellRect(i, cellW, cellH), selectionPaint);
    }

    // The cell hairlines.
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (var c = 0; c <= cols; c++) {
      final x = c * cellW;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (var r = 0; r <= rows; r++) {
      final y = r * cellH;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }

  Rect _cellRect(int index, double cellW, double cellH) {
    final col = index % cols;
    final row = index ~/ cols;
    return Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH);
  }

  @override
  bool shouldRepaint(_TapZoneGridPainter old) =>
      cols != old.cols ||
      rows != old.rows ||
      singleMap != old.singleMap ||
      doubleMap != old.doubleMap ||
      !_setEquals(selection, old.selection) ||
      lineColor != old.lineColor ||
      scrimColor != old.scrimColor ||
      assignedColor != old.assignedColor ||
      selectionColor != old.selectionColor;

  static bool _setEquals(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}

/// The floating help banner (P5): pinned bottom, explains the tap/drag
/// interaction. An overlay (not in the grid's layout) so it never shrinks the
/// 1:1 grid box.
class _EditorHelpBanner extends StatelessWidget {
  const _EditorHelpBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned(
      left: AppSpacing.lg,
      right: AppSpacing.lg,
      bottom: AppSpacing.lg,
      child: IgnorePointer(
        child: Card(
          color: theme.colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Tap a zone to set what a single or double tap does there, or drag '
              'to select a range. Tap an assigned zone to change or reset it.',
              key: const Key('tap_zone_help'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The floating top toolbar (P5): a close button + the global "Reset all zones".
/// An overlay so it does not consume grid layout space.
class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({required this.onResetAll});

  final Future<void> Function() onResetAll;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: AppSpacing.sm,
      left: AppSpacing.sm,
      right: AppSpacing.sm,
      child: Row(
        children: [
          _ToolbarButton(
            buttonKey: const Key('tap_zone_close'),
            icon: Icons.arrow_back,
            label: 'Done',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          _ToolbarButton(
            buttonKey: const Key('tap_zone_reset_all'),
            icon: Icons.restart_alt,
            label: 'Reset all zones',
            onPressed: onResetAll,
          ),
        ],
      ),
    );
  }
}

/// A compact toolbar action — an icon + label chip on a translucent surface so it
/// reads over the grid/snapshot.
class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.buttonKey,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  /// The translucent toolbar-chip surface opacity — so the chip reads over the
  /// grid/snapshot without fully hiding it.
  static const double _toolbarSurfaceOpacity = 0.9;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest
          .withValues(alpha: _toolbarSurfaceOpacity),
      borderRadius: AppRadius.cardRadius,
      child: InkWell(
        key: buttonKey,
        borderRadius: AppRadius.cardRadius,
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppSpacing.lg),
              const SizedBox(width: AppSpacing.sm),
              Text(label, style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// The result of the assign dialog — either chosen actions to [Assign], or a
/// request to [ResetArea]. A sealed hierarchy so the editor switches exhaustively.
sealed class _TapZoneDialogResult {
  const _TapZoneDialogResult();
}

class _AssignResult extends _TapZoneDialogResult {
  const _AssignResult({required this.single, required this.double});

  final ReaderAction single;
  final ReaderAction double;
}

class _ResetAreaResult extends _TapZoneDialogResult {
  const _ResetAreaResult();
}

/// The action dialog shown ONLY after a selection (P5 / AC-P5b): two action
/// dropdowns (Single / Double, all 7 actions), an **Assign** button, and — for a
/// single already-assigned cell — a **Reset this area** action (AC-P5d). It owns
/// the transient dropdown values; it returns a [_TapZoneDialogResult] on action.
class _TapZoneActionDialog extends StatefulWidget {
  const _TapZoneActionDialog({
    required this.selectedCount,
    required this.initialSingle,
    required this.initialDouble,
    required this.canResetArea,
  });

  final int selectedCount;

  /// The selection's uniform current single/double action (or `null` if mixed).
  final ReaderAction? initialSingle;
  final ReaderAction? initialDouble;

  /// Whether to offer "Reset this area" (a single already-assigned cell).
  final bool canResetArea;

  @override
  State<_TapZoneActionDialog> createState() => _TapZoneActionDialogState();
}

class _TapZoneActionDialogState extends State<_TapZoneActionDialog> {
  late ReaderAction _single;
  late ReaderAction _double;

  @override
  void initState() {
    super.initState();
    // A mixed (null) selection seeds to `none` so a pick re-aligns the zone.
    _single = widget.initialSingle ?? ReaderAction.none;
    _double = widget.initialDouble ?? ReaderAction.none;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = widget.selectedCount;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1 ? 'Tap zone' : '$count zones selected',
            key: const Key('tap_zone_dialog_title'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          _ActionPicker(
            fieldKey: const Key('tap_zone_single'),
            label: 'Single tap',
            value: _single,
            onChanged: (a) => setState(() => _single = a),
          ),
          const SizedBox(height: AppSpacing.sm),
          _ActionPicker(
            fieldKey: const Key('tap_zone_double'),
            label: 'Double tap',
            value: _double,
            onChanged: (a) => setState(() => _double = a),
          ),
          const SizedBox(height: AppSpacing.lg),
          // An OverflowBar lays the actions horizontally, wrapping to a vertical
          // stack on a narrow phone (so "Reset this area" + "Assign" never
          // overflow the row).
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: AppSpacing.sm,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              if (widget.canResetArea)
                TextButton.icon(
                  key: const Key('tap_zone_reset_area'),
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset this area'),
                  onPressed: () =>
                      Navigator.of(context).pop(const _ResetAreaResult()),
                ),
              FilledButton(
                key: const Key('tap_zone_assign'),
                onPressed: () => Navigator.of(context).pop(
                  _AssignResult(single: _single, double: _double),
                ),
                child: const Text('Assign'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A labelled [ReaderAction] dropdown listing all 7 actions by display label
/// (reuses [ReaderActionLabel] — the same labels the volume pickers show).
class _ActionPicker extends StatelessWidget {
  const _ActionPicker({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final ReaderAction value;
  final ValueChanged<ReaderAction> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        DropdownButton<ReaderAction>(
          key: fieldKey,
          value: value,
          items: [
            for (final action in ReaderAction.values)
              DropdownMenuItem<ReaderAction>(
                value: action,
                child: Text(action.label),
              ),
          ],
          onChanged: (action) {
            if (action != null) onChanged(action);
          },
        ),
      ],
    );
  }
}
