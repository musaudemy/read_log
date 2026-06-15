import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'fb2_document.dart';
import 'fb2_metadata.dart';
import 'windows1251.dart';

/// The hard ceiling on an FB2 file's size (bytes), the AC-PARSE-ROBUST guard
/// (H-2). Files larger than this are **rejected before any read/parse** — both
/// on import (a typed `ImportFailure`) and on open (a typed `ReaderError`) — so
/// a pathologically large/image-heavy file can never run the (CPU/memory-bound)
/// XML parse and OOM/ANR the app. 32 MiB comfortably exceeds any real FB2 (the
/// AC-PERF "large" fixture is ~6 MB) while staying well under a memory cliff.
const int kMaxFb2Bytes = 32 * 1024 * 1024;

/// A typed, **user-safe** FB2 parse failure.
///
/// The contract (AC-PARSE-ROBUST / CEO 4.4):
///  * Thrown only on **fatal** input — input that cannot yield a document at all
///    (not well-formed XML, missing `<FictionBook>` root). A merely *sparse*
///    book (empty body, missing metadata, dangling footnote, odd-but-decodable
///    encoding) does **not** throw — it degrades.
///  * [message] is short and human-readable and **never contains raw XML** — the
///    underlying `XmlException` (which embeds source snippets) is wrapped, its
///    text is **not** copied into [message], and the original is kept only on
///    [cause] for debug logging, never surfaced to the UI.
class Fb2ParseException implements Exception {
  const Fb2ParseException(this.message, {this.cause});

  /// A short, friendly, XML-free description (safe to show the user).
  final String message;

  /// The underlying error (e.g. an `XmlException`), for debug logging only —
  /// never surfaced to the UI.
  final Object? cause;

  @override
  String toString() => 'Fb2ParseException: $message';
}

/// The pure FB2 reader: XML bytes/string → [Fb2Document].
///
/// No Flutter / Drift import (the `xml` package is pure Dart), so the whole class
/// is unit-testable and — because [Fb2Document] is a plain transferable value —
/// callable inside an isolate (sp-r6 / C7). Deterministic: the same bytes always
/// produce a byte-identical document (AC-R10).
abstract final class Fb2Parser {
  const Fb2Parser._();

  /// Parses raw FB2 [bytes], decoding by the `<?xml encoding=…?>` declaration
  /// (FB2 is frequently **windows-1251**, not UTF-8) with a tolerant fallback.
  ///
  /// Throws [Fb2ParseException] on fatal/malformed input (never leaks raw XML).
  static Fb2Document parse(List<int> bytes) => parseString(_decode(bytes));

  /// Parses an already-decoded FB2 [source] string. Prefer [parse] for files —
  /// it honours the declared encoding. Throws [Fb2ParseException] on fatal input.
  static Fb2Document parseString(String source) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(source);
    } on XmlException catch (e) {
      // Wrap WITHOUT copying the XmlException's text (it embeds source snippets)
      // into the user-facing message — only onto `cause` for debug logging.
      throw Fb2ParseException(
        'This file is not a valid FB2 book (it could not be read).',
        cause: e,
      );
    }

    final root = doc.rootElement;
    if (_local(root) != 'FictionBook') {
      throw const Fb2ParseException(
        'This file is not an FB2 book (missing FictionBook root).',
      );
    }

    final binaries = _collectBinaries(root);
    final notes = _collectNotes(root);
    final metadata = Fb2MetadataExtractor.extract(root);

    // The MAIN body is the first <body> WITHOUT a name attribute (named bodies
    // such as `name="notes"` hold footnote targets, collected separately above).
    final bodies = _childrenNamed(root, 'body');
    final mainBody =
        bodies.where((b) => b.getAttribute('name') == null).firstOrNull ??
            bodies.firstOrNull;

    final builder = _ContentBuilder(notes: notes);
    if (mainBody != null) {
      for (final section in _childrenNamed(mainBody, 'section')) {
        builder.visitSection(section, level: 1);
      }
      // Some books put paragraphs/images directly under <body> (no <section>).
      for (final child in mainBody.childElements) {
        if (_local(child) != 'section') {
          builder.visitBlock(child, headingLevel: 1);
        }
      }
    }

    return Fb2Document(
      metadata: metadata,
      nodes: builder.nodes,
      toc: builder.toc,
      binaries: binaries,
      coverId: _coverId(root, binaries),
      totalChars: builder.charCount,
    );
  }

  // -------------------------------------------------------------------------
  // Encoding
  // -------------------------------------------------------------------------

  /// Decodes [bytes] using the encoding declared in the XML prolog
  /// (`<?xml … encoding="…"?>`), defaulting to UTF-8, with a tolerant fallback
  /// to windows-1251 / latin1 if UTF-8 decoding fails on undeclared bytes.
  static String _decode(List<int> bytes) {
    final declared = _sniffEncoding(bytes);
    switch (declared) {
      case 'windows-1251':
      case 'cp1251':
      case 'windows1251':
        return Windows1251.decode(bytes);
      case 'iso-8859-1':
      case 'latin1':
      case 'latin-1':
        return latin1.decode(bytes, allowInvalid: true);
      case 'utf-8':
      case 'utf8':
      case '':
      case null:
        // Declared UTF-8 (or nothing declared) → try strict UTF-8; on malformed
        // bytes fall back to windows-1251 (the common legacy case) so we never
        // throw on a merely-mislabelled-but-readable file.
        try {
          return utf8.decode(bytes);
        } on FormatException {
          return Windows1251.decode(bytes);
        }
      default:
        // Unknown declared encoding → best-effort UTF-8, then windows-1251.
        try {
          return utf8.decode(bytes);
        } on FormatException {
          return Windows1251.decode(bytes);
        }
    }
  }

  /// Reads the `encoding="…"` value from the leading `<?xml …?>` declaration by
  /// scanning the first bytes as ASCII (the prolog is always ASCII). Returns the
  /// lower-cased encoding name, or `null` if none is declared.
  static String? _sniffEncoding(List<int> bytes) {
    // Scan at most the first 200 bytes — the declaration is always at the start.
    final limit = bytes.length < 200 ? bytes.length : 200;
    final head = StringBuffer();
    for (var i = 0; i < limit; i++) {
      final b = bytes[i];
      // Only printable ASCII matters for the prolog; skip high bytes/control.
      if (b >= 0x20 && b < 0x7f) head.writeCharCode(b);
    }
    final prolog = head.toString();
    final match =
        RegExp(r'''encoding\s*=\s*["']([^"']+)["']''', caseSensitive: false)
            .firstMatch(prolog);
    return match?.group(1)?.trim().toLowerCase();
  }

  // -------------------------------------------------------------------------
  // Binaries / cover
  // -------------------------------------------------------------------------

  /// Collects every `<binary id=… content-type=…>` (base64) into `id → bytes`.
  /// A binary that fails to base64-decode is skipped (content is preserved where
  /// possible; a corrupt image never aborts the whole parse).
  static Map<String, Uint8List> _collectBinaries(XmlElement root) {
    final out = <String, Uint8List>{};
    for (final bin
        in root.descendantElements.where((e) => _local(e) == 'binary')) {
      final id = bin.getAttribute('id');
      if (id == null || id.isEmpty) continue;
      final raw = bin.innerText.replaceAll(RegExp(r'\s'), '');
      if (raw.isEmpty) continue;
      try {
        out[id] = base64.decode(raw);
      } on FormatException {
        // Corrupt base64 → skip this binary, keep parsing the rest.
      }
    }
    return out;
  }

  /// Resolves the cover binary id from `<coverpage><image href="#id"/>`, if the
  /// referenced binary exists.
  static String? _coverId(XmlElement root, Map<String, Uint8List> binaries) {
    final cover = root.descendantElements
        .where((e) => _local(e) == 'coverpage')
        .firstOrNull;
    if (cover == null) return null;
    final image =
        cover.descendantElements.where((e) => _local(e) == 'image').firstOrNull;
    if (image == null) return null;
    final id = _imageRef(image);
    return (id != null && binaries.containsKey(id)) ? id : null;
  }

  // -------------------------------------------------------------------------
  // Footnote targets
  // -------------------------------------------------------------------------

  /// Collects footnote/endnote bodies: every `<section id=…>` inside a named
  /// `<body name="notes">` (or any named body), keyed by id → collapsed text.
  static Map<String, String> _collectNotes(XmlElement root) {
    final out = <String, String>{};
    for (final body in _childrenNamed(root, 'body')) {
      if (body.getAttribute('name') == null) continue; // main body, not notes
      for (final section
          in body.descendantElements.where((e) => _local(e) == 'section')) {
        final id = section.getAttribute('id');
        if (id == null || id.isEmpty) continue;
        out[id] = _collapse(section.innerText);
      }
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // Small XML helpers (namespace-agnostic: match by LOCAL name)
  // -------------------------------------------------------------------------

  /// The local (namespace-stripped) name of an element.
  static String _local(XmlElement e) => e.name.local;

  /// Direct child elements of [parent] whose local name is [name].
  static Iterable<XmlElement> _childrenNamed(XmlElement parent, String name) =>
      parent.childElements.where((e) => _local(e) == name);

  /// The image reference of an `<image>` element: the value of its `href`-local
  /// attribute (xlink/`l:href`), with a leading `#` stripped.
  static String? _imageRef(XmlElement image) {
    for (final attr in image.attributes) {
      if (attr.name.local == 'href') {
        var v = attr.value.trim();
        if (v.startsWith('#')) v = v.substring(1);
        return v.isEmpty ? null : v;
      }
    }
    return null;
  }

  /// Collapses whitespace runs to single spaces and trims.
  static String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Walks the FB2 body, emitting flat ordered [Fb2Node]s, the TOC tree, and the
/// running character count. Stateful but local to one parse (not transferable).
class _ContentBuilder {
  _ContentBuilder({required this.notes});

  /// Footnote-id → collected note text (for legible footnote degradation).
  final Map<String, String> notes;

  final List<Fb2Node> nodes = [];
  final List<TocEntry> toc = [];
  int charCount = 0;

  /// Visits a top-level `<section>`, appending its [TocEntry] to the root [toc].
  void visitSection(XmlElement section, {required int level}) {
    toc.add(_visit(section, level: level));
  }

  /// Visits a section, returning its [TocEntry] (its `<title>` becomes a heading
  /// node + TOC title, its blocks emit nodes, and nested sections recurse into
  /// child entries) — all appended to the flat [nodes] list in reading order.
  TocEntry _visit(XmlElement section, {required int level}) {
    final startOffset = charCount;
    final titleEl = Fb2Parser._childrenNamed(section, 'title').firstOrNull;
    String tocTitle = '';
    if (titleEl != null) {
      final runs = <Fb2InlineRun>[];
      for (final p in titleEl.childElements) {
        _appendInline(p, runs);
      }
      final headingOffset = charCount;
      tocTitle = runs.map((r) => r.text).join().trim();
      charCount += _runsLength(runs);
      nodes.add(
        Fb2Heading(
          charOffset: headingOffset,
          runs: runs,
          level: level,
        ),
      );
    }

    final children = <TocEntry>[];
    for (final child in section.childElements) {
      final name = Fb2Parser._local(child);
      if (name == 'title') {
        continue;
      } else if (name == 'section') {
        children.add(_visit(child, level: level + 1));
      } else {
        visitBlock(child, headingLevel: level);
      }
    }
    return TocEntry(
      title: tocTitle,
      charOffset: startOffset,
      children: children,
    );
  }

  /// Visits a block-level element (paragraph, image, epigraph, poem, table, …),
  /// tagging structural paragraphs with their [Fb2BlockRole] (cite / subtitle /
  /// scene-break, etc.) so the renderer can style them book-like (Round 1).
  /// Unknown blocks degrade to a paragraph of their text (never dropped).
  ///
  /// [role] is the role to tag plain `<p>`s emitted under this element — it is
  /// how a `<cite>`/`<epigraph>` propagates its role to its inner paragraphs
  /// **without** a nesting container (the flat 1-node-per-paragraph rule).
  void visitBlock(
    XmlElement el, {
    required int headingLevel,
    Fb2BlockRole role = Fb2BlockRole.body,
  }) {
    switch (Fb2Parser._local(el)) {
      case 'p':
        _emitParagraph(el, role: role);
      case 'subtitle':
        _emitSubtitle(el);
      case 'text-author':
        // An attribution line: right-aligned em-dash (AC-F3). Tagged textAuthor
        // wherever it appears (top-level, inside a cite, or inside an epigraph).
        _emitParagraph(el, role: Fb2BlockRole.textAuthor);
      case 'cite':
        // A <cite>'s inner <p>s → flat role=cite nodes (one per <p>); a nested
        // <text-author> inside it stays textAuthor (AC-F2). No container node.
        for (final child in el.childElements) {
          visitBlock(
            child,
            headingLevel: headingLevel,
            role: Fb2BlockRole.cite,
          );
        }
      case 'empty-line':
        // A blank separator paragraph (keeps vertical rhythm; no content drop).
        nodes.add(Fb2Paragraph(charOffset: charCount, runs: const []));
      case 'image':
        _emitImage(el);
      case 'epigraph':
        _emitEpigraph(el);
      case 'poem':
        _emitVerse(el);
      case 'table':
        _emitTable(el);
      case 'annotation':
        // Annotation = a block of paragraphs; degrade to paragraphs.
        for (final child in el.childElements) {
          visitBlock(child, headingLevel: headingLevel, role: role);
        }
      default:
        // Any other element: keep its text as a paragraph so nothing is lost
        // and raw XML never leaks. (A `cite`'s inner <p>s would already match.)
        if (el.childElements.isEmpty) {
          _emitParagraph(el, role: role);
        } else {
          for (final child in el.childElements) {
            visitBlock(child, headingLevel: headingLevel, role: role);
          }
        }
    }
  }

  void _emitParagraph(XmlElement p, {Fb2BlockRole role = Fb2BlockRole.body}) {
    final runs = <Fb2InlineRun>[];
    final offset = charCount;
    _appendInline(p, runs);
    charCount += _runsLength(runs);
    nodes.add(Fb2Paragraph(charOffset: offset, runs: runs, role: role));
  }

  /// Emits a `<subtitle>` as a centered sub-heading (role=subtitle), OR — when
  /// its collapsed text is asterisks-only (`***` / `* * *`) — a centered
  /// scene-break ornament (role=sceneBreak). The text is char-counted identically
  /// either way (it always went through `_appendInline`/`_runsLength`), so the
  /// sceneBreak classification carries no charOffset change (AC-NF2).
  void _emitSubtitle(XmlElement subtitle) {
    final runs = <Fb2InlineRun>[];
    final offset = charCount;
    _appendInline(subtitle, runs);
    charCount += _runsLength(runs);
    final collapsed = Fb2Parser._collapse(runs.map((r) => r.text).join());
    final isOrnament =
        collapsed.isNotEmpty && _asterisksOnly.hasMatch(collapsed);
    nodes.add(
      Fb2Paragraph(
        charOffset: offset,
        runs: runs,
        role: isOrnament ? Fb2BlockRole.sceneBreak : Fb2BlockRole.subtitle,
      ),
    );
  }

  /// A subtitle made only of asterisks (and the spaces between them): a scene
  /// break, not a real sub-heading.
  static final RegExp _asterisksOnly = RegExp(r'^[\*\s]+$');

  void _emitImage(XmlElement image) {
    final ref = Fb2Parser._imageRef(image);
    if (ref == null) return; // a hrefless image carries no content
    // Caption (title/alt) is decorative chrome — carried for the renderer but
    // deliberately NOT char-counted (the image stays a 0-char node; AC-F11).
    final caption = _imageCaption(image);
    nodes.add(Fb2Image(charOffset: charCount, binaryId: ref, caption: caption));
  }

  /// The `<image>` caption from its `title` or `alt` attribute (collapsed), or
  /// `null` when neither is present/non-empty.
  String? _imageCaption(XmlElement image) {
    final raw = image.getAttribute('title') ?? image.getAttribute('alt');
    if (raw == null) return null;
    final collapsed = Fb2Parser._collapse(raw);
    return collapsed.isEmpty ? null : collapsed;
  }

  /// Emits an `<epigraph>` as **flat** role=`epigraph` paragraphs (the container
  /// is gone — fb2-rich-formatting Round 1). Each inner `<p>` becomes one flat
  /// role=epigraph node and an inner `<text-author>` a flat role=textAuthor node,
  /// so a synthetic-page boundary inside the epigraph stays visible and a
  /// mid-epigraph bookmark restores correctly (the navigation-corruption fix).
  void _emitEpigraph(XmlElement epigraph) {
    for (final child in epigraph.childElements) {
      visitBlock(child, headingLevel: 1, role: Fb2BlockRole.epigraph);
    }
  }

  void _emitVerse(XmlElement poem) {
    final offset = charCount;
    final stanzas = <Fb2VerseStanza>[];

    // Walk the poem's DIRECT children in document order, grouping by <stanza>
    // while ALSO preserving any stray <v> placed directly under <poem> (outside
    // a stanza). The grouping between stanzas survives (AC-F7), AND no <v> is
    // ever dropped: a (DTD-invalid but cheap-to-handle) loose <v> would, under a
    // pure <stanza>→<v> walk, be silently lost from BOTH rendering and the char
    // count → totalChars would shrink and every stored bookmark/confirmed offset
    // for that book would shift on the next open (the offset-drift class the
    // golden protects). Consecutive loose <v>s accumulate into one "loose"
    // stanza, flushed at the next <stanza> boundary / poem end — so the char
    // count equals the old "every <v>" accounting (byte-identical totalChars for
    // ANY poem). Poem <title>/<text-author> chars are intentionally NOT counted
    // (unchanged from the pre-round-1 <v> path).
    var loose = <List<Fb2InlineRun>>[];
    void flushLoose() {
      if (loose.isNotEmpty) {
        stanzas.add(Fb2VerseStanza(lines: loose));
        loose = <List<Fb2InlineRun>>[];
      }
    }

    List<Fb2InlineRun> lineRuns(XmlElement v) {
      final runs = <Fb2InlineRun>[];
      _appendInline(v, runs);
      charCount += _runsLength(runs);
      return runs;
    }

    for (final child in poem.childElements) {
      switch (Fb2Parser._local(child)) {
        case 'stanza':
          flushLoose(); // a stanza boundary ends any run of loose lines
          final lines = <List<Fb2InlineRun>>[];
          for (final v
              in child.childElements.where((e) => Fb2Parser._local(e) == 'v')) {
            lines.add(lineRuns(v));
          }
          if (lines.isNotEmpty) stanzas.add(Fb2VerseStanza(lines: lines));
        case 'v':
          // A stray <v> outside any <stanza> — accumulate into the loose group.
          loose.add(lineRuns(child));
      }
    }
    flushLoose(); // any trailing loose lines

    // A poem with no <stanza>/<v> at all (e.g. only a <title>) keeps its inline
    // text as a single-line single stanza so nothing is dropped (the legible
    // fallback).
    if (stanzas.isEmpty) {
      final runs = <Fb2InlineRun>[];
      _appendInline(poem, runs);
      charCount += _runsLength(runs);
      stanzas.add(Fb2VerseStanza(lines: [runs]));
    }
    nodes.add(Fb2Verse(charOffset: offset, stanzas: stanzas));
  }

  void _emitTable(XmlElement table) {
    final offset = charCount;
    final rows = <List<String>>[];
    for (final tr
        in table.descendantElements.where((e) => Fb2Parser._local(e) == 'tr')) {
      final cells = <String>[];
      for (final cell in tr.childElements.where(
        (e) => Fb2Parser._local(e) == 'td' || Fb2Parser._local(e) == 'th',
      )) {
        final text = Fb2Parser._collapse(cell.innerText);
        cells.add(text);
        charCount += text.length;
      }
      if (cells.isNotEmpty) rows.add(cells);
    }
    nodes.add(Fb2Table(charOffset: offset, rows: rows));
  }

  /// Appends the inline content of [el] to [runs], honouring emphasis/strong and
  /// resolving footnote links (`<a type="note" href="#id">`) into [Fb2Footnote]
  /// nodes whose collected note text stays reachable.
  void _appendInline(
    XmlElement el,
    List<Fb2InlineRun> runs, {
    Fb2InlineStyle style = Fb2InlineStyle.plain,
  }) {
    for (final node in el.children) {
      if (node is XmlText || node is XmlCDATA) {
        final text = node.value ?? '';
        if (text.isNotEmpty) runs.add(Fb2InlineRun(text, style: style));
      } else if (node is XmlElement) {
        final name = node.name.local;
        switch (name) {
          case 'emphasis':
          case 'i':
            _appendInline(node, runs, style: Fb2InlineStyle.emphasis);
          case 'strong':
          case 'b':
            _appendInline(node, runs, style: Fb2InlineStyle.strong);
          // The Round-1 inline styles: their text was ALREADY retained + counted
          // (the old `default` branch recursed) — we only TAG the style now, so
          // the char count is byte-identical (AC-NF2). `<sup>`/`<sub>` get a true
          // baseline-shift in the renderer; `<code>` monospace; the rest
          // line-through.
          case 'sup':
            _appendInline(node, runs, style: Fb2InlineStyle.superscript);
          case 'sub':
            _appendInline(node, runs, style: Fb2InlineStyle.subscript);
          case 'code':
            _appendInline(node, runs, style: Fb2InlineStyle.code);
          case 'strikethrough':
            _appendInline(node, runs, style: Fb2InlineStyle.strikethrough);
          case 'a':
            _handleLink(node, runs, style);
          default:
            // Any other inline element (style/…) → keep its text, inherited style.
            _appendInline(node, runs, style: style);
        }
      }
    }
  }

  /// Handles an inline `<a>`: a `type="note"` link becomes a footnote (marker +
  /// resolved note text); any other link degrades to its visible text.
  void _handleLink(
    XmlElement a,
    List<Fb2InlineRun> runs,
    Fb2InlineStyle style,
  ) {
    final isNote = (a.getAttribute('type') ?? '').toLowerCase() == 'note';
    final href = _href(a);
    final marker = Fb2Parser._collapse(a.innerText);
    if (isNote && href != null) {
      // Footnote: keep the marker in-line AND attach the collected note text so
      // it is reachable (never dropped, never raw XML).
      final id = href.startsWith('#') ? href.substring(1) : href;
      if (marker.isNotEmpty) {
        runs.add(Fb2InlineRun(marker, style: style));
        charCount += marker.length;
      }
      nodes.add(
        Fb2Footnote(
          charOffset: charCount,
          marker: marker.isEmpty ? id : marker,
          noteText: notes[id] ?? '',
          noteId: id,
        ),
      );
    } else {
      // Plain link → just its visible text.
      if (marker.isNotEmpty) runs.add(Fb2InlineRun(marker, style: style));
    }
  }

  String? _href(XmlElement a) {
    for (final attr in a.attributes) {
      if (attr.name.local == 'href') return attr.value.trim();
    }
    return null;
  }

  int _runsLength(List<Fb2InlineRun> runs) =>
      runs.fold(0, (sum, r) => sum + r.text.length);
}
