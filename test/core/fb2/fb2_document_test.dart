// Unit specs for the plain, isolate-transferable Fb2Document model
// (value-equality + convenience getters). Pure — no Flutter/Drift.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';

void main() {
  // A runtime-built marker (interpolating `seed`) so two "equal" instances are
  // distinct objects, not const-canonicalized — forcing Equatable to read
  // `props` (which is the line we want covered) while keeping the lints happy.
  String mark(int seed) => 'note-$seed';

  Fb2Document docWith({
    List<Fb2Node> nodes = const [],
    Map<String, Uint8List> binaries = const {},
    int totalChars = 0,
    String? coverId,
    Fb2Metadata metadata = const Fb2Metadata(),
    List<TocEntry> toc = const [],
  }) =>
      Fb2Document(
        metadata: metadata,
        nodes: nodes,
        toc: toc,
        binaries: binaries,
        totalChars: totalChars,
        coverId: coverId,
      );

  Map<String, Uint8List> bin(String id, List<int> bytes) => {
        id: Uint8List.fromList(bytes),
      };

  group('Fb2Document', () {
    test('isEmpty when no nodes or 0 totalChars', () {
      expect(docWith().isEmpty, isTrue);
      expect(
        docWith(
          nodes: [
            Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun(mark(1))]),
          ],
          totalChars: 0,
        ).isEmpty,
        isTrue,
      );
    });

    test('not empty when it has nodes and chars', () {
      final doc = docWith(
        nodes: [
          Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun(mark(2))]),
        ],
        totalChars: 2,
      );
      expect(doc.isEmpty, isFalse);
    });

    test('equality compares binary content (not identity)', () {
      final a = docWith(binaries: bin('x', [1, 2, 3]), totalChars: 10);
      final b = docWith(binaries: bin('x', [1, 2, 3]), totalChars: 10);
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
    });

    test('differing binary bytes break equality', () {
      final a = docWith(binaries: bin('x', [1, 2, 3]));
      final b = docWith(binaries: bin('x', [1, 2, 9]));
      expect(a, isNot(equals(b)));
    });

    test('differing binary keys break equality', () {
      final a = docWith(binaries: bin('x', [1]));
      final b = docWith(binaries: bin('y', [1]));
      expect(a, isNot(equals(b)));
    });
  });

  group('node value-equality + text getters', () {
    test('Fb2Heading.text concatenates runs', () {
      const h = Fb2Heading(
        charOffset: 0,
        runs: [Fb2InlineRun('War'), Fb2InlineRun(' and Peace')],
        level: 1,
      );
      expect(h.text, 'War and Peace');
    });

    test('Fb2Paragraph equality', () {
      final a = Fb2Paragraph(charOffset: 3, runs: [Fb2InlineRun(mark(3))]);
      final b = Fb2Paragraph(charOffset: 3, runs: [Fb2InlineRun(mark(3))]);
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });

    test('Fb2Image equality', () {
      final a = Fb2Image(charOffset: 0, binaryId: mark(4));
      final b = Fb2Image(charOffset: 0, binaryId: mark(4));
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a, isNot(equals(Fb2Image(charOffset: 1, binaryId: mark(4)))));
    });

    test('Fb2Verse equality', () {
      final a = Fb2Verse(
        charOffset: 0,
        lines: [
          [Fb2InlineRun(mark(5))],
          [Fb2InlineRun(mark(6))],
        ],
      );
      final b = Fb2Verse(
        charOffset: 0,
        lines: [
          [Fb2InlineRun(mark(5))],
          [Fb2InlineRun(mark(6))],
        ],
      );
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });

    test('Fb2Table equality', () {
      final a = Fb2Table(
        charOffset: 0,
        rows: [
          [mark(7), mark(8)],
        ],
      );
      final b = Fb2Table(
        charOffset: 0,
        rows: [
          [mark(7), mark(8)],
        ],
      );
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });

    test('Fb2Epigraph equality', () {
      final a = Fb2Epigraph(
        charOffset: 0,
        children: [
          Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun(mark(9))]),
        ],
      );
      final b = Fb2Epigraph(
        charOffset: 0,
        children: [
          Fb2Paragraph(charOffset: 0, runs: [Fb2InlineRun(mark(9))]),
        ],
      );
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });

    test('Fb2Footnote equality + fields', () {
      final a = Fb2Footnote(
        charOffset: 5,
        marker: '[1]',
        noteText: mark(10),
        noteId: 'n1',
      );
      final b = Fb2Footnote(
        charOffset: 5,
        marker: '[1]',
        noteText: mark(10),
        noteId: 'n1',
      );
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
      expect(a.marker, '[1]');
      expect(a.noteText, 'note-10');
    });

    test('inline run convenience constructors set style', () {
      expect(const Fb2InlineRun.emphasis('x').style, Fb2InlineStyle.emphasis);
      expect(const Fb2InlineRun.strong('x').style, Fb2InlineStyle.strong);
      expect(const Fb2InlineRun('x').style, Fb2InlineStyle.plain);
    });
  });

  group('Fb2Metadata', () {
    test('isComplete reflects missingFields', () {
      expect(const Fb2Metadata().isComplete, isTrue);
      expect(
        const Fb2Metadata(missingFields: {Fb2MissingField.title}).isComplete,
        isFalse,
      );
    });

    test('value-equality', () {
      final a = Fb2Metadata(title: mark(11), author: 'A');
      final b = Fb2Metadata(title: mark(11), author: 'A');
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });
  });

  group('TocEntry', () {
    test('value-equality including children', () {
      final a = TocEntry(
        title: mark(12),
        charOffset: 0,
        children: const [TocEntry(title: 'a', charOffset: 1)],
      );
      final b = TocEntry(
        title: mark(12),
        charOffset: 0,
        children: const [TocEntry(title: 'a', charOffset: 1)],
      );
      expect(identical(a, b), isFalse);
      expect(a, equals(b));
    });
  });
}
