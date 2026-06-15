// C-S2 SPIKE-GATE — selection across ≥2 nodes captures the correct GLOBAL range
// against the REAL installed 3.35.7 SDK (NOT a stub). THIS GATE BLOCKS ALL C-S2
// UI WORK: no selection-mode bar / no bar specs are built until it is green.
//
// It proves the per-node `SelectionListener` → global-range mapping (via each
// node's `charOffset` + the C-CRIT-1 placeholder-aware translator) works
// end-to-end: placeholder-aware, lazy-`ScrollablePositionedList`-safe, and
// repeat-phrase-proof.
//
//  * TC-C-SPIKE-001 [GATE] — a known ≥2-node selection → exact global (start,end).
//  * TC-C-SPIKE-002 [GATE] — lazy-SPL-safe: off-screen nodes don't shift it.
//  * TC-C-SPIKE-003 [GATE] — a REPEATED phrase maps to the ACTUAL instance.
//  * TC-C-SPIKE-004 — reconstructed selectedText matches the node model.
//  * TC-C-SPIKE-005 — a single-node, single-run selection captures correctly.
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/selection_harness.dart';

void main() {
  // ---------------------------------------------------------------------------
  // TC-C-SPIKE-001 [GATE] — a known selection spanning ≥2 nodes yields exact
  // global (start, end). Both nodes are indented prose paragraphs, so the indent
  // WidgetSpan is present in BOTH and MUST be skipped (placeholder-aware).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-SPIKE-001 [GATE] (AC-C4): a ≥2-node selection captures the exact '
      'placeholder-aware global (start, end)', (tester) async {
    // node i ends where node i+1 begins (contiguous), both indented.
    final nodes = [
      HarnessNode.body(1000, 'the quick brown fox'), // [1000, 1019)
      HarnessNode.body(2000, 'jumps over the lazy dog'), // [2000, 2023)
    ];
    await pumpSelectionHarness(tester, nodes);

    // Target: model offset 4 ('quick') in node 0 → model offset 5 ('jumps') in
    // node 1. Expect global (1004, 2005).
    await selectRangeAcrossNodes(
      tester,
      startIndex: 0,
      startLocal: 4,
      endIndex: 1,
      endLocal: 5,
    );

    final r = capturedGlobalRange(tester);
    expect(r.isCollapsed, isFalse);
    expect(
      r.startOffset,
      1004,
      reason: 'global start = nodes[0].charOffset + 4 (indent skipped)',
    );
    expect(
      r.endOffset,
      2005,
      reason: 'global end = nodes[1].charOffset + 5 (indent skipped)',
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-SPIKE-002 [GATE] — lazy-SPL-safe: a selection's captured range is
  // computed from the SELECTED nodes' own charOffset, independent of how many
  // other (off-screen / never-built) nodes exist. We assert the range depends
  // ONLY on the selected nodes by selecting the SAME two nodes in two harnesses
  // that differ only in how many OTHER nodes surround them.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-SPIKE-002 [GATE] (AC-C4): the captured range is independent of '
      'other (off-screen) nodes — no global content accumulation',
      (tester) async {
    // Harness A: just the two target nodes.
    await pumpSelectionHarness(tester, [
      HarnessNode.body(3000, 'alpha beta gamma'),
      HarnessNode.body(4000, 'delta epsilon zeta'),
    ]);
    await selectRangeAcrossNodes(
      tester,
      startIndex: 0,
      startLocal: 6, // 'beta'
      endIndex: 1,
      endLocal: 5, // 'delta'
    );
    final a = capturedGlobalRange(tester);
    expect(a.startOffset, 3006);
    expect(a.endOffset, 4005);

    // Harness B: the SAME two target nodes, but with extra nodes BEFORE and
    // AFTER them (representing other built/never-built list items). The global
    // offsets must be IDENTICAL — they come from the selected nodes' charOffset,
    // never an accumulated list-wide content offset.
    await pumpSelectionHarness(tester, [
      HarnessNode.body(100, 'a node far above the selection region here now'),
      HarnessNode.body(3000, 'alpha beta gamma'),
      HarnessNode.body(4000, 'delta epsilon zeta'),
      HarnessNode.body(9000, 'a node far below the selection region too'),
    ]);
    await selectRangeAcrossNodes(
      tester,
      startIndex: 1,
      startLocal: 6,
      endIndex: 2,
      endLocal: 5,
    );
    final b = capturedGlobalRange(tester);
    expect(
      b.startOffset,
      a.startOffset,
      reason: 'same selected nodes ⇒ same global start regardless of '
          'surrounding nodes',
    );
    expect(b.endOffset, a.endOffset);
  });

  // ---------------------------------------------------------------------------
  // TC-C-SPIKE-003 [GATE] — a REPEATED phrase maps to the ACTUAL selected
  // instance (its node's charOffset), never a substring guess that would resolve
  // to the first occurrence.
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-SPIKE-003 [GATE] (AC-C4): a repeated phrase maps to the actual '
      'selected instance, not the first', (tester) async {
    // 'the end' appears in node 1 (~global 1500) and node 9 (~global 6000).
    final nodes = [
      HarnessNode.body(1500, 'the end of the first chapter is here'),
      HarnessNode.body(6000, 'and the end of the ninth chapter too'),
    ];
    await pumpSelectionHarness(tester, nodes);

    // Select 'the end' in the SECOND occurrence (node index 1, 'the' at local 4).
    await selectRangeAcrossNodes(
      tester,
      startIndex: 1,
      startLocal: 4, // 'the' in 'and the end…'
      endIndex: 1,
      endLocal: 11, // end of 'the end'
    );
    final r = capturedGlobalRange(tester);
    expect(
      r.startOffset,
      6004,
      reason: 'the offset comes from node 1 (~6000), NOT node 0 (~1500)',
    );
    expect(r.endOffset, 6011);
    expect(r.text, 'the end');
  });

  // ---------------------------------------------------------------------------
  // TC-C-SPIKE-004 — the reconstructed selectedText matches the node model
  // (run text across the nodes), with the indent placeholder contributing NO
  // character (it is a SizedBox, not whitespace).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-SPIKE-004 (AC-C4/C5): selectedText is reconstructed from the node '
      'model (indent placeholder adds no char)', (tester) async {
    final nodes = [
      HarnessNode.body(1000, 'the quick brown fox'),
      HarnessNode.body(2000, 'jumps over the dog'),
    ];
    await pumpSelectionHarness(tester, nodes);

    // Select from 'quick' (local 4 in node 0) to 'jumps' end (local 5 in node 1).
    await selectRangeAcrossNodes(
      tester,
      startIndex: 0,
      startLocal: 4,
      endIndex: 1,
      endLocal: 5,
    );
    final r = capturedGlobalRange(tester);
    // The reconstructed text is the model span [1004, 2005): the tail of node 0
    // ('quick brown fox') + the head of node 1 ('jumps') — NO indent whitespace.
    expect(r.text, 'quick brown foxjumps');
    expect(
      r.text.contains('  '),
      isFalse,
      reason: 'no phantom indent whitespace leaked in',
    );
  });

  // ---------------------------------------------------------------------------
  // TC-C-SPIKE-005 — a single-node, single-run selection (the simple case).
  // ---------------------------------------------------------------------------
  testWidgets(
      'TC-C-SPIKE-005 (AC-C4): a single-node single-run selection captures '
      'correctly (the indent is skipped)', (tester) async {
    final nodes = [
      HarnessNode.body(3000, 'the quick brown fox'),
      HarnessNode.body(4000, 'another paragraph here'),
    ];
    await pumpSelectionHarness(tester, nodes);

    // Select 'quick' (local 4..9) within node 0 only.
    await selectRangeAcrossNodes(
      tester,
      startIndex: 0,
      startLocal: 4,
      endIndex: 0,
      endLocal: 9,
    );
    final r = capturedGlobalRange(tester);
    expect(r.startOffset, 3004);
    expect(r.endOffset, 3009);
    expect(r.text, 'quick');
    expect(r.isCollapsed, isFalse);
  });
}
