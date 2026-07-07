// Canonical FB2 fixtures + builders for the sp-r2 parser/engine specs.
//
// Realistic content (no foo/bar): War and Peace (multi-section + cover),
// The Metamorphosis (single section, no cover), a no-metadata body, a
// windows-1251 Cyrillic file (as raw bytes), a malformed/truncated file, an
// image-heavy file, and a file with a footnote. All pure data — no Flutter.
import 'dart:convert';
import 'dart:typed_data';

import 'package:read_log/core/fb2/synthetic_pages.dart';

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
// Named anchors / tunables surfaced for the sp-r9 golden flow + corpus tests.
// ---------------------------------------------------------------------------

/// The deterministic injected "today" the golden/device flows anchor on
/// (test-specs §1.6 ANCHOR_TODAY) — Friday 2026-06-05, 09:00 local.
final DateTime anchorToday = DateTime(2026, 6, 5, 9);

/// The synthetic-page char unit (mirrors `SyntheticPages.pageSize`) — surfaced
/// here so fixture builders can size a body to an exact number of pages.
/// References the engine directly so a pageSize tune (1500 → 2285) flows through
/// every fixture without re-hardcoding (test-specs §1.6 PAGE_SIZE).
const int fb2PageSize = SyntheticPages.pageSize;

// ---------------------------------------------------------------------------
// Multi-page / multi-section reader fixture — sized to span N synthetic pages
// with a nested TOC, so the sp-r9 golden flow can dwell-read, peek, jump and
// finish a real book (the canonical builders above are deliberately tiny — one
// synthetic page each — which is why the reader flow needs this one).
// ---------------------------------------------------------------------------

/// A valid FB2 book whose body spans at least [pages] synthetic pages
/// (`pages * fb2PageSize` readable chars), laid out across [sections] nested
/// sections so the TOC is non-trivial. Deterministic content (no randomness) so
/// the parse → totalChars → synthetic-page mapping is byte-stable across runs
/// (AC-R10). Title/author present (no prompt); has a cover binary.
String fb2MultiPage({int pages = 12, int sections = 4}) {
  final totalChars = pages * fb2PageSize;
  final perSection = (totalChars / sections).ceil();
  // A repeated sentence whose length is known, so we can pad to a target length.
  const sentence = 'The lamp burned low as the night wore on and the words '
      'kept coming, line after measured line, until the page was full. ';
  final body = StringBuffer('<body>');
  for (var s = 0; s < sections; s++) {
    body.write('<section><title><p>Chapter ${s + 1}</p></title>');
    final buf = StringBuffer();
    while (buf.length < perSection) {
      buf.write(sentence);
    }
    // Split into a few paragraphs for realistic node structure.
    final text = buf.toString();
    final third = (text.length / 3).ceil();
    for (var i = 0; i < text.length; i += third) {
      final end = (i + third) < text.length ? i + third : text.length;
      body.write('<p>${text.substring(i, end)}</p>');
    }
    body.write('</section>');
  }
  body.write('</body>');
  return fb2Envelope(
    description: titleInfo(
      bookTitle: 'The Long Night',
      firstName: 'Ada',
      lastName: 'Lovelace',
    ),
    body: body.toString(),
    binaries: '<binary id="cover.png" content-type="image/png">'
        '$tinyPngBase64</binary>',
  );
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
// fb2-rich-formatting Round 1 — structural-markup fixtures (cite, epigraph+
// author, subtitle/scene-break, multi-stanza poem, inline styles, captioned
// image). Realistic content; sized tiny (one synthetic page each) like the
// other canonical builders.
// ---------------------------------------------------------------------------

/// A `<cite>` with two inner `<p>`s → two flat role=cite nodes (AC-F2).
String fb2WithCite() => fb2Envelope(
      description: titleInfo(bookTitle: 'Cited', lastName: 'Editor'),
      body: '<body><section><title><p>Letter</p></title>'
          '<cite>'
          '<p>The die is cast.</p>'
          '<p>We march at dawn.</p>'
          '</cite>'
          '<p>So the general wrote, and the army moved.</p>'
          '</section></body>',
    );

/// A `<cite>` carrying an inner `<text-author>` → role=cite line + role=
/// textAuthor attribution (AC-F2/F3).
String fb2WithCiteAuthor() => fb2Envelope(
      description: titleInfo(bookTitle: 'Cited Author', lastName: 'Editor'),
      body: '<body><section><title><p>Maxim</p></title>'
          '<cite>'
          '<p>All that is gold does not glitter.</p>'
          '<text-author>J. R. R. Tolkien</text-author>'
          '</cite>'
          '<p>He copied the line into his notebook.</p>'
          '</section></body>',
    );

/// An `<epigraph>` carrying an inner `<text-author>` → flat role=epigraph line +
/// role=textAuthor attribution; the container is gone (AC-F4).
String fb2WithEpigraphAuthor() => fb2Envelope(
      description: titleInfo(bookTitle: 'Epigraphed', lastName: 'Editor'),
      body: '<body><section><title><p>Opening</p></title>'
          '<epigraph>'
          '<p>Vengeance is mine; I will repay.</p>'
          '<text-author>Romans 12:19</text-author>'
          '</epigraph>'
          '<p>Everything was in confusion in the Oblonskys house.</p>'
          '</section></body>',
    );

/// A nested epigraph-containing-a-cite, plus an author → exercises the flat
/// emit of cite-in-epigraph (AC-NF2 nested edge case).
String fb2EpigraphWithCite() => fb2Envelope(
      description: titleInfo(bookTitle: 'Nested Quote', lastName: 'Editor'),
      body: '<body><section><title><p>Opening</p></title>'
          '<epigraph>'
          '<cite><p>A quote within a quote.</p></cite>'
          '<text-author>Anon</text-author>'
          '</epigraph>'
          '<p>The chapter began in earnest.</p>'
          '</section></body>',
    );

/// A real `<subtitle>` sub-heading (AC-F5).
String fb2WithSubtitle() => fb2Envelope(
      description: titleInfo(bookTitle: 'Subtitled', lastName: 'Author'),
      body: '<body><section><title><p>Part One</p></title>'
          '<subtitle>In which a journey begins</subtitle>'
          '<p>They set out before the sun was up.</p>'
          '</section></body>',
    );

/// A `<subtitle>` whose text is asterisks-only → a scene-break ornament (AC-F5).
String fb2WithSceneBreak() => fb2Envelope(
      description: titleInfo(bookTitle: 'Broken', lastName: 'Author'),
      body: '<body><section><title><p>Chapter</p></title>'
          '<p>The first scene ended here.</p>'
          '<subtitle>* * *</subtitle>'
          '<p>And much later, the second began.</p>'
          '</section></body>',
    );

/// A `<poem>` with **two** `<stanza>`s (so the stanza break must survive),
/// plus a poem `<title>` and a `<text-author>` (whose chars must NOT be counted
/// — AC-F7 / AC-NF2).
String fb2MultiStanzaPoem() => fb2Envelope(
      description: titleInfo(bookTitle: 'Stanzas', lastName: 'Poet'),
      body: '<body><section><title><p>Poem</p></title>'
          '<poem>'
          '<title><p>The Tyger</p></title>'
          '<stanza>'
          '<v>Tyger Tyger, burning bright,</v>'
          '<v>In the forests of the night;</v>'
          '</stanza>'
          '<stanza>'
          '<v>What immortal hand or eye,</v>'
          '<v>Could frame thy fearful symmetry?</v>'
          '</stanza>'
          '<text-author>William Blake</text-author>'
          '</poem>'
          '</section></body>',
    );

/// A `<poem>` with one real `<stanza>` (≥2 `<v>`) **plus a stray `<v>` directly
/// under `<poem>`** (outside any stanza). DTD-invalid, but real files do it — and
/// it is the offset-drift regression guard: a pure `<stanza>`→`<v>` walk would
/// DROP the stray line from both rendering and the char count, shrinking
/// `totalChars` and shifting every stored bookmark/confirmed offset for the book.
/// The parser must preserve every `<v>` in document order. The poem `<title>` is
/// present (and must NOT be char-counted, like the multi-stanza fixture).
String fb2PoemStrayV() => fb2Envelope(
      description: titleInfo(bookTitle: 'Stray Verse', lastName: 'Poet'),
      body: '<body><section><title><p>Poem</p></title>'
          '<poem>'
          '<title><p>Fragment</p></title>'
          '<stanza>'
          '<v>The first line sits inside a stanza,</v>'
          '<v>and the second keeps it company.</v>'
          '</stanza>'
          '<v>But this loose line floats free of any stanza.</v>'
          '</poem>'
          '</section></body>',
    );

/// A paragraph exercising every Round-1 inline style: sup, sub, code, strike
/// (their text was already retained + counted — this fixture tags them; AC-F8).
String fb2WithInlineStyles() => fb2Envelope(
      description: titleInfo(bookTitle: 'Inlines', lastName: 'Author'),
      body: '<body><section><title><p>Notation</p></title>'
          '<p>Water is H<sub>2</sub>O and energy is E=mc<sup>2</sup>; '
          'run <code>git status</code> now, '
          'and this is <strikethrough>wrong</strikethrough> deleted.</p>'
          '</section></body>',
    );

/// An `<image>` carrying a `title` caption → caption rendered, NOT char-counted
/// (the image stays a 0-char node — AC-F11 / AC-NF2).
String fb2WithCaptionedImage() => fb2Envelope(
      description: titleInfo(bookTitle: 'Plated', lastName: 'Engraver'),
      body: '<body><section><title><p>Frontispiece</p></title>'
          '<image l:href="#plate.png" title="The harbour at dawn"/>'
          '<p>The plate faced the title page.</p>'
          '</section></body>',
      binaries: '<binary id="plate.png" content-type="image/png">'
          '$tinyPngBase64</binary>',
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

// ---------------------------------------------------------------------------
// LARGE / IMAGE-HEAVY device fixtures — GENERATED IN-TEST (not committed blobs).
//
// The sp-r9 corpus needs a >5 MB multi-section book and an image-heavy book for
// the AC-PERF gate. Committing multi-MB binary blobs to the repo is wasteful and
// slow to clone, so they are SYNTHESISED here at test time (deterministic, so
// the parse is still byte-stable). The headless suite never parses these (they
// would slow it down); they feed the device `integration_test/reader_test.dart`
// and the parser-robustness corpus no-crash test.
// ---------------------------------------------------------------------------

/// A >`approxMb` MB multi-section FB2 with a nested TOC and a cover — the
/// AC-PERF "large fixture" (test-specs §1.6 `fb2WarAndPeace ~5 MB`). Built by
/// padding a body to the target byte size with deterministic prose so the parse
/// → `totalChars` mapping is stable. Generated in-test (NOT committed).
String fb2Large({int approxMb = 6, int sections = 24}) {
  // Target readable chars ≈ approxMb * 1024 * 1024 (the XML wrapper adds a bit
  // more on disk, so the file is comfortably over the MB target).
  final targetChars = approxMb * 1024 * 1024;
  final perSection = (targetChars / sections).ceil();
  const sentence = 'The campaign wore on through the long grey months, and the '
      'chronicle of it filled page after page with the names of towns and the '
      'movements of men who would not live to read them. ';
  final body = StringBuffer('<body>');
  for (var s = 0; s < sections; s++) {
    body.write('<section><title><p>Book ${s + 1}</p></title><p>');
    final buf = StringBuffer();
    while (buf.length < perSection) {
      buf.write(sentence);
    }
    body
      ..write(buf)
      ..write('</p></section>');
  }
  body.write('</body>');
  return fb2Envelope(
    description: titleInfo(
      bookTitle: 'War and Peace',
      firstName: 'Leo',
      lastName: 'Tolstoy',
      sequenceName: 'Russian Classics',
      sequenceNumber: '3',
    ),
    body: body.toString(),
    binaries: '<binary id="cover.png" content-type="image/png">'
        '$tinyPngBase64</binary>',
  );
}

/// An image-heavy FB2 with [images] inline `<image>`/`<binary>` entries
/// interleaved with substantial body text — the OOM / lazy-decode device
/// fixture (test-specs §1.6 `fb2ImageHeavy`). Larger than [fb2ImageHeavy] (which
/// is the unit-test variant) so the device perf gate exercises real lazy decode.
/// Generated in-test (NOT committed).
String fb2ImageHeavyLarge({int images = 40, int paraCharsPerImage = 1500}) {
  const sentence =
      'A plate is reproduced here, and beneath it the engraver has '
      'left a long caption describing the scene in patient detail. ';
  final bodyBuf = StringBuffer('<body><section><title><p>Gallery</p></title>');
  final binBuf = StringBuffer();
  for (var i = 0; i < images; i++) {
    final buf = StringBuffer();
    while (buf.length < paraCharsPerImage) {
      buf.write(sentence);
    }
    bodyBuf
      ..write('<p>$buf</p>')
      ..write('<image l:href="#img$i.png"/>');
    binBuf.write('<binary id="img$i.png" content-type="image/png">'
        '$tinyPngBase64</binary>');
  }
  bodyBuf.write('</section></body>');
  return fb2Envelope(
    description:
        titleInfo(bookTitle: 'The Illustrated Atlas', lastName: 'Cartographer'),
    body: bodyBuf.toString(),
    binaries: binBuf.toString(),
  );
}

/// The full parser-robustness corpus (test-specs §2.2.2 TC-R2-PARSE-015 /
/// sp-r9 fixtures list): a named map of ≥5 real-ish FB2 inputs spanning
/// no-metadata, no-cover, multi-section/TOC, large, malformed, non-UTF-8,
/// image-heavy, with-footnote — so a table-driven test can assert each either
/// parses or throws `Fb2ParseException`, NEVER an uncaught/raw error.
///
/// Values are raw bytes (the non-UTF-8 entries cannot be UTF-8 strings). The
/// large/image-heavy entries are the in-test generators above (kept modest here
/// so the headless corpus test stays fast — the device gate uses the big ones).
Map<String, Uint8List> fb2Corpus() => {
      'no-metadata': Uint8List.fromList(utf8.encode(fb2NoMetadata())),
      'no-cover (single section)':
          Uint8List.fromList(utf8.encode(fb2Metamorphosis())),
      'multi-section + TOC + cover':
          Uint8List.fromList(utf8.encode(fb2WarAndPeace())),
      'multi-page (sized)':
          Uint8List.fromList(utf8.encode(fb2MultiPage(pages: 8))),
      'malformed (truncated)': Uint8List.fromList(utf8.encode(fb2Malformed())),
      'wrong root': Uint8List.fromList(utf8.encode(fb2WrongRoot())),
      'non-UTF-8 (windows-1251)': fb2NonUtf8Bytes(),
      'latin1': fb2Latin1Bytes(),
      'image-heavy': Uint8List.fromList(utf8.encode(fb2ImageHeavy())),
      'with-footnote': Uint8List.fromList(utf8.encode(fb2WithFootnote())),
      'empty body': Uint8List.fromList(utf8.encode(fb2EmptyBody())),
    };
