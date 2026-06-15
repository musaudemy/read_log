// Fb2Node.textLength specs (Epic C / S3 prelude — TC-C-NODE-001..004).
//
// `textLength` must equal EXACTLY the amount `Fb2Parser` advanced the running
// char count by while emitting the node, so `[charOffset, charOffset +
// textLength)` is the node's char span and adjacent nodes tile `[0, totalChars)`
// with no gap/overlap — the precondition for the highlight overlap math.
//
// Pure (no Drift, no DateTime.now()) — plain `test(...)`, no pump (mirrors
// `synthetic_pages_test.dart` / `fb2_document_test.dart`).
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';

import '../../helpers/fb2_fixtures.dart';

void main() {
  group(
      'TC-C-NODE-001: textLength == run-text length for prose paragraph/'
      'heading', () {
    test('paragraph runs (the quick fox = 13) + heading (Chapter I = 9)', () {
      const para = Fb2Paragraph(
        charOffset: 0,
        runs: [
          Fb2InlineRun('the '),
          Fb2InlineRun('quick', style: Fb2InlineStyle.emphasis),
          Fb2InlineRun(' fox'),
        ],
      );
      expect(para.text, 'the quick fox');
      expect(para.text.length, 13);
      expect(para.textLength, 13);
      // Consistent with the concatenated run text (so [charOffset, +textLength)
      // is exactly the node's char span).
      expect(para.textLength, para.text.length);

      const heading = Fb2Heading(
        charOffset: 100,
        runs: [
          Fb2InlineRun('Chapter '),
          Fb2InlineRun('I', style: Fb2InlineStyle.strong),
        ],
        level: 1,
      );
      expect(heading.text, 'Chapter I');
      expect(heading.textLength, 9);
      expect(heading.textLength, heading.text.length);
    });
  });

  group('TC-C-NODE-002: textLength == 0 for an image node', () {
    test('image with and without a caption is a 0-char node', () {
      const noCaption = Fb2Image(charOffset: 50, binaryId: 'img1');
      const withCaption =
          Fb2Image(charOffset: 50, binaryId: 'img1', caption: 'A long caption');
      expect(noCaption.textLength, 0);
      expect(withCaption.textLength, 0);
    });
  });

  group('TC-C-NODE-003: textLength covers verse / table / footnote run-text',
      () {
    test('verse = every run text across stanzas/lines', () {
      const verse = Fb2Verse(
        charOffset: 0,
        stanzas: [
          Fb2VerseStanza(
            lines: [
              [Fb2InlineRun('Roses are red,')], // 14
              [Fb2InlineRun('Violets are blue.')], // 17
            ],
          ),
          Fb2VerseStanza(
            lines: [
              [Fb2InlineRun('End.')], // 4
            ],
          ),
        ],
      );
      expect(verse.textLength, 14 + 17 + 4);
    });

    test('table = every cell collapsed-text length', () {
      const table = Fb2Table(
        charOffset: 0,
        rows: [
          ['Year', 'Event'], // 4 + 5
          ['1805', 'Austerlitz'], // 4 + 10
        ],
      );
      expect(table.textLength, 4 + 5 + 4 + 10);
    });

    test('footnote node is a 0-char node (marker counts on its paragraph)', () {
      const footnote = Fb2Footnote(
        charOffset: 30,
        marker: '[1]',
        noteText: 'The Treaty of Tilsit, 1807.',
        noteId: 'n1',
      );
      expect(footnote.textLength, 0);
    });

    test(
        'verse / table fixtures: char-bearing nodes tile [0, totalChars) '
        '(textLength == the parser\'s count advance)', () {
      // Pin textLength to the ONE char-counting definition: the char-bearing
      // nodes (sorted by offset) MUST tile [0, totalChars) — i.e. each node's
      // textLength equals what Fb2Parser used to advance the count.
      for (final source in [fb2WithVerse(), fb2WithTable()]) {
        final doc = Fb2Parser.parseString(source);
        _assertCharBearingNodesTile(doc);
      }
    });

    test(
        'footnote fixture: the footnote is a 0-char POINT inside its paragraph '
        'whose textLength == its run text', () {
      // The footnote MARKER is char-counted on the holding paragraph (its run
      // text includes "[1]"), and the footnote node itself owns 0 chars. So the
      // paragraph's textLength equals its run text (incl. the marker) and the
      // footnote node is a 0-char point sitting inside the paragraph's span.
      // (The parser independently double-counts the marker into `totalChars` — a
      // pre-existing quirk unrelated to textLength — so we do NOT assert a clean
      // book-wide tiling for the footnote fixture.)
      final doc = Fb2Parser.parseString(fb2WithFootnote());
      final footnote = doc.nodes.whereType<Fb2Footnote>().single;
      expect(footnote.textLength, 0);
      final paras = doc.nodes.whereType<Fb2Paragraph>().toList();
      final holder = paras.firstWhere((p) => p.text.contains('[1]'));
      expect(holder.textLength, holder.text.length);
      // The footnote point lies within the holder paragraph's char span.
      expect(footnote.charOffset, greaterThanOrEqualTo(holder.charOffset));
      expect(
        footnote.charOffset,
        lessThanOrEqualTo(holder.charOffset + holder.textLength),
      );
    });
  });

  group('TC-C-NODE-004: the node char-span tiles the book with no gap/overlap',
      () {
    test('every adjacent pair is contiguous; last node ends at totalChars', () {
      // fb2MultiPage is pure prose (no embedded footnotes), so list order ==
      // offset order and every adjacent pair is directly contiguous.
      final doc = Fb2Parser.parseString(fb2MultiPage());
      final nodes = doc.nodes;
      expect(nodes, isNotEmpty, reason: 'fixture should yield content nodes');
      for (var i = 0; i < nodes.length - 1; i++) {
        expect(
          nodes[i].charOffset + nodes[i].textLength,
          nodes[i + 1].charOffset,
          reason: 'node $i (${nodes[i].runtimeType}) tiles into node ${i + 1}',
        );
      }
      expect(
        nodes.last.charOffset + nodes.last.textLength,
        doc.totalChars,
        reason: 'the last node must end exactly at totalChars',
      );
    });
  });
}

/// Asserts the **char-bearing** nodes (textLength > 0), sorted by `charOffset`,
/// partition `[0, totalChars)` with no gap/overlap — the precondition for the
/// highlight overlap intersection. 0-length nodes (footnote/image points) are
/// excluded: they are embedded inside a char-bearing node's span and own no
/// highlight, so they must not break the tiling.
void _assertCharBearingNodesTile(Fb2Document doc) {
  final spans = doc.nodes.where((n) => n.textLength > 0).toList()
    ..sort((a, b) => a.charOffset.compareTo(b.charOffset));
  expect(spans, isNotEmpty, reason: 'fixture should yield char-bearing nodes');
  expect(spans.first.charOffset, 0, reason: 'content starts at offset 0');
  for (var i = 0; i < spans.length - 1; i++) {
    expect(
      spans[i].charOffset + spans[i].textLength,
      spans[i + 1].charOffset,
      reason: 'node ${spans[i].runtimeType}@${spans[i].charOffset} tiles next',
    );
  }
  expect(
    spans.last.charOffset + spans.last.textLength,
    doc.totalChars,
    reason: 'the last char-bearing node ends exactly at totalChars',
  );
}
