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
}

/// A body paragraph: an ordered list of inline [Fb2InlineRun]s (so emphasis /
/// strong survive as styled spans rather than being flattened to plain text).
final class Fb2Paragraph extends Fb2Node {
  const Fb2Paragraph({required super.charOffset, required this.runs});

  /// The inline runs in document order.
  final List<Fb2InlineRun> runs;

  /// The concatenated plain text (used for char counting / search).
  String get text => runs.map((r) => r.text).join();

  @override
  List<Object?> get props => [charOffset, runs];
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
  List<Object?> get props => [charOffset, runs, level];
}

/// A reference to an embedded image (`<image href="#id"/>`). The bytes live in
/// [Fb2Document.binaries] under [binaryId]; decode is deferred to the UI (lazy).
final class Fb2Image extends Fb2Node {
  const Fb2Image({required super.charOffset, required this.binaryId});

  /// The id (a key of [Fb2Document.binaries]) the image points at. May reference
  /// a binary that does not exist (degraded source) — the UI shows a placeholder.
  final String binaryId;

  @override
  List<Object?> get props => [charOffset, binaryId];
}

/// An `<epigraph>` block — degraded to a styled block of its inner paragraphs
/// (content retained, never dropped; AC-CONTENT-LEGIBLE).
final class Fb2Epigraph extends Fb2Node {
  const Fb2Epigraph({required super.charOffset, required this.children});

  /// The epigraph's inner block nodes (paragraphs, etc.).
  final List<Fb2Node> children;

  @override
  List<Object?> get props => [charOffset, children];
}

/// A `<poem>` / verse block. Each entry of [lines] is one verse line's inline
/// runs; rendered line-broken (linearised legibly, never raw XML).
final class Fb2Verse extends Fb2Node {
  const Fb2Verse({required super.charOffset, required this.lines});

  /// Ordered verse lines, each a list of inline runs.
  final List<List<Fb2InlineRun>> lines;

  @override
  List<Object?> get props => [charOffset, lines];
}

/// A `<table>` linearised to rows of plain-text cells (a legible degradation of
/// the deferred full-table layout; content retained, never raw XML —
/// AC-CONTENT-LEGIBLE).
final class Fb2Table extends Fb2Node {
  const Fb2Table({required super.charOffset, required this.rows});

  /// Rows of cells; each cell is its collapsed plain text.
  final List<List<String>> rows;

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

  @override
  List<Object?> get props => [charOffset, marker, noteText, noteId];
}

// ---------------------------------------------------------------------------
// Inline runs
// ---------------------------------------------------------------------------

/// The inline styling an [Fb2InlineRun] carries. FB2's MVP inline set is
/// emphasis (italic) and strong (bold); everything else degrades to [plain].
enum Fb2InlineStyle { plain, emphasis, strong }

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
