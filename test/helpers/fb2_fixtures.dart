// Canonical FB2 fixtures + builders for the sp-r2 parser/engine specs.
//
// Realistic content (no foo/bar): War and Peace (multi-section + cover),
// The Metamorphosis (single section, no cover), a no-metadata body, a
// windows-1251 Cyrillic file (as raw bytes), a malformed/truncated file, an
// image-heavy file, and a file with a footnote. All pure data — no Flutter.
import 'dart:convert';
import 'dart:typed_data';

const String fb2Ns = 'http://www.gribuser.ru/xml/fictionbook/2.0';
const String xlinkNs = 'http://www.w3.org/1999/xlink';

/// A 1x1 transparent PNG, base64 — a valid tiny binary for cover/image fixtures.
const String tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

/// Wraps an FB2 `<description>`+`<body>` payload in a `<FictionBook>` root with
/// the canonical namespaces and an XML declaration of [encoding].
String fb2Envelope({
  required String description,
  required String body,
  String encoding = 'UTF-8',
  String extraBodies = '',
  String binaries = '',
}) =>
    '<?xml version="1.0" encoding="$encoding"?>\n'
    '<FictionBook xmlns="$fb2Ns" xmlns:l="$xlinkNs">'
    '$description'
    '$body'
    '$extraBodies'
    '$binaries'
    '</FictionBook>';

/// A `<description><title-info>` with the given optional fields.
String titleInfo({
  String? bookTitle,
  String? firstName,
  String? middleName,
  String? lastName,
  String? nickname,
  String? sequenceName,
  String? sequenceNumber,
}) {
  final buf = StringBuffer('<description><title-info>');
  if (bookTitle != null) buf.write('<book-title>$bookTitle</book-title>');
  if (firstName != null ||
      middleName != null ||
      lastName != null ||
      nickname != null) {
    buf.write('<author>');
    if (firstName != null) buf.write('<first-name>$firstName</first-name>');
    if (middleName != null) buf.write('<middle-name>$middleName</middle-name>');
    if (lastName != null) buf.write('<last-name>$lastName</last-name>');
    if (nickname != null) buf.write('<nickname>$nickname</nickname>');
    buf.write('</author>');
  }
  if (sequenceName != null) {
    final num = sequenceNumber == null ? '' : ' number="$sequenceNumber"';
    buf.write('<sequence name="$sequenceName"$num/>');
  }
  buf.write('</title-info></description>');
  return buf.toString();
}

// ---------------------------------------------------------------------------
// War and Peace — multi-section, nested TOC, cover binary, emphasis/strong.
// ---------------------------------------------------------------------------

String fb2WarAndPeace() => fb2Envelope(
      description: titleInfo(
        bookTitle: 'War and Peace',
        firstName: 'Leo',
        lastName: 'Tolstoy',
        sequenceName: 'Russian Classics',
        sequenceNumber: '3',
      ),
      body: '<body>'
          '<section>'
          '<title><p>Book One</p></title>'
          '<p>Well, Prince, so Genoa and Lucca are now just family estates.</p>'
          '<section>'
          '<title><p>Chapter I</p></title>'
          '<p>It was in <emphasis>July, 1805</emphasis>, and the speaker was '
          '<strong>Anna Pavlovna</strong> Scherer.</p>'
          '<p>She coughed several times.</p>'
          '</section>'
          '<section>'
          '<title><p>Chapter II</p></title>'
          '<p>Anna Pavlovna had had a cough for some days.</p>'
          '</section>'
          '</section>'
          '<section>'
          '<title><p>Book Two</p></title>'
          '<image l:href="#cover.png"/>'
          '<p>The campaign of 1805 had begun.</p>'
          '</section>'
          '</body>',
      binaries: '<binary id="cover.png" content-type="image/png">'
          '$tinyPngBase64</binary>',
    );

/// War and Peace declaring a `<coverpage>` so the cover id is resolvable.
String fb2WithCover() => fb2Envelope(
      description: '<description><title-info>'
          '<book-title>Covered Book</book-title>'
          '<author><last-name>Author</last-name></author>'
          '<coverpage><image l:href="#cover.png"/></coverpage>'
          '</title-info></description>',
      body: '<body><section><title><p>One</p></title>'
          '<p>Body text.</p></section></body>',
      binaries: '<binary id="cover.png" content-type="image/png">'
          '$tinyPngBase64</binary>',
    );

// ---------------------------------------------------------------------------
// The Metamorphosis — single section, NO cover.
// ---------------------------------------------------------------------------

String fb2Metamorphosis() => fb2Envelope(
      description: titleInfo(
        bookTitle: 'The Metamorphosis',
        firstName: 'Franz',
        lastName: 'Kafka',
      ),
      body: '<body><section>'
          '<title><p>The Metamorphosis</p></title>'
          '<p>One morning, as Gregor Samsa was waking up from anxious dreams, '
          'he discovered that in bed he had been changed into a monstrous '
          'verminous bug.</p>'
          '</section></body>',
    );

// ---------------------------------------------------------------------------
// No metadata — body present, missing book-title + author.
// ---------------------------------------------------------------------------

String fb2NoMetadata() => fb2Envelope(
      description: '<description><title-info></title-info></description>',
      body: '<body><section>'
          '<p>An untitled, anonymous manuscript of unknown provenance.</p>'
          '</section></body>',
    );

// ---------------------------------------------------------------------------
// windows-1251 (Cyrillic) — returned as raw bytes (the parser decodes by the
// declared encoding). Text is "Война и мир" (War and Peace).
// ---------------------------------------------------------------------------

/// "Война и мир" in windows-1251 bytes.
const List<int> _cp1251VoinaIMir = [
  0xC2, 0xEE, 0xE9, 0xED, 0xE0, // Война
  0x20, 0xE8, 0x20, // " и "
  0xEC, 0xE8, 0xF0, // мир
];

/// The expected decoded Unicode string for [_cp1251VoinaIMir].
const String cp1251ExpectedText = 'Война и мир';

/// A complete windows-1251 FB2 file as bytes: ASCII XML scaffolding + a
/// Cyrillic paragraph encoded in cp1251.
Uint8List fb2NonUtf8Bytes() {
  // ASCII prolog + opening tags (all ASCII → identical in cp1251 and UTF-8).
  const head = '<?xml version="1.0" encoding="windows-1251"?>'
      '<FictionBook xmlns="$fb2Ns">'
      '<description><title-info>'
      '<book-title>';
  const midAfterTitle = '</book-title></title-info></description>'
      '<body><section><p>';
  const tail = '</p></section></body></FictionBook>';

  final bytes = <int>[];
  bytes.addAll(ascii.encode(head));
  bytes.addAll(_cp1251VoinaIMir); // title in cp1251
  bytes.addAll(ascii.encode(midAfterTitle));
  bytes.addAll(_cp1251VoinaIMir); // paragraph in cp1251
  bytes.addAll(ascii.encode(tail));
  return Uint8List.fromList(bytes);
}

// ---------------------------------------------------------------------------
// Malformed / truncated — fatal parse.
// ---------------------------------------------------------------------------

/// Truncated mid-section with an unclosed tag → not well-formed XML.
String fb2Malformed() => '<?xml version="1.0" encoding="UTF-8"?>'
    '<FictionBook xmlns="$fb2Ns">'
    '<description><title-info><book-title>Broken</book-title>'
    '</title-info></description>'
    '<body><section><title><p>Chapter';

/// Well-formed XML whose root is NOT <FictionBook>.
String fb2WrongRoot() =>
    '<?xml version="1.0" encoding="UTF-8"?><html><body>nope</body></html>';

// ---------------------------------------------------------------------------
// Empty body — valid, zero content nodes.
// ---------------------------------------------------------------------------

String fb2EmptyBody() => fb2Envelope(
      description: titleInfo(bookTitle: 'Hollow', lastName: 'Nobody'),
      body: '<body></body>',
    );

// ---------------------------------------------------------------------------
// Image-heavy — many inline <image>/<binary> entries (lazy-decode fixture).
// ---------------------------------------------------------------------------

String fb2ImageHeavy({int images = 12}) {
  final bodyBuf = StringBuffer('<body><section><title><p>Gallery</p></title>');
  final binBuf = StringBuffer();
  for (var i = 0; i < images; i++) {
    bodyBuf.write('<p>Plate $i.</p><image l:href="#img$i.png"/>');
    binBuf.write('<binary id="img$i.png" content-type="image/png">'
        '$tinyPngBase64</binary>');
  }
  bodyBuf.write('</section></body>');
  return fb2Envelope(
    description: titleInfo(bookTitle: 'Illustrated', lastName: 'Artist'),
    body: bodyBuf.toString(),
    binaries: binBuf.toString(),
  );
}

// ---------------------------------------------------------------------------
// Footnote — a <body name="notes"> target + an inline note link.
// ---------------------------------------------------------------------------

String fb2WithFootnote() => fb2Envelope(
      description: titleInfo(bookTitle: 'Annotated', lastName: 'Scholar'),
      body: '<body><section>'
          '<title><p>Text</p></title>'
          '<p>The treaty was signed'
          '<a l:href="#n1" type="note">[1]</a> in spring.</p>'
          '</section></body>',
      extraBodies: '<body name="notes"><section id="n1">'
          '<p>The Treaty of Tilsit, 1807.</p>'
          '</section></body>',
    );

// ---------------------------------------------------------------------------
// Table + verse — degrade-legibly fixtures.
// ---------------------------------------------------------------------------

String fb2WithTable() => fb2Envelope(
      description: titleInfo(bookTitle: 'Tabular', lastName: 'Clerk'),
      body: '<body><section><title><p>Data</p></title>'
          '<table>'
          '<tr><th>Year</th><th>Event</th></tr>'
          '<tr><td>1805</td><td>Austerlitz</td></tr>'
          '<tr><td>1812</td><td>Borodino</td></tr>'
          '</table>'
          '</section></body>',
    );

String fb2WithVerse() => fb2Envelope(
      description: titleInfo(bookTitle: 'Verses', lastName: 'Poet'),
      body: '<body><section><title><p>Poem</p></title>'
          '<poem><stanza>'
          '<v>Roses are red,</v>'
          '<v>Violets are blue.</v>'
          '</stanza></poem>'
          '</section></body>',
    );

String fb2WithEpigraph() => fb2Envelope(
      description: titleInfo(bookTitle: 'Quoted', lastName: 'Editor'),
      body: '<body><section><title><p>Opening</p></title>'
          '<epigraph><p>All happy families are alike.</p></epigraph>'
          '<p>Everything was in confusion in the Oblonskys house.</p>'
          '</section></body>',
    );

// ---------------------------------------------------------------------------
// Degradation edge cases (unknown blocks/inlines, empty-line, annotation,
// plain links, verse without <v>, paragraphs directly under <body>).
// ---------------------------------------------------------------------------

/// A section exercising empty-line, an annotation block, an unknown block
/// element with children, a leaf unknown block, a plain (non-note) link, and an
/// unknown inline element (`<sup>`).
String fb2Degradations() => fb2Envelope(
      description: titleInfo(bookTitle: 'Edge Cases', lastName: 'Tester'),
      body: '<body><section><title><p>Edges</p></title>'
          '<empty-line/>'
          '<annotation><p>A short annotation.</p></annotation>'
          '<unknownblock><p>Wrapped content.</p></unknownblock>'
          '<bareleaf>Leaf text.</bareleaf>'
          '<p>See the <a l:href="http://example.com">site</a> for E=mc<sup>2</sup>.</p>'
          '</section></body>',
    );

/// A poem whose stanza has no `<v>` lines (verse fallback to inline text).
String fb2VerseNoLines() => fb2Envelope(
      description: titleInfo(bookTitle: 'Bare Poem', lastName: 'Bard'),
      body: '<body><section><title><p>Untitled</p></title>'
          '<poem><title><p>A Fragment</p></title></poem>'
          '</section></body>',
    );

/// Paragraphs placed directly under `<body>` (no enclosing `<section>`).
String fb2BodyNoSection() => fb2Envelope(
      description: titleInfo(bookTitle: 'Loose Body', lastName: 'Author'),
      body: '<body><p>A paragraph with no section.</p></body>',
    );

/// A book whose ONLY body is named (no main body) — fallback to firstOrNull.
String fb2OnlyNamedBody() => fb2Envelope(
      description: titleInfo(bookTitle: 'Notes Only', lastName: 'Author'),
      body: '<body name="notes"><section id="n1"><p>Just a note.</p></section>'
          '</body>',
    );

/// A latin1-declared file (bytes returned for the iso-8859-1 decode branch).
Uint8List fb2Latin1Bytes() {
  const head = '<?xml version="1.0" encoding="iso-8859-1"?>'
      '<FictionBook xmlns="$fb2Ns"><description><title-info>'
      '<book-title>';
  const mid = '</book-title></title-info></description>'
      '<body><section><p>';
  const tail = '</p></section></body></FictionBook>';
  // 0xE9 == é in latin1.
  final bytes = <int>[
    ...ascii.encode(head),
    0x43, 0x61, 0x66, 0xE9, // "Café"
    ...ascii.encode(mid),
    0x72, 0xE9, 0x73, 0x75, 0x6D, 0xE9, // "résumé"
    ...ascii.encode(tail),
  ];
  return Uint8List.fromList(bytes);
}

/// A file with degenerate binaries: one with no id, one empty, one with
/// corrupt base64, and one valid — only the valid one survives collection.
String fb2BadBinaries() => fb2Envelope(
      description: titleInfo(bookTitle: 'Bad Bins', lastName: 'Author'),
      body: '<body><section><title><p>Gallery</p></title>'
          '<image l:href="#good.png"/>'
          '</section></body>',
      binaries: '<binary content-type="image/png">$tinyPngBase64</binary>'
          '<binary id="empty.png" content-type="image/png">   </binary>'
          '<binary id="corrupt.png" content-type="image/png">@@not-base64@@'
          '</binary>'
          '<binary id="good.png" content-type="image/png">'
          '$tinyPngBase64</binary>',
    );

/// A file declaring an unknown encoding (drives the default decode branch).
Uint8List fb2UnknownEncodingBytes() {
  const src = '<?xml version="1.0" encoding="koi8-r"?>'
      '<FictionBook xmlns="$fb2Ns"><description><title-info>'
      '<book-title>Unknown Codec</book-title>'
      '<author><last-name>Author</last-name></author>'
      '</title-info></description>'
      '<body><section><p>Plain ASCII body.</p></section></body></FictionBook>';
  return Uint8List.fromList(ascii.encode(src));
}

/// A file declaring an unknown encoding AND containing a non-UTF-8 byte, so the
/// `default` decode branch's strict-UTF-8 attempt fails and falls back.
Uint8List fb2UnknownEncodingNonUtf8Bytes() {
  const head = '<?xml version="1.0" encoding="koi8-r"?>'
      '<FictionBook xmlns="$fb2Ns"><description><title-info>'
      '<book-title>';
  const mid = '</book-title>'
      '<author><last-name>Author</last-name></author>'
      '</title-info></description>'
      '<body><section><p>x</p></section></body></FictionBook>';
  // 0xC0 alone is an invalid UTF-8 lead byte → forces the fallback path.
  return Uint8List.fromList(<int>[
    ...ascii.encode(head),
    0xC0, // invalid UTF-8 → triggers windows-1251 fallback in default branch
    ...ascii.encode(mid),
  ]);
}
