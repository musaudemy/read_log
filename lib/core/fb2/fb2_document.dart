import 'dart:typed_data';

import 'package:equatable/equatable.dart';

/// The parsed, **pure** in-memory representation of an FB2 e-book.
///
/// This file (and all of `core/fb2/`) has **no Flutter and no Drift import** — it
/// mirrors `ProgressEngine`'s framework-free discipline. Crucially, every type
/// here is a **plain, isolate-transferable data structure**: it is built only from
/// `String` / `int` / `bool` / `List` / `Map` / [Uint8List] (no Flutter objects,
/// no closures, no streams), so an isolate (sp-r6) can `parse` an [Fb2Document]
/// off the UI thread and hand the finished value back across the port unchanged.
///
/// [Equatable] is used purely for structural value-equality (it is plain Dart, no
/// codegen, already the project's value-object library) — it adds no transfer-
/// hostile state.
///
/// What the document exposes (the contract r3/r6/r7 build on):
///  * [metadata]    — title / author / series + the set of **missing** fields.
///  * [nodes]       — the ordered, flattened reading content (see [Fb2Node]).
///  * [toc]         — the section-title **tree** ([TocEntry]) with char offsets.
///  * [binaries]    — `id → bytes` for embedded images/covers (decode is deferred
///                    to the UI — lazy — so a heavy book is not eagerly rasterised).
///  * [coverId]     — the binary id of the `<coverpage>` image, or `null`.
///  * [totalChars]  — total readable character count; the synthetic-page engine
///                    ([SyntheticPages]) turns this into pages and the importer
///                    (r3) stores it on `Books.totalChars`.
class Fb2Document extends Equatable {
  const Fb2Document({
    required this.metadata,
    required this.nodes,
    required this.toc,
    required this.binaries,
    required this.totalChars,
    this.coverId,
  });

  /// Title / author / series + the [Fb2Metadata.missingFields] set that drives
  /// the r3/r5 import prompt (AC-R2).
  final Fb2Metadata metadata;

  /// The ordered reading content, flattened to a single top-level list so a
  /// continuous-scroll reader can render it without recursion. Structural nesting
  /// (section depth) survives via [Fb2Heading.level]; the TOC tree survives via
  /// [toc].
  final List<Fb2Node> nodes;

  /// The table-of-contents **tree** (nested sections → children).
  final List<TocEntry> toc;

  /// Embedded binaries keyed by their FB2 `id` (e.g. cover + inline images).
  /// Values are raw decoded bytes; the UI decodes them lazily with a `cacheWidth`
  /// cap (the real OOM risk — sp-r6 / C7), so the parser never rasterises here.
  final Map<String, Uint8List> binaries;

  /// The binary id of the cover image (`<coverpage><image href="#id"/>`), or
  /// `null` when the book ships no cover. Always a key of [binaries] when set.
  final String? coverId;

  /// Total readable characters across all content — the input to
  /// `SyntheticPages.totalPages`. `0` for an empty/body-less book.
  final int totalChars;

  /// Whether the book carries no readable content (drives an "empty book" UI).
  bool get isEmpty => nodes.isEmpty || totalChars == 0;

  @override
  List<Object?> get props => [
        metadata,
        nodes,
        toc,
        // Map<String, Uint8List> equality: compare keys + byte content.
        _binaryFingerprint,
        coverId,
        totalChars,
      ];

  // A stable, order-independent fingerprint of the binaries map for Equatable
  // (Uint8List uses identity equality, so we hash id + length + a content sum).
  List<Object?> get _binaryFingerprint {
    final keys = binaries.keys.toList()..sort();
    return [
      for (final k in keys) [k, binaries[k]!.length, _byteSum(binaries[k]!)],
    ];
  }

  static int _byteSum(Uint8List bytes) {
    var sum = 0;
    for (final b in bytes) {
      sum = (sum + b) & 0x7fffffff;
    }
    return sum;
  }
}

// ---------------------------------------------------------------------------
// Metadata
// ---------------------------------------------------------------------------

/// Identifies which optional metadata field is **absent** in the source FB2,
/// so the importer prompts for exactly (and only) the missing ones (AC-R2).
///
/// Series is *optional* and is therefore **never** reported as missing.
enum Fb2MissingField { title, author }

/// Book identity extracted from `<description><title-info>`.
///
/// [missingFields] is the set the import prompt consumes: a field is "missing"
/// only when it is absent/blank in the file. Present fields are still returned
/// (so a partial prompt can pre-fill them).
class Fb2Metadata extends Equatable {
  const Fb2Metadata({
    this.title,
    this.author,
    this.seriesName,
    this.seriesIndex,
    this.missingFields = const {},
  });

  /// `<book-title>` text, or `null`/blank → reported in [missingFields].
  final String? title;

  /// Assembled author display name (first [middle] last), or `null` → missing.
  final String? author;

  /// `<sequence name=…>` — optional; absence is NOT a missing field.
  final String? seriesName;

  /// `<sequence number=…>` parsed to an int, or `null`.
  final int? seriesIndex;

  /// The set of required fields absent from the source (drives the prompt).
  final Set<Fb2MissingField> missingFields;

  /// Whether every required field is present (no prompt needed).
  bool get isComplete => missingFields.isEmpty;

  @override
  List<Object?> get props =>
      [title, author, seriesName, seriesIndex, missingFields];
}

// ---------------------------------------------------------------------------
// Table of contents
// ---------------------------------------------------------------------------

/// One entry in the section-title tree. [children] holds nested sections, so a
/// reader can render a collapsible TOC and jump to [charOffset].
class TocEntry extends Equatable {
  const TocEntry({
    required this.title,
    required this.charOffset,
    this.children = const [],
  });

  /// The section's display title (its `<title>` text, collapsed to one line).
  final String title;

  /// The character offset at which this section begins, used by the reader to
  /// jump (a **navigation** event — never confirmed progress, sp-r7).
  final int charOffset;

  /// Nested child sections (may be empty).
  final List<TocEntry> children;

  @override
  List<Object?> get props => [title, charOffset, children];
}

// ---------------------------------------------------------------------------
// Content nodes
// ---------------------------------------------------------------------------

/// Base type for an ordered piece of reading content. Sealed so the reader's
/// widget builder is an exhaustive `switch` (no silent "unknown node" gap).
///
/// [charOffset] is the running character offset of this node's first character
/// within the whole book — the anchor the synthetic-page engine and the TOC use.
sealed class Fb2Node extends Equatable {
  const Fb2Node({required this.charOffset});

  /// Character offset of this node's first character within the book.
  final int charOffset;

  /// The number of characters this node contributes to the book's char stream —
  /// **exactly** the amount `Fb2Parser` advanced the running count by while
  /// emitting it, so `[charOffset, charOffset + textLength)` is this node's char
  /// span and the spans of adjacent nodes tile `[0, totalChars)` with no gap or
  /// overlap (Epic C / S3 — the precondition for highlight overlap math).
  ///
  /// Per node:
  ///  * paragraph / heading — the concatenated run-text length (`text.length`);
  ///  * image — `0` (the bytes + caption are decorative chrome, not char-counted);
  ///  * verse — every run's text length across every stanza/line;
  ///  * table — every cell's collapsed-text length;
  ///  * footnote — `0` (the visible marker is counted on the paragraph that holds
  ///    it; the footnote node itself advances the count by nothing).
  int get textLength;
}

/// The structural **role** a flat paragraph-like node plays in the book
/// (fb2-rich-formatting Round 1). It is a **plain enum** — NO Flutter type — so
/// the node stays isolate-transferable + framework-free (TC-R2-PARSE-016). The
/// renderer keys every visual treatment (indent / italic / alignment / centring)
/// off this role; the parser carries it as a flat tag on one node per source
/// `<p>`/line.
///
/// **Why a flat role and not a nested container** (the load-bearing decision):
/// the page-break detector, bookmark restore (`nodeIndexForOffset`) and position
/// reporting (`topVisibleIndex`) all operate over the **top-level `nodes` list`.
/// Folding a multi-paragraph `<cite>`/`<epigraph>` into one node would hide a
/// synthetic-page boundary inside it, restore a mid-block bookmark to the top,
/// and stall confirmed-progress advancement across the whole block. So every
/// structural construct stays **one flat top-level node per source paragraph**,
/// merely role-tagged.
enum Fb2BlockRole {
  /// An ordinary body paragraph (the default; renders as it does today).
  body,

  /// A paragraph inside a `<cite>` block — an indented italic quote line.
  cite,

  /// A paragraph inside an `<epigraph>` (the container is flattened away) — an
  /// indented italic quote line.
  epigraph,

  /// A `<text-author>` attribution line — rendered right-aligned, italic, with
  /// an em-dash (the "letter on the right half" the owner reported).
  textAuthor,

  /// A `<subtitle>` — a centered sub-heading.
  subtitle,

  /// A `<subtitle>` whose collapsed text is asterisks-only (`* * *`) — a
  /// centered scene-break ornament (no body text counted differently).
  sceneBreak,
}

/// A flat paragraph-like node: an ordered list of inline [Fb2InlineRun]s (so
/// emphasis / strong survive as styled spans rather than being flattened to
/// plain text), tagged with a structural [role].
///
/// One [Fb2Paragraph] is emitted **per source `<p>`/line** regardless of role
/// (a `<cite>`'s three `<p>`s → three role=`cite` nodes; an `<epigraph>`'s inner
/// `<p>`/`<text-author>` → flat role=`epigraph`/`textAuthor` nodes), so the flat
/// 1-node-per-paragraph navigation invariant holds for every construct.
final class Fb2Paragraph extends Fb2Node {
  const Fb2Paragraph({
    required super.charOffset,
    required this.runs,
    this.role = Fb2BlockRole.body,
  });

  /// The inline runs in document order.
  final List<Fb2InlineRun> runs;

  /// The structural role driving this paragraph's rendering (default [body]).
  final Fb2BlockRole role;

  /// The concatenated plain text (used for char counting / search).
  String get text => runs.map((r) => r.text).join();

  @override
  int get textLength => _runsTextLength(runs);

  @override
  List<Object?> get props => [charOffset, runs, role];
}

/// A section title / heading. [level] is the 1-based section-nesting depth
/// (top-level section title == 1) so the reader can scale headings.
final class Fb2Heading extends Fb2Node {
  const Fb2Heading({
    required super.charOffset,
    required this.runs,
    required this.level,
  });

  /// The inline runs of the title.
  final List<Fb2InlineRun> runs;

  /// 1-based section nesting depth.
  final int level;

  /// The concatenated plain text of the title.
  String get text => runs.map((r) => r.text).join();

  @override
  int get textLength => _runsTextLength(runs);

  @override
  List<Object?> get props => [charOffset, runs, level];
}

/// A reference to an embedded image (`<image href="#id"/>`). The bytes live in
/// [Fb2Document.binaries] under [binaryId]; decode is deferred to the UI (lazy).
///
/// [caption] carries the `<image>` `title`/`alt` text when present (AC-F11). It
/// is **decorative chrome** rendered under the image — it is deliberately NOT
/// char-counted (an image stays a 0-char node), so adding caption support never
/// shifts an existing bookmark (locked by the offset golden, AC-NF2).
final class Fb2Image extends Fb2Node {
  const Fb2Image({
    required super.charOffset,
    required this.binaryId,
    this.caption,
  });

  /// The id (a key of [Fb2Document.binaries]) the image points at. May reference
  /// a binary that does not exist (degraded source) — the UI shows a placeholder.
  final String binaryId;

  /// The optional caption (`<image>` `title`/`alt`), or `null`. Not char-counted.
  final String? caption;

  /// An image is a **0-char** node (bytes + caption are decorative chrome,
  /// matching the parser, AC-NF2): adding caption support never shifts an offset.
  @override
  int get textLength => 0;

  @override
  List<Object?> get props => [charOffset, binaryId, caption];
}

/// One `<stanza>` of an [Fb2Verse]: an ordered group of verse [lines] (each a
/// list of inline runs). Plain/isolate-transferable (no Flutter type).
///
/// Stanzas are the **grouping** lost by the pre-round-1 flat-`<v>` parse: a poem
/// with two stanzas now preserves the break between them (the renderer puts
/// vertical space between stanzas), rather than collapsing every `<v>` into one
/// run-on block (AC-F7).
class Fb2VerseStanza extends Equatable {
  const Fb2VerseStanza({required this.lines});

  /// The stanza's verse lines, each a list of inline runs.
  final List<List<Fb2InlineRun>> lines;

  @override
  List<Object?> get props => [lines];
}

/// A `<poem>` / verse block that **preserves stanza grouping** (AC-F7). Each
/// [Fb2VerseStanza] holds its own ordered verse lines; the parser iterates
/// `<stanza>` → `<v>` (not a flat `descendantElements` over every `<v>`), so the
/// break between stanzas survives.
///
/// A derived flat [lines] getter (every stanza's lines concatenated in order) is
/// kept so the rare consumer that wants the raw line list need not learn the
/// stanza shape — minimising churn (Eng "keep a flat `lines` getter if cheap").
final class Fb2Verse extends Fb2Node {
  const Fb2Verse({required super.charOffset, required this.stanzas});

  /// The ordered stanzas (each a group of verse lines).
  final List<Fb2VerseStanza> stanzas;

  /// All verse lines flattened across every stanza, in document order — the
  /// derived flat view kept for minimal consumer churn (stanza breaks are lost
  /// in this view by design; use [stanzas] to render the breaks).
  List<List<Fb2InlineRun>> get lines =>
      [for (final stanza in stanzas) ...stanza.lines];

  /// Every run's text length across every stanza/line — exactly what the parser
  /// counted (it added each verse line's `_runsLength` to the running count).
  @override
  int get textLength {
    var total = 0;
    for (final line in lines) {
      total += _runsTextLength(line);
    }
    return total;
  }

  @override
  List<Object?> get props => [charOffset, stanzas];
}

/// A `<table>` linearised to rows of plain-text cells (a legible degradation of
/// the deferred full-table layout; content retained, never raw XML —
/// AC-CONTENT-LEGIBLE).
final class Fb2Table extends Fb2Node {
  const Fb2Table({required super.charOffset, required this.rows});

  /// Rows of cells; each cell is its collapsed plain text.
  final List<List<String>> rows;

  /// Every cell's collapsed-text length — exactly what the parser counted (it
  /// added each cell's `text.length` to the running count).
  @override
  int get textLength {
    var total = 0;
    for (final row in rows) {
      for (final cell in row) {
        total += cell.length;
      }
    }
    return total;
  }

  @override
  List<Object?> get props => [charOffset, rows];
}

/// A footnote: an inline-placed [marker] (e.g. `[1]`) plus the **collected note
/// text** [noteText] gathered from the `<body name="notes">` section it links to.
///
/// The popup UI is deferred (Phase-2) but the content is **reachable**: the
/// marker is preserved and the note text is kept on the node so the reader can
/// render it inline-at-end. Never dropped, never raw XML (AC-CONTENT-LEGIBLE).
final class Fb2Footnote extends Fb2Node {
  const Fb2Footnote({
    required super.charOffset,
    required this.marker,
    required this.noteText,
    this.noteId,
  });

  /// The visible reference marker text (e.g. `1`, `*`).
  final String marker;

  /// The resolved note body text (collapsed), or empty if the link dangles. Even
  /// when the link cannot be resolved, the [marker] survives (no content drop).
  final String noteText;

  /// The note's target id (the `#id` the link pointed at), for diagnostics.
  final String? noteId;

  /// A footnote node is a **0-char** node: the visible [marker] is char-counted
  /// on the paragraph that holds it (`_handleLink` adds the marker run there);
  /// the footnote node itself advances the parser's count by nothing, so its
  /// span is empty and the adjacent-node tiling stays exact.
  @override
  int get textLength => 0;

  @override
  List<Object?> get props => [charOffset, marker, noteText, noteId];
}

// ---------------------------------------------------------------------------
// Inline runs
// ---------------------------------------------------------------------------

/// The summed text length of [runs] — the single definition of "a run list's
/// char contribution", shared by every [Fb2Node.textLength] that is run-backed
/// (paragraph / heading / verse). Mirrors `Fb2Parser._runsLength` exactly (the
/// parser's char-count source), so a node's [Fb2Node.textLength] always equals
/// the amount the parser advanced the running count by.
int _runsTextLength(List<Fb2InlineRun> runs) {
  var total = 0;
  for (final run in runs) {
    total += run.text.length;
  }
  return total;
}

/// The inline styling an [Fb2InlineRun] carries. The base set is emphasis
/// (italic) and strong (bold); fb2-rich-formatting Round 1 adds
/// [superscript]/[subscript]/[code]/[strikethrough] — these style **text that
/// was already retained + char-counted** (so tagging them carries zero charOffset
/// risk). Anything still unrecognised degrades to [plain].
enum Fb2InlineStyle {
  /// No inline styling.
  plain,

  /// `<emphasis>`/`<i>` — italic.
  emphasis,

  /// `<strong>`/`<b>` — bold.
  strong,

  /// `<sup>` — superscript (true baseline-shift + smaller size in the renderer).
  superscript,

  /// `<sub>` — subscript (true baseline-shift + smaller size in the renderer).
  subscript,

  /// `<code>` — monospace.
  code,

  /// `<strikethrough>` — line-through.
  strikethrough,
}

/// A run of inline text with a single [style]. A paragraph is an ordered list of
/// these, so `the <emphasis>quick</emphasis> fox` becomes three runs
/// (`the `, `quick`/emphasis, ` fox`) — styling is preserved, not flattened.
class Fb2InlineRun extends Equatable {
  const Fb2InlineRun(this.text, {this.style = Fb2InlineStyle.plain});

  /// Convenience constructor for an emphasised (italic) run.
  const Fb2InlineRun.emphasis(this.text) : style = Fb2InlineStyle.emphasis;

  /// Convenience constructor for a strong (bold) run.
  const Fb2InlineRun.strong(this.text) : style = Fb2InlineStyle.strong;

  /// The run's literal text.
  final String text;

  /// The inline style applied to [text].
  final Fb2InlineStyle style;

  @override
  List<Object?> get props => [text, style];
}
