// The single place the C-S2 selection mechanics live (test-specs §1: the
// selection harness). The spike-gate + the selection-bar specs reuse it so the
// selection driving + range read-back has ONE home.
//
// It pumps the prose nodes wrapped EXACTLY as the reader wires them (a per-node
// `SelectionListener` registered with a `ReaderSelectionTracker`, all under one
// `SelectionArea`), then:
//   * `selectRangeAcrossNodes(...)` drives a REAL `SelectableRegion` selection
//     (long-press to start + drag to extend) between a known model char offset
//     in one node and a known model char offset in another — landing the
//     selection edges on exact caret positions computed from the rendered
//     `RenderParagraph` layout (so the spike asserts EXACT global offsets);
//   * `capturedGlobalRange(tester)` reads back the tracker's aggregated
//     `(startOffset, endOffset, isCollapsed)` + reconstructed `selectedText`.
//
// This proves the per-node `SelectionListener` → global-range mapping against
// the REAL installed 3.35.7 SDK end-to-end (placeholder-aware via the C-CRIT-1
// translator), NOT a stub — exactly the make-or-break the plan demands.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/features/reader/presentation/reader_selection_tracker.dart';

/// A prose node for the harness: its global [charOffset], the model [runs], the
/// rendered [span] (built like the reader, with the indent placeholder when
/// [suppressIndent] is false), and a unique [key] so the gesture can target it.
class HarnessNode {
  HarnessNode({
    required this.charOffset,
    required this.runs,
    required this.suppressIndent,
  });

  /// Builds a harness node from plain text with a leading first-line indent
  /// placeholder (`suppressIndent: false`, mimicking an indented body paragraph)
  /// or without it.
  factory HarnessNode.body(
    int charOffset,
    String text, {
    bool suppressIndent = false,
  }) =>
      HarnessNode(
        charOffset: charOffset,
        runs: [Fb2InlineRun(text)],
        suppressIndent: suppressIndent,
      );

  final int charOffset;
  final List<Fb2InlineRun> runs;
  final bool suppressIndent;

  /// The concatenated model text.
  String get text => runs.map((r) => r.text).join();

  /// The `Fb2Node` (a body paragraph) the tracker keys/maps on.
  Fb2Node get node => Fb2Paragraph(charOffset: charOffset, runs: runs);

  Key get widgetKey => ValueKey('harness_node_$charOffset');
}

/// Holds the harness's tracker so the spike/bar specs can read it after driving.
late ReaderSelectionTracker harnessTracker;

/// The list of harness nodes for the currently-pumped harness (used to look up
/// a node's render box by index for the gesture).
late List<HarnessNode> _harnessNodes;

/// Pumps a `SelectionArea` over the given prose [nodes], each wrapped in a
/// per-node `SelectionListener` registered with a fresh [ReaderSelectionTracker]
/// (exposed as [harnessTracker]). This mirrors the reader's per-node capture
/// wiring precisely (the same translator + registration), so the spike proves
/// the real mechanism.
Future<void> pumpSelectionHarness(
  WidgetTester tester,
  List<HarnessNode> nodes, {
  bool suppressDefaultMenu = true,
}) async {
  // Tear down the previous harness tree FIRST (dispose its node listeners +
  // clear any live SelectableRegion selection) so a prior selection can never
  // leak into this pump (cross-pump isolation within one test + across tests).
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  harnessTracker = ReaderSelectionTracker();
  _harnessNodes = nodes;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SelectionArea(
          contextMenuBuilder:
              suppressDefaultMenu ? (_, __) => const SizedBox.shrink() : null,
          child: ListView(
            children: [
              for (final n in nodes)
                Padding(
                  key: n.widgetKey,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: _HarnessProse(node: n, tracker: harnessTracker),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// Drives a REAL cross-node `SelectableRegion` selection from model offset
/// [startLocal] in node [startIndex] to model offset [endLocal] in node
/// [endIndex] (both inclusive of the indent skew, handled internally). Uses a
/// long-press to begin selection then a drag to the end caret, so the live
/// `SelectableRegion` produces each node's local `SelectedContentRange`.
Future<void> selectRangeAcrossNodes(
  WidgetTester tester, {
  required int startIndex,
  required int startLocal,
  required int endIndex,
  required int endLocal,
}) async {
  final startCaret = _caretGlobal(tester, startIndex, startLocal);
  // End caret: a hair LEFT of the end glyph's left edge so the live drag
  // terminus lands the selection edge BEFORE `endLocal` (a half-open
  // `[start, end)` model span) rather than including the glyph the pointer is
  // over (a live drag extends to the boundary nearest the pointer — the +1
  // artifact when the pointer sits exactly on `endLocal`'s left edge).
  final endCaret =
      _caretGlobal(tester, endIndex, endLocal) - const Offset(2, 0);

  // Long-press to begin a selection at the start caret, then drag to the end
  // caret to extend across nodes (the mobile selection gesture).
  final gesture = await tester.startGesture(startCaret);
  await tester.pump(const Duration(milliseconds: 600)); // long-press threshold
  await gesture.moveTo(endCaret);
  await tester.pump(const Duration(milliseconds: 30));
  await gesture.up();
  await tester.pump();
}

/// The current captured global selection from the harness tracker.
ReaderSelection capturedGlobalRange(WidgetTester tester) =>
    harnessTracker.selection.value;

/// One harness prose node: builds the `Text.rich` (with the indent placeholder
/// when not suppressed) wrapped in a per-node `SelectionListener` registered
/// with [tracker] — mirroring the reader's `_SelectableProseText` wiring so the
/// spike proves the production mechanism, not a stub.
class _HarnessProse extends StatefulWidget {
  const _HarnessProse({required this.node, required this.tracker});

  final HarnessNode node;
  final ReaderSelectionTracker tracker;

  @override
  State<_HarnessProse> createState() => _HarnessProseState();
}

class _HarnessProseState extends State<_HarnessProse> {
  final SelectionListenerNotifier _notifier = SelectionListenerNotifier();

  @override
  void initState() {
    super.initState();
    widget.tracker.register(
      key: widget.node.node,
      notifier: _notifier,
      node: widget.node.node,
      runs: widget.node.runs,
      suppressIndent: widget.node.suppressIndent,
    );
  }

  @override
  void dispose() {
    widget.tracker.unregister(widget.node.node);
    _notifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = TextSpan(
      children: [
        for (final run in widget.node.runs) TextSpan(text: run.text),
      ],
    );
    final InlineSpan span = widget.node.suppressIndent
        ? body
        : TextSpan(
            children: [
              const WidgetSpan(child: SizedBox(width: 24)),
              body,
            ],
          );
    return SelectionListener(
      selectionNotifier: _notifier,
      child: Text.rich(span, textAlign: TextAlign.left),
    );
  }
}

/// The global pixel position of the caret BEFORE model char [local] in node
/// [index]. Accounts for the leading indent placeholder (a `WidgetSpan` shifts
/// the rendered text position by one when the node is indented).
Offset _caretGlobal(WidgetTester tester, int index, int local) {
  final node = _harnessNodes[index];
  final richFinder = find.descendant(
    of: find.byKey(node.widgetKey),
    matching: find.byType(RichText),
  );
  final render = tester.renderObject<RenderParagraph>(richFinder);
  // The rendered text position = model offset + 1 if an indent placeholder
  // precedes the text (the WidgetSpan occupies one rendered position).
  final renderedPos = node.suppressIndent ? local : local + 1;
  final caretOffset = render.getOffsetForCaret(
    TextPosition(offset: renderedPos),
    Rect.zero,
  );
  // Nudge into the line vertically (the caret sits at the glyph's top-left).
  final local2 = caretOffset + Offset(0, render.size.height / 2);
  final topLeft = tester.getTopLeft(richFinder);
  return topLeft + local2;
}
