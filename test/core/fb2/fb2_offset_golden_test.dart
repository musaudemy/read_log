// =============================================================================
// AC-NF2 — the FULL-DOCUMENT charOffset + totalChars GOLDEN (fb2-rich-formatting
// Round 1, the top silent-failure safeguard).
// =============================================================================
//
// The one real correctness risk of the structural-model change (flat role-tagged
// nodes + stanza-grouped verse + image caption + new inline styles) is a SILENT
// shift in the per-node `charOffset` / `totalChars` accounting — which would
// invalidate every stored bookmark/confirmed offset on the next open (positions
// are persisted as CHAR OFFSETS). This file locks that down two ways:
//
//  1. BYTE-IDENTICAL invariant (TC-FMT-OFFSET-001): for every corpus fixture
//     that contains NONE of the new constructs, the parse path is unchanged, so
//     `totalChars` MUST equal the exact sum of every node's text length and the
//     per-node `charOffset` sequence MUST be the running prefix sum of those
//     lengths — the precise pre-Round-1 contract. (The old emitters counted via
//     the same `_appendInline`/`_runsLength`; the new code adds NO second
//     text-length path, only a flat `role` tag — so this holds before == after.)
//
//  2. FROZEN GOLDEN (TC-FMT-OFFSET-002): the (totalChars, [charOffset…]) tuple
//     for the canonical multi-section book is asserted against a hard-coded
//     expectation, so ANY future change that perturbs the offsets fails loudly.
//
//  3. AS-INTENDED for the new constructs (TC-FMT-OFFSET-003..006): the
//     intentional accounting decisions — poem title/author NOT counted, image
//     caption NOT counted, inline sup/sub/code/strike text retained + counted,
//     scene-break/subtitle text counted as plain — each get an exact assertion.
//
// Pure model/parser test — no Flutter widget pumping needed (offsets are a parse
// concern). Lives under test/core/fb2/ per the plan.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';

import '../../helpers/fb2_fixtures.dart';

/// The plain text length a node contributes to `totalChars` (per the engine's
/// pre-Round-1 accounting): paragraphs + headings by their text; a verse by its
/// (flattened) line text; a table by its cell text; a footnote by its inline
/// marker (counted on the paragraph, not here) — images are 0-char.
int _countedTextLength(Fb2Node node) {
  switch (node) {
    case Fb2Paragraph p:
      return p.text.length;
    case Fb2Heading h:
      return h.text.length;
    case Fb2Verse v:
      return v.lines
          .map((l) => l.map((r) => r.text).join())
          .fold<int>(0, (sum, line) => sum + line.length);
    case Fb2Table t:
      return t.rows
          .expand((r) => r)
          .fold<int>(0, (sum, cell) => sum + cell.length);
    case Fb2Image():
    case Fb2Footnote():
      // Image contributes 0; a footnote's marker is counted on its paragraph
      // (the footnote NODE's charOffset sits at the post-marker offset), so it
      // adds nothing of its own to the running total.
      return 0;
  }
}

/// Asserts the prefix-sum offset invariant over [doc] (the exact pre-Round-1
/// accounting contract):
///
///  * every **positioned content** node (paragraph / heading / verse / table /
///    image) has a `charOffset` equal to the running prefix sum of all prior
///    positioned-content node text lengths, and the final sum equals
///    `totalChars`;
///  * a [Fb2Footnote] node is emitted **out-of-band** by the parser — it is
///    added to `nodes` *while walking the paragraph that links it* (before that
///    paragraph node itself is appended) and its `charOffset` is an
///    inline-marker artifact, not a clean prefix-sum position. It is the
///    rendered-inline-at-end footnote, NOT a position the reader scrolls to. So
///    it is **excluded** from both the prefix-sum and the ordering checks. (This
///    is pre-existing, unchanged-by-Round-1 behaviour — and exactly why
///    excluding it proves the byte-identical contract rather than masking drift:
///    the footnote's marker chars are still counted on its paragraph, which IS
///    checked.)
///
/// This is precisely the invariant that held before Round 1 and must still hold
/// after — the byte-identical proof for the construct-free corpus.
void _assertPrefixSum(Fb2Document doc, {required String reason}) {
  var running = 0;
  var prev = -1;
  for (final node in doc.nodes) {
    if (node is Fb2Footnote) continue; // out-of-band (see doc comment)
    expect(
      node.charOffset,
      greaterThanOrEqualTo(prev),
      reason: '$reason: positioned-content offsets must be non-decreasing.',
    );
    prev = node.charOffset;
    expect(
      node.charOffset,
      running,
      reason: '$reason: node charOffset must equal the running prefix sum of '
          'counted positioned-content text (no drift). node=$node',
    );
    running += _countedTextLength(node);
  }
  expect(
    doc.totalChars,
    running,
    reason: '$reason: totalChars must equal the sum of counted node text '
        '(byte-identical accounting).',
  );
}

void main() {
  // Corpus fixtures that contain NONE of the Round-1 constructs (cite,
  // epigraph, subtitle/scene-break, multi-stanza verse-with-title/author,
  // sup/sub/code/strike, captioned image). For these the offset accounting is
  // provably unchanged → byte-identical before vs after.
  // NOTE: `with_footnote` is intentionally NOT in this prefix-sum corpus. An
  // inline `<a type=note>` marker is, by PRE-EXISTING parser behaviour
  // (unchanged by Round 1), counted both in `_handleLink` AND again via the
  // paragraph's `_runsLength` — so `totalChars` for a footnoted book is not the
  // clean Σ-positioned-text the prefix-sum model assumes. Its STABILITY is
  // proven instead by the frozen-golden test below (TC-FMT-OFFSET-002b), which
  // is the honest before==after check for that file.
  final constructFreeCorpus = <String, String>{
    'metamorphosis': fb2Metamorphosis(),
    'war_and_peace': fb2WarAndPeace(),
    'no_metadata': fb2NoMetadata(),
    'image_heavy': fb2ImageHeavy(images: 6),
    'multi_page': fb2MultiPage(pages: 4, sections: 2),
    'body_no_section': fb2BodyNoSection(),
    'with_table': fb2WithTable(),
    'with_verse_single_stanza': fb2WithVerse(),
  };

  group('TC-FMT-OFFSET-001 byte-identical accounting for construct-free files',
      () {
    for (final entry in constructFreeCorpus.entries) {
      test('${entry.key}: totalChars + every charOffset match the prefix-sum',
          () {
        final doc = Fb2Parser.parseString(entry.value);

        _assertPrefixSum(doc, reason: entry.key);
      });
    }
  });

  group('TC-FMT-OFFSET-002 frozen golden — canonical multi-section book', () {
    test('War and Peace: totalChars + charOffset list are the frozen baseline',
        () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());

      // The frozen golden, derived from the deterministic fixture text. These
      // are the EXACT pre-Round-1 values (computed from the fixture's literal
      // paragraph/heading text) — they MUST NOT change for this construct-free
      // book. Node order: heading "Book One", para, heading "Chapter I", 2
      // paras, heading "Chapter II", para, heading "Book Two", image (0-char),
      // para.
      const expectedTotalChars = 261;
      const expectedOffsets = <int>[
        0, //   "Book One"                        (heading, len 8)
        8, //   "Well, Prince, …estates."         (para,  len 61)
        69, //  "Chapter I"                        (heading, len 9)
        78, //  "It was in July, 1805, …Scherer."  (para,  len 64)
        142, // "She coughed several times."       (para,  len 26)
        168, // "Chapter II"                       (heading, len 10)
        178, // "Anna Pavlovna had had a …days."   (para,  len 44)
        222, // "Book Two"                         (heading, len 8)
        230, // <image> (0 chars)                  (len 0)
        230, // "The campaign of 1805 had begun."  (para,  len 31)
      ];

      expect(
        doc.nodes.map((n) => n.charOffset).toList(),
        expectedOffsets,
        reason: 'charOffset sequence drifted from the frozen golden — a stored '
            'bookmark in War and Peace would shift on the next open.',
      );
      expect(doc.totalChars, expectedTotalChars);
    });

    test(
        'TC-FMT-OFFSET-002b frozen golden — footnoted book (out-of-band marker '
        'accounting is unchanged by Round 1)', () {
      final doc = Fb2Parser.parseString(fb2WithFootnote());
      // Heading "Text" (4) → Footnote node @7 (= heading 4 + marker "[1]" 3,
      // emitted mid-paragraph) → Paragraph @4 (holds the full text incl. the
      // marker). totalChars 42 reflects the pre-existing marker double-count
      // (counted in _handleLink AND via the paragraph runs) — FROZEN so any
      // change to footnote accounting fails loudly.
      expect(
        doc.nodes.map((n) => '${n.runtimeType}@${n.charOffset}').toList(),
        ['Fb2Heading@0', 'Fb2Footnote@7', 'Fb2Paragraph@4'],
      );
      expect(doc.totalChars, 42);
    });
  });

  group('TC-FMT-OFFSET-003..006 the new constructs count AS INTENDED', () {
    test('TC-FMT-OFFSET-003 poem title/author NOT counted (only <v> lines)',
        () {
      final doc = Fb2Parser.parseString(fb2MultiStanzaPoem());
      // The whole document still satisfies the prefix-sum invariant when the
      // verse contributes ONLY its <v> line text (title/author excluded).
      _assertPrefixSum(doc, reason: 'multi-stanza poem');
    });

    test(
        'TC-FMT-OFFSET-007 stray <v> outside a <stanza> is COUNTED — totalChars '
        "equals the section heading + EVERY <v> line's chars (no line's chars "
        'are lost ⇒ no bookmark/confirmed-offset drift)', () {
      final doc = Fb2Parser.parseString(fb2PoemStrayV());
      final verse = doc.nodes.whereType<Fb2Verse>().single;

      // The drop-proof accounting: the verse's counted chars are the sum of ALL
      // its <v> run lengths — the stanza's lines AND the loose line. A pure
      // <stanza>→<v> walk would omit the loose line here, so this is the exact
      // assertion that fails loudly if a stray <v> is ever dropped again.
      final verseLen = verse.lines
          .map((l) => l.map((r) => r.text).join())
          .fold<int>(0, (sum, line) => sum + line.length);
      final headingLen = doc.nodes
          .whereType<Fb2Heading>()
          .fold<int>(0, (sum, h) => sum + h.text.length);
      expect(
        doc.totalChars,
        headingLen + verseLen,
        reason: 'totalChars must include EVERY <v> (incl. the loose one); a '
            'dropped line would shrink totalChars and shift stored offsets.',
      );

      // And the whole-document prefix-sum invariant still holds with the verse
      // counted as the sum of all its lines — so the golden locks this case.
      _assertPrefixSum(doc, reason: 'poem with a stray <v>');
    });

    test('TC-FMT-OFFSET-004 image caption NOT counted (image stays 0-char)',
        () {
      final doc = Fb2Parser.parseString(fb2WithCaptionedImage());
      final image = doc.nodes.whereType<Fb2Image>().single;
      expect(image.caption, isNotNull);
      // The image node and the node after it share the same offset (0-char) —
      // proving the caption added nothing to the running count.
      final idx = doc.nodes.indexOf(image);
      expect(doc.nodes[idx].charOffset, doc.nodes[idx + 1].charOffset);
      // Whole-doc prefix sum still holds with the image counted as 0.
      _assertPrefixSum(doc, reason: 'captioned image');
    });

    test(
        'TC-FMT-OFFSET-005 inline sup/sub/code/strike text is retained + '
        'counted (the prefix-sum holds; the new styles add no/no-loss chars)',
        () {
      final doc = Fb2Parser.parseString(fb2WithInlineStyles());
      _assertPrefixSum(doc, reason: 'inline styles');
      // The styled runs' text is part of the counted paragraph text.
      final para = doc.nodes
          .whereType<Fb2Paragraph>()
          .firstWhere((p) => p.role == Fb2BlockRole.body);
      // "2" (sub) + "2" (sup) + "git status" (code) + "wrong" (strike) all live
      // in the paragraph text and thus in its counted length.
      expect(para.text, contains('git status'));
      expect(para.text, contains('wrong'));
    });

    test('TC-FMT-OFFSET-006 cite/epigraph/subtitle/scene-break count as plain',
        () {
      for (final src in [
        fb2WithCite(),
        fb2WithCiteAuthor(),
        fb2WithEpigraphAuthor(),
        fb2EpigraphWithCite(),
        fb2WithSubtitle(),
        fb2WithSceneBreak(),
      ]) {
        final doc = Fb2Parser.parseString(src);
        _assertPrefixSum(doc, reason: src);
      }
    });
  });
}
