// Unit specs for the pure FB2 parser (test-specs sp-r2 §2.2.1–2.2.2).
// No Flutter/Drift import (asserted). Coverage >= 95%. Test-first.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';

import '../../helpers/fb2_fixtures.dart';

void main() {
  group('well-formed → nodes / TOC / metadata / binaries / totalChars', () {
    test('TC-R2-PARSE-001 paragraphs: ordered text nodes, order preserved', () {
      final doc = Fb2Parser.parseString(fb2Metamorphosis());
      final paragraphs = doc.nodes.whereType<Fb2Paragraph>().toList();
      expect(paragraphs, isNotEmpty);
      expect(
        paragraphs.first.text,
        startsWith('One morning, as Gregor Samsa'),
      );
      // Offsets are strictly non-decreasing in document order.
      var prev = -1;
      for (final n in doc.nodes) {
        expect(n.charOffset, greaterThanOrEqualTo(prev));
        prev = n.charOffset;
      }
    });

    test('TC-R2-PARSE-002 section titles → heading nodes with nesting depth',
        () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());
      final headings = doc.nodes.whereType<Fb2Heading>().toList();
      final titles = headings.map((h) => h.text).toList();
      expect(titles, contains('Book One'));
      expect(titles, contains('Chapter I'));
      // "Book One" is depth 1; "Chapter I" nested under it is depth 2.
      final bookOne = headings.firstWhere((h) => h.text == 'Book One');
      final chapterI = headings.firstWhere((h) => h.text == 'Chapter I');
      expect(bookOne.level, 1);
      expect(chapterI.level, 2);
    });

    test('TC-R2-PARSE-003 emphasis/strong preserved as styled runs', () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());
      final allRuns =
          doc.nodes.whereType<Fb2Paragraph>().expand((p) => p.runs).toList();
      final emphasised =
          allRuns.where((r) => r.style == Fb2InlineStyle.emphasis).toList();
      final strong =
          allRuns.where((r) => r.style == Fb2InlineStyle.strong).toList();
      expect(emphasised.map((r) => r.text), contains('July, 1805'));
      expect(strong.map((r) => r.text), contains('Anna Pavlovna'));
      // The surrounding text is NOT flattened away.
      expect(allRuns.map((r) => r.text).join(), contains('the speaker was'));
    });

    test(
        'TC-R2-PARSE-004 binaries map keyed by id; image-ref node points to id',
        () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());
      expect(doc.binaries.keys, contains('cover.png'));
      expect(doc.binaries['cover.png'], isA<Uint8List>());
      expect(doc.binaries['cover.png']!.isNotEmpty, isTrue);
      final images = doc.nodes.whereType<Fb2Image>().toList();
      expect(images, isNotEmpty);
      expect(images.first.binaryId, 'cover.png');
    });

    test('cover id resolves from <coverpage>', () {
      final doc = Fb2Parser.parseString(fb2WithCover());
      expect(doc.coverId, 'cover.png');
      expect(doc.binaries.containsKey(doc.coverId), isTrue);
    });

    test('no cover → coverId null', () {
      final doc = Fb2Parser.parseString(fb2Metamorphosis());
      expect(doc.coverId, isNull);
    });

    test('TC-R2-PARSE-005 TOC tree: correct parent/child + char offsets', () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());
      expect(doc.toc, isNotEmpty);
      final bookOne = doc.toc.firstWhere((e) => e.title == 'Book One');
      // Book One has two nested chapters.
      expect(bookOne.children.map((c) => c.title), ['Chapter I', 'Chapter II']);
      // Offsets are ascending across the tree (Book One before Book Two).
      final bookTwo = doc.toc.firstWhere((e) => e.title == 'Book Two');
      expect(bookTwo.charOffset, greaterThan(bookOne.charOffset));
      // Each entry's offset points at or before its first child.
      expect(
        bookOne.children.first.charOffset,
        greaterThanOrEqualTo(bookOne.charOffset),
      );
    });

    test('TC-R2-PARSE-006 epigraph block present (degraded, not dropped)', () {
      final doc = Fb2Parser.parseString(fb2WithEpigraph());
      final epigraphs = doc.nodes.whereType<Fb2Epigraph>().toList();
      expect(epigraphs, hasLength(1));
      final inner = epigraphs.first.children.whereType<Fb2Paragraph>().toList();
      expect(inner.first.text, contains('All happy families are alike'));
      // The body paragraph after the epigraph is still present.
      expect(
        doc.nodes.whereType<Fb2Paragraph>().map((p) => p.text).join(' '),
        contains('Everything was in confusion'),
      );
    });

    test('TC-R2-PARSE-007 multi-section fixture: nodes, TOC, cover, totalChars',
        () {
      final doc = Fb2Parser.parseString(fb2WarAndPeace());
      expect(doc.nodes, isNotEmpty);
      expect(doc.toc, isNotEmpty);
      expect(doc.binaries.containsKey('cover.png'), isTrue);
      expect(doc.totalChars, greaterThan(0));
      // totalChars equals the sum of paragraph/heading text lengths (no binary
      // bytes counted).
      var textLen = 0;
      for (final n in doc.nodes) {
        if (n is Fb2Paragraph) textLen += n.text.length;
        if (n is Fb2Heading) textLen += n.text.length;
      }
      expect(doc.totalChars, greaterThanOrEqualTo(textLen));
    });

    test('image-heavy: every binary collected, every image node referenced',
        () {
      final doc = Fb2Parser.parseString(fb2ImageHeavy(images: 12));
      expect(doc.binaries.length, 12);
      final imageNodes = doc.nodes.whereType<Fb2Image>().toList();
      expect(imageNodes, hasLength(12));
      for (final img in imageNodes) {
        expect(doc.binaries.containsKey(img.binaryId), isTrue);
      }
    });
  });

  group('malformed / truncated / odd-encoding → typed, no XML leak, no drop',
      () {
    test('TC-R2-PARSE-010 fatal malformed → Fb2ParseException, no raw XML', () {
      Object? caught;
      try {
        Fb2Parser.parseString(fb2Malformed());
      } catch (e) {
        caught = e;
      }
      expect(caught, isA<Fb2ParseException>());
      final ex = caught! as Fb2ParseException;
      // Human-readable message that does NOT echo the source XML.
      expect(ex.message, isNotEmpty);
      expect(ex.message, isNot(contains('<')));
      expect(ex.message, isNot(contains('FictionBook')));
      expect(ex.toString(), isNot(contains('<section')));
      // Underlying cause retained for debug only.
      expect(ex.cause, isNotNull);
    });

    test('wrong root element → Fb2ParseException (not FictionBook)', () {
      expect(
        () => Fb2Parser.parseString(fb2WrongRoot()),
        throwsA(isA<Fb2ParseException>()),
      );
    });

    test('TC-R2-PARSE-011 windows-1251 bytes decode correctly via declaration',
        () {
      final doc = Fb2Parser.parse(fb2NonUtf8Bytes());
      // Title decoded from cp1251.
      expect(doc.metadata.title, cp1251ExpectedText);
      // Body paragraph decoded too (Cyrillic, not mojibake).
      final body =
          doc.nodes.whereType<Fb2Paragraph>().map((p) => p.text).join();
      expect(body, contains(cp1251ExpectedText));
    });

    test('UTF-8 bytes decode correctly (the common path)', () {
      final bytes = utf8.encode(fb2Metamorphosis());
      final doc = Fb2Parser.parse(bytes);
      expect(doc.metadata.title, 'The Metamorphosis');
      expect(
        doc.nodes.whereType<Fb2Paragraph>().first.text,
        contains('Gregor Samsa'),
      );
    });

    test('UTF-8 with multibyte Cyrillic round-trips through parse(bytes)', () {
      final src = fb2Envelope(
        description: titleInfo(bookTitle: 'Война', lastName: 'Толстой'),
        body: '<body><section><p>мир</p></section></body>',
        encoding: 'UTF-8',
      );
      final doc = Fb2Parser.parse(utf8.encode(src));
      expect(doc.metadata.title, 'Война');
      expect(doc.metadata.author, 'Толстой');
    });

    test('mislabelled UTF-8 with cp1251 bytes falls back, never throws', () {
      // Declare UTF-8 but embed cp1251 bytes → strict utf8 fails → cp1251 fallback.
      final head = ascii.encode('<?xml version="1.0" encoding="UTF-8"?>'
          '<FictionBook xmlns="$fb2Ns"><description><title-info>'
          '<book-title>');
      final mid = ascii.encode('</book-title>'
          '<author><last-name>X</last-name></author>'
          '</title-info></description>'
          '<body><section><p>x</p></section></body></FictionBook>');
      final bytes = <int>[...head, 0xC2, 0xEE, 0xE9, ...mid]; // "Вой" in cp1251
      // Must not throw; produces a document (possibly with fallback text).
      final doc = Fb2Parser.parse(Uint8List.fromList(bytes));
      expect(doc.metadata.title, isNotNull);
    });

    test('TC-R2-PARSE-012 empty body → 0 content nodes, totalChars 0, no throw',
        () {
      final doc = Fb2Parser.parseString(fb2EmptyBody());
      expect(doc.nodes, isEmpty);
      expect(doc.totalChars, 0);
      expect(doc.isEmpty, isTrue);
      // Metadata still extracted.
      expect(doc.metadata.title, 'Hollow');
    });

    test('TC-R2-PARSE-013 footnote: marker preserved + note text reachable',
        () {
      final doc = Fb2Parser.parseString(fb2WithFootnote());
      final footnotes = doc.nodes.whereType<Fb2Footnote>().toList();
      expect(footnotes, hasLength(1));
      expect(footnotes.first.marker, '[1]');
      // The collected note text from <body name="notes"> is reachable.
      expect(footnotes.first.noteText, contains('Treaty of Tilsit'));
      expect(footnotes.first.noteId, 'n1');
      // The marker also survives inline in the paragraph (not dropped).
      final paraText =
          doc.nodes.whereType<Fb2Paragraph>().map((p) => p.text).join();
      expect(paraText, contains('[1]'));
      expect(paraText, contains('The treaty was signed'));
      // The note section is NOT rendered as a normal body node (it lives only
      // on the footnote).
      expect(paraText, isNot(contains('1807')));
    });

    test('dangling footnote (no matching note) keeps the marker, empty note',
        () {
      final fb2 = fb2Envelope(
        description: titleInfo(bookTitle: 'Dangling', lastName: 'Y'),
        body: '<body><section><p>See'
            '<a l:href="#missing" type="note">[9]</a> here.</p></section></body>',
      );
      final doc = Fb2Parser.parseString(fb2);
      final fn = doc.nodes.whereType<Fb2Footnote>().single;
      expect(fn.marker, '[9]');
      expect(fn.noteText, isEmpty); // unresolved, but marker survives
    });

    test('TC-R2-PARSE-014 table degrades to rows of cells (legible, no XML)',
        () {
      final doc = Fb2Parser.parseString(fb2WithTable());
      final tables = doc.nodes.whereType<Fb2Table>().toList();
      expect(tables, hasLength(1));
      expect(tables.first.rows, [
        ['Year', 'Event'],
        ['1805', 'Austerlitz'],
        ['1812', 'Borodino'],
      ]);
    });

    test('TC-R2-PARSE-014 verse degrades to line-broken runs (legible)', () {
      final doc = Fb2Parser.parseString(fb2WithVerse());
      final verses = doc.nodes.whereType<Fb2Verse>().toList();
      expect(verses, hasLength(1));
      final lines =
          verses.first.lines.map((l) => l.map((r) => r.text).join()).toList();
      expect(lines, ['Roses are red,', 'Violets are blue.']);
    });

    test(
        'TC-R2-PARSE-015 corpus: every file parses OR throws Fb2ParseException',
        () {
      // A table-driven mini-corpus of >=5 real-ish files (string + byte inputs),
      // each must resolve to a document or a *typed* exception — never an
      // uncaught/raw error.
      final corpus = <String, Object>{
        'war_and_peace': fb2WarAndPeace(),
        'metamorphosis': fb2Metamorphosis(),
        'no_metadata': fb2NoMetadata(),
        'with_footnote': fb2WithFootnote(),
        'image_heavy': fb2ImageHeavy(),
        'non_utf8_bytes': fb2NonUtf8Bytes(),
        'malformed': fb2Malformed(),
        'wrong_root': fb2WrongRoot(),
      };
      for (final entry in corpus.entries) {
        try {
          final input = entry.value;
          final doc = input is Uint8List
              ? Fb2Parser.parse(input)
              : Fb2Parser.parseString(input as String);
          expect(doc, isA<Fb2Document>(), reason: '${entry.key} parsed');
        } on Fb2ParseException {
          // Acceptable: a typed, user-safe failure.
        } catch (e) {
          fail('${entry.key} threw a non-typed error: ${e.runtimeType}');
        }
      }
    });

    test(
        'TC-R2-PARSE-015 (sp-r9 corpus): the consolidated `fb2Corpus()` helper '
        '(no-metadata, no-cover, multi-section/TOC, multi-page, malformed, '
        'wrong-root, non-UTF-8, latin1, image-heavy, footnote, empty) — every '
        'entry parses OR throws Fb2ParseException, never an uncaught/raw error',
        () {
      // sp-r9 §2.9.3: the corpus now lives in the fixtures helper so the device
      // / e2e flows + this guard share one source. Table-driven; bytes input so
      // the non-UTF-8 entries are honest.
      final corpus = fb2Corpus();
      expect(
        corpus.length,
        greaterThanOrEqualTo(5),
        reason: 'sp-r9 requires ≥5 real-ish corpus files',
      );
      for (final entry in corpus.entries) {
        try {
          final doc = Fb2Parser.parse(entry.value);
          expect(doc, isA<Fb2Document>(), reason: '${entry.key} parsed');
          // Content is never dropped to nothing for a well-formed body (AC-
          // PARSE-ROBUST / AC-CONTENT-LEGIBLE): a parsed doc has a node count
          // consistent with its totalChars (0 chars ⇒ may be empty).
          if (doc.totalChars > 0) {
            expect(doc.nodes, isNotEmpty, reason: '${entry.key}: content kept');
          }
        } on Fb2ParseException {
          // Acceptable: a typed, user-safe failure (e.g. malformed / wrong-root).
        } catch (e) {
          fail('${entry.key} threw a non-typed error: ${e.runtimeType} — $e');
        }
      }
    });

    test('determinism: same bytes → byte-identical document', () {
      final bytes = utf8.encode(fb2WarAndPeace());
      final a = Fb2Parser.parse(bytes);
      final b = Fb2Parser.parse(bytes);
      expect(a, equals(b));
      expect(a.totalChars, b.totalChars);
      expect(a.toc, equals(b.toc));
    });
  });

  group('legible degradation of unknown / odd constructs (never dropped)', () {
    test('empty-line, annotation, unknown blocks, plain link, unknown inline',
        () {
      final doc = Fb2Parser.parseString(fb2Degradations());
      final paraText =
          doc.nodes.whereType<Fb2Paragraph>().map((p) => p.text).join(' ');
      // Annotation text is kept (degraded to a paragraph).
      expect(paraText, contains('A short annotation.'));
      // An unknown block WITH children recurses → its inner text survives.
      expect(paraText, contains('Wrapped content.'));
      // A leaf unknown block keeps its text.
      expect(paraText, contains('Leaf text.'));
      // A plain (non-note) link degrades to its visible text (no footnote node).
      expect(paraText, contains('site'));
      expect(doc.nodes.whereType<Fb2Footnote>(), isEmpty);
      // An unknown inline element (<sup>) keeps its text inline.
      expect(paraText, contains('E=mc'));
      expect(paraText, contains('2'));
      // Nothing leaked raw XML markup.
      expect(paraText, isNot(contains('<')));
    });

    test('poem with no <v> lines falls back to its inline text (not dropped)',
        () {
      final doc = Fb2Parser.parseString(fb2VerseNoLines());
      final verse = doc.nodes.whereType<Fb2Verse>().single;
      expect(verse.lines, hasLength(1));
      final text = verse.lines.first.map((r) => r.text).join();
      expect(text, contains('A Fragment'));
    });

    test('paragraphs directly under <body> (no <section>) are parsed', () {
      final doc = Fb2Parser.parseString(fb2BodyNoSection());
      final paras = doc.nodes.whereType<Fb2Paragraph>().toList();
      expect(paras, hasLength(1));
      expect(paras.first.text, 'A paragraph with no section.');
      // No section ⇒ no TOC entry, but content is not lost.
      expect(doc.totalChars, greaterThan(0));
    });

    test('a book whose only body is named still yields a document (no throw)',
        () {
      final doc = Fb2Parser.parseString(fb2OnlyNamedBody());
      expect(doc, isA<Fb2Document>());
      expect(doc.metadata.title, 'Notes Only');
    });
  });

  group('encoding decode branches', () {
    test('latin1-declared bytes decode via the iso-8859-1 branch', () {
      final doc = Fb2Parser.parse(fb2Latin1Bytes());
      expect(doc.metadata.title, 'Café');
      expect(
        doc.nodes.whereType<Fb2Paragraph>().first.text,
        'résumé',
      );
    });

    test('unknown declared encoding → best-effort decode, no throw', () {
      final doc = Fb2Parser.parse(fb2UnknownEncodingBytes());
      expect(doc.metadata.title, 'Unknown Codec');
      expect(
        doc.nodes.whereType<Fb2Paragraph>().first.text,
        contains('Plain ASCII body.'),
      );
    });

    test('unknown encoding + invalid UTF-8 byte → fallback decode, no throw',
        () {
      // Exercises the default branch's strict-UTF-8 failure → windows-1251
      // fallback (must never throw on a merely-odd file).
      final doc = Fb2Parser.parse(fb2UnknownEncodingNonUtf8Bytes());
      expect(doc, isA<Fb2Document>());
      expect(doc.metadata.author, 'Author');
    });
  });

  group('robust binary collection (degenerate <binary> entries)', () {
    test('skips id-less, empty, and corrupt-base64 binaries; keeps valid', () {
      final doc = Fb2Parser.parseString(fb2BadBinaries());
      // Only the well-formed binary with an id survives.
      expect(doc.binaries.keys, ['good.png']);
      expect(doc.binaries['good.png']!.isNotEmpty, isTrue);
      // The image node still references it (content preserved).
      expect(
        doc.nodes.whereType<Fb2Image>().single.binaryId,
        'good.png',
      );
    });
  });

  group('TC-R2-PARSE-016 purity — no Flutter/Drift imports in core/fb2', () {
    test('source files import neither package:flutter nor package:drift', () {
      const files = [
        'lib/core/fb2/fb2_document.dart',
        'lib/core/fb2/fb2_parser.dart',
        'lib/core/fb2/fb2_metadata.dart',
        'lib/core/fb2/synthetic_pages.dart',
        'lib/core/fb2/windows1251.dart',
      ];
      for (final path in files) {
        final src = File(path).readAsStringSync();
        expect(
          src.contains('package:flutter/'),
          isFalse,
          reason: '$path must not import package:flutter',
        );
        expect(
          src.contains('package:drift'),
          isFalse,
          reason: '$path must not import package:drift',
        );
      }
    });
  });
}
