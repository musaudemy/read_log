import 'package:xml/xml.dart';

import 'fb2_document.dart';

/// Pure extraction of book identity from an FB2 `<description><title-info>`.
///
/// No Flutter / Drift import (the `xml` package is pure Dart). The single entry
/// point [extract] is tolerant: metadata-only damage (e.g. an empty
/// `<title-info>`) never throws — it just reports the field as
/// [Fb2MissingField] so the import prompt asks for it (AC-R2 / TC-R2-META-005).
abstract final class Fb2MetadataExtractor {
  const Fb2MetadataExtractor._();

  /// Builds an [Fb2Metadata] from the document's root `<FictionBook>` element.
  ///
  /// Looks up `description > title-info` and reads:
  ///  * `<book-title>`            → [Fb2Metadata.title]
  ///  * `<author>` (first/middle/last/nickname) → [Fb2Metadata.author]
  ///  * `<sequence name= number=>` → [Fb2Metadata.seriesName] / `seriesIndex`
  ///
  /// Title and author are **required** (absent/blank → reported in
  /// [Fb2Metadata.missingFields]). Series is optional and never reported missing.
  static Fb2Metadata extract(XmlElement fictionBook) {
    // `title-info` lives under `description`; both may be absent in a damaged
    // file — we degrade to "everything missing" rather than throw.
    final titleInfo = fictionBook
        .findElements('description')
        .expand((d) => d.findElements('title-info'))
        .firstOrNull;

    final title = _nonBlank(_textOf(titleInfo, 'book-title'));
    final author = _nonBlank(_extractAuthor(titleInfo));
    final (seriesName, seriesIndex) = _extractSeries(titleInfo);

    final missing = <Fb2MissingField>{
      if (title == null) Fb2MissingField.title,
      if (author == null) Fb2MissingField.author,
    };

    return Fb2Metadata(
      title: title,
      author: author,
      seriesName: seriesName,
      seriesIndex: seriesIndex,
      missingFields: missing,
    );
  }

  /// Assembles the author display name from the first `<author>` element in the
  /// locked order **first → middle → last**, falling back to `<nickname>` when
  /// no name parts exist. Whitespace-collapsed. Returns `null` when nothing
  /// usable is present.
  static String? _extractAuthor(XmlElement? titleInfo) {
    if (titleInfo == null) return null;
    final author = titleInfo.findElements('author').firstOrNull;
    if (author == null) return null;

    final parts = <String>[];
    for (final tag in const ['first-name', 'middle-name', 'last-name']) {
      final part = _nonBlank(_textOf(author, tag));
      if (part != null) parts.add(part);
    }
    if (parts.isNotEmpty) return parts.join(' ');

    // No name parts → fall back to a nickname (common for pen names).
    return _nonBlank(_textOf(author, 'nickname'));
  }

  /// Reads `<sequence name= number=>`; absence yields `(null, null)`.
  static (String?, int?) _extractSeries(XmlElement? titleInfo) {
    if (titleInfo == null) return (null, null);
    final seq = titleInfo.findElements('sequence').firstOrNull;
    if (seq == null) return (null, null);
    final name = _nonBlank(seq.getAttribute('name'));
    final index = int.tryParse((seq.getAttribute('number') ?? '').trim());
    return (name, index);
  }

  /// Collapsed text of the first child [tag] of [parent], or `null`.
  static String? _textOf(XmlElement? parent, String tag) {
    if (parent == null) return null;
    final el = parent.findElements(tag).firstOrNull;
    return el == null ? null : _collapse(el.innerText);
  }

  /// Collapses runs of whitespace to single spaces and trims the ends.
  static String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Returns [s] trimmed, or `null` if it is null/blank after collapsing.
  static String? _nonBlank(String? s) {
    if (s == null) return null;
    final t = _collapse(s);
    return t.isEmpty ? null : t;
  }
}
