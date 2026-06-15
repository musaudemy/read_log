import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show SelectedContentRange;
import 'package:flutter/widgets.dart' show SelectionListenerNotifier;

import '../../../core/fb2/fb2_document.dart';
import 'widgets/reader_node_view.dart';

/// The current aggregated reader selection (Epic C / C-S2 / AC-C4): a GLOBAL
/// char range `[startOffset, endOffset)` plus the model-reconstructed selected
/// text. A framework-light value type (no Flutter widget types) the selection-
/// mode bar reads to enable/dispatch its actions.
///
/// [isCollapsed] is `true` when nothing is selected (no node reports an
/// uncollapsed range) — the bar disables copy/highlight/add-bookmark then
/// (TC-C-BAR-004 / TC-C-CUBIT-005).
@immutable
class ReaderSelection {
  const ReaderSelection({
    required this.startOffset,
    required this.endOffset,
    required this.isCollapsed,
    required this.text,
  });

  /// An empty (nothing-selected) selection — the initial + post-clear value.
  static const ReaderSelection empty = ReaderSelection(
    startOffset: 0,
    endOffset: 0,
    isCollapsed: true,
    text: '',
  );

  /// The global start char offset (inclusive). `node.charOffset + localStart`.
  final int startOffset;

  /// The global end char offset (exclusive). `node.charOffset + localEnd`.
  final int endOffset;

  /// Whether the selection is empty/collapsed (start == end / nothing selected).
  final bool isCollapsed;

  /// The selected text, reconstructed from the spanned nodes' run model (NOT the
  /// clipboard) — the bar's `copy` payload + the bookmark/highlight snippet.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is ReaderSelection &&
      other.startOffset == startOffset &&
      other.endOffset == endOffset &&
      other.isCollapsed == isCollapsed &&
      other.text == text;

  @override
  int get hashCode => Object.hash(startOffset, endOffset, isCollapsed, text);
}

/// One prose node's registration in the [ReaderSelectionTracker]: the
/// per-node `SelectionListenerNotifier` (whose subtree is the node's
/// `Text.rich`) plus the node identity needed to translate its **local** SDK
/// `SelectedContentRange` into a **global** char range (C-CRIT-1).
class _NodeRegistration {
  _NodeRegistration({
    required this.notifier,
    required this.node,
    required this.runs,
    required this.suppressIndent,
  });

  final SelectionListenerNotifier notifier;
  Fb2Node node;
  List<Fb2InlineRun> runs;
  bool suppressIndent;
}

/// Aggregates per-node `SelectionListener` notifiers into the CURRENT global
/// reader [ReaderSelection] (Epic C / C-S2 / AC-C4 — the spike-gate crux).
///
/// **Why per-node (the plan's recommended design, proven by the spike test):**
/// each node's `Text.rich` is wrapped in its own `SelectionListener` bound to a
/// `SelectionListenerNotifier`. A node reports a **local** `SelectedContentRange`
/// within itself; mapping is `node.charOffset + modelOffsetForContentOffset(...)`
/// (the single C-CRIT-1 translator). So the global range is computed from each
/// selected node's OWN `charOffset` — there is **no global content-offset
/// accumulation across the list**, which is what makes it **lazy-`Scrollable
/// PositionedList`-safe** (off-screen, never-built nodes can't shift it) and
/// **repeat-phrase-proof** (the offset comes from the actually-selected node,
/// never a substring guess).
///
/// On any notifier change it recomputes: among registered nodes reporting a
/// non-null range, the one with the **smallest** `charOffset` gives the global
/// **start** (its local `startOffset`), the **largest** gives the global **end**
/// (its local `endOffset`); the selected text is the run-model text of the
/// spanned span. Exposes a [ValueListenable] the selection bar listens to.
class ReaderSelectionTracker {
  /// The registered prose nodes, keyed by a stable per-node token (the widget
  /// passes its own identity so a rebuild re-registers the SAME slot, and a
  /// disposed node unregisters).
  final Map<Object, _NodeRegistration> _registrations = {};

  final ValueNotifier<ReaderSelection> _selection =
      ValueNotifier<ReaderSelection>(ReaderSelection.empty);

  /// The live aggregated selection (the bar listens here).
  ValueListenable<ReaderSelection> get selection => _selection;

  /// Test-only: push a known [selection] onto the tracker (so the selection-mode
  /// bar's enable/dispatch can be exercised deterministically without driving a
  /// fiddly live `SelectableRegion` gesture). Never called in production.
  @visibleForTesting
  void debugSetSelection(ReaderSelection selection) =>
      _selection.value = selection;

  /// Registers (or refreshes) the prose node identified by [key]. Idempotent on
  /// the notifier: the same notifier is listened to exactly once; a rebuild that
  /// passes a fresh [node]/[runs]/[suppressIndent] for the same [key] updates the
  /// mapping inputs in place (so a font-size change that re-flows the runs keeps
  /// the registration but recomputes against the current model).
  void register({
    required Object key,
    required SelectionListenerNotifier notifier,
    required Fb2Node node,
    required List<Fb2InlineRun> runs,
    required bool suppressIndent,
  }) {
    final existing = _registrations[key];
    if (existing != null && identical(existing.notifier, notifier)) {
      existing
        ..node = node
        ..runs = runs
        ..suppressIndent = suppressIndent;
      return;
    }
    // A new notifier for this key (first mount, or the node view recreated its
    // notifier): drop the old listener, attach the new one.
    if (existing != null) existing.notifier.removeListener(_recompute);
    _registrations[key] = _NodeRegistration(
      notifier: notifier,
      node: node,
      runs: runs,
      suppressIndent: suppressIndent,
    );
    notifier.addListener(_recompute);
    _recompute();
  }

  /// Unregisters the node identified by [key] (its view was disposed — scrolled
  /// out of the lazy window). Recomputes so a selection that lost a spanned node
  /// settles to what is still reported.
  void unregister(Object key) {
    final removed = _registrations.remove(key);
    if (removed == null) return;
    removed.notifier.removeListener(_recompute);
    _recompute();
  }

  /// Recomputes the aggregated global selection from every registered node that
  /// currently reports a non-null `SelectedContentRange`.
  void _recompute() {
    _NodeRegistration? startReg;
    _NodeRegistration? endReg;
    SelectedContentRange? startRange;
    SelectedContentRange? endRange;

    for (final reg in _registrations.values) {
      final details = reg.notifier.registered ? reg.notifier.selection : null;
      final range = details?.range;
      if (range == null) continue;
      // The node with the smallest charOffset anchors the global start; the
      // largest anchors the global end (a selection spanning ≥2 nodes — first
      // node → start, last node → end; a single node anchors both).
      if (startReg == null || reg.node.charOffset < startReg.node.charOffset) {
        startReg = reg;
        startRange = range;
      }
      if (endReg == null || reg.node.charOffset > endReg.node.charOffset) {
        endReg = reg;
        endRange = range;
      }
    }

    if (startReg == null || endReg == null) {
      if (_selection.value != ReaderSelection.empty) {
        _selection.value = ReaderSelection.empty;
      }
      return;
    }

    // Map each anchor's LOCAL content range to a GLOBAL model offset via the
    // single C-CRIT-1 translator (placeholder-aware). The start anchor's range
    // gives the global start; the end anchor's gives the global end.
    final startGlobal = startReg.node.charOffset +
        modelOffsetForContentOffset(
          startReg.runs,
          startRange!.startOffset,
          suppressIndent: startReg.suppressIndent,
        );
    final endGlobal = endReg.node.charOffset +
        modelOffsetForContentOffset(
          endReg.runs,
          endRange!.endOffset,
          suppressIndent: endReg.suppressIndent,
        );

    final lo = startGlobal <= endGlobal ? startGlobal : endGlobal;
    final hi = startGlobal <= endGlobal ? endGlobal : startGlobal;
    final collapsed = lo >= hi;

    final next = ReaderSelection(
      startOffset: lo,
      endOffset: hi,
      isCollapsed: collapsed,
      text: collapsed ? '' : _reconstructText(lo, hi),
    );
    if (_selection.value != next) _selection.value = next;
  }

  /// Reconstructs the selected text from the MODEL runs of the registered nodes
  /// overlapping `[lo, hi)` (NOT the clipboard / not a whitespace indent). Each
  /// node contributes its run text intersected with the global span; nodes are
  /// concatenated in `charOffset` order. The first-line indent placeholder is a
  /// `SizedBox` (no text), so it contributes nothing — exactly the artifact-free
  /// copy the reader already guarantees (AC-NF3).
  String _reconstructText(int lo, int hi) {
    final ordered = _registrations.values.toList()
      ..sort((a, b) => a.node.charOffset.compareTo(b.node.charOffset));
    final buf = StringBuffer();
    for (final reg in ordered) {
      final base = reg.node.charOffset;
      final text = reg.runs.map((r) => r.text).join();
      final nodeEnd = base + text.length;
      if (nodeEnd <= lo || base >= hi) continue; // no overlap
      final from = lo > base ? lo - base : 0;
      final to = hi < nodeEnd ? hi - base : text.length;
      if (from < to) buf.write(text.substring(from, to));
    }
    return buf.toString();
  }

  /// Detaches every per-node listener (the reader screen disposed). The
  /// per-node notifiers themselves are owned by the node views.
  void dispose() {
    for (final reg in _registrations.values) {
      reg.notifier.removeListener(_recompute);
    }
    _registrations.clear();
    _selection.dispose();
  }
}
