// Unit specs for FB2 metadata extraction + missing-field reporting
// (test-specs sp-r2 §2.2.4). Pure — no Flutter/Drift.
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/fb2/fb2_document.dart';
import 'package:read_log/core/fb2/fb2_parser.dart';

import '../../helpers/fb2_fixtures.dart';

void main() {
  Fb2Metadata metaOf(String fb2) => Fb2Parser.parseString(fb2).metadata;

  test('TC-R2-META-001 all present → fields populated, missing empty', () {
    final meta = metaOf(fb2WarAndPeace());
    expect(meta.title, 'War and Peace');
    expect(meta.author, 'Leo Tolstoy');
    expect(meta.seriesName, 'Russian Classics');
    expect(meta.seriesIndex, 3);
    expect(meta.missingFields, isEmpty);
    expect(meta.isComplete, isTrue);
  });

  test('TC-R2-META-002 missing title+author reported; present fields returned',
      () {
    final meta = metaOf(fb2NoMetadata());
    expect(meta.title, isNull);
    expect(meta.author, isNull);
    expect(
      meta.missingFields,
      {Fb2MissingField.title, Fb2MissingField.author},
    );
    expect(meta.isComplete, isFalse);
  });

  test('TC-R2-META-003 no series → null, NOT reported missing (optional)', () {
    final meta = metaOf(fb2Metamorphosis());
    expect(meta.title, 'The Metamorphosis');
    expect(meta.author, 'Franz Kafka');
    expect(meta.seriesName, isNull);
    expect(meta.seriesIndex, isNull);
    // Series absence must NOT be reported as missing.
    expect(meta.missingFields, isEmpty);
  });

  test('TC-R2-META-004 author name assembled first→middle→last, collapsed', () {
    final fb2 = fb2Envelope(
      description: titleInfo(
        bookTitle: 'Middle Name Book',
        firstName: '  Jean ',
        middleName: 'Jacques',
        lastName: ' Rousseau ',
      ),
      body: '<body><section><p>Body.</p></section></body>',
    );
    final meta = metaOf(fb2);
    expect(meta.author, 'Jean Jacques Rousseau');
  });

  test('author falls back to <nickname> when no name parts', () {
    final fb2 = fb2Envelope(
      description: titleInfo(bookTitle: 'Pen Name', nickname: 'Voltaire'),
      body: '<body><section><p>Body.</p></section></body>',
    );
    expect(metaOf(fb2).author, 'Voltaire');
  });

  test('TC-R2-META-005 malformed (empty title-info) → no crash, both missing',
      () {
    // Same shape as fb2NoMetadata: <title-info></title-info>.
    final meta = metaOf(fb2NoMetadata());
    expect(
      meta.missingFields,
      {Fb2MissingField.title, Fb2MissingField.author},
    );
  });

  test('blank book-title (whitespace only) counts as missing', () {
    final fb2 = fb2Envelope(
      description: '<description><title-info>'
          '<book-title>   </book-title>'
          '<author><last-name>Someone</last-name></author>'
          '</title-info></description>',
      body: '<body><section><p>Body.</p></section></body>',
    );
    final meta = metaOf(fb2);
    expect(meta.title, isNull);
    expect(meta.missingFields, contains(Fb2MissingField.title));
    expect(meta.missingFields, isNot(contains(Fb2MissingField.author)));
  });

  test('series with non-numeric number → seriesName kept, index null', () {
    final fb2 = fb2Envelope(
      description: '<description><title-info>'
          '<book-title>Cycle</book-title>'
          '<author><last-name>Author</last-name></author>'
          '<sequence name="The Cycle" number="II"/>'
          '</title-info></description>',
      body: '<body><section><p>Body.</p></section></body>',
    );
    final meta = metaOf(fb2);
    expect(meta.seriesName, 'The Cycle');
    expect(meta.seriesIndex, isNull);
  });

  test('description entirely absent → both fields missing, no throw', () {
    const fb2 = '<?xml version="1.0" encoding="UTF-8"?>'
        '<FictionBook xmlns="$fb2Ns">'
        '<body><section><p>Orphan body.</p></section></body>'
        '</FictionBook>';
    final meta = metaOf(fb2);
    expect(
      meta.missingFields,
      {Fb2MissingField.title, Fb2MissingField.author},
    );
  });
}
