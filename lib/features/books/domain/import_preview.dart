import 'package:equatable/equatable.dart';

import '../../../core/fb2/fb2_document.dart';

/// The result of the **first** import step ([BookRepository.previewImport]): the
/// FB2 file has been parsed and content-hashed, but **nothing has been written**
/// to the DB or the file store yet.
///
/// The presentation layer (sp-r5) consumes this to (a) prompt the user for any
/// [missing] metadata fields, then (b) call `commitImport` with the resolved
/// [BookMetadata]. If [duplicateBookId] is non-null the same content (by sha256
/// [hash]) is already in the library — the UI surfaces "already imported" and
/// must NOT commit (AC-R3 / dedupe-before-copy).
///
/// Pure value (no Flutter/Drift): it carries the parsed [metadata], the
/// [totalChars] (the importer turns this into `totalPages` on commit), the
/// content [hash] (carried forward to `commitImport` so the hash is computed
/// exactly once), and the picked source path so `commitImport` can copy the file
/// without re-reading/re-hashing.
class ImportPreview extends Equatable {
  const ImportPreview({
    required this.pickedPath,
    required this.metadata,
    required this.totalChars,
    required this.hash,
    this.hasCover = false,
    this.duplicateBookId,
  });

  /// The original picked file path (app-external) the preview was built from;
  /// `commitImport` copies from here into app-private storage.
  final String pickedPath;

  /// The parsed FB2 identity (title/author/series) + its [Fb2Metadata.missingFields].
  final Fb2Metadata metadata;

  /// Total readable characters of the parsed body — `SyntheticPages.totalPages`
  /// turns this into the stored `totalPages` on commit (never hand-entered).
  final int totalChars;

  /// sha256 content hash of the picked file's bytes (the dedupe key, AC-R3).
  final String hash;

  /// Whether the FB2 ships a resolvable `<coverpage>` image (for the prompt UI).
  final bool hasCover;

  /// The id of an already-imported book with the **same** content [hash], or
  /// `null` when this is a fresh import. When set, the import is a duplicate and
  /// the caller must not commit (AC-R3).
  final int? duplicateBookId;

  /// Whether this preview is a re-import of already-stored content.
  bool get isDuplicate => duplicateBookId != null;

  /// The fields the user still must supply before [commitImport] can run.
  Set<Fb2MissingField> get missing => metadata.missingFields;

  @override
  List<Object?> get props => [
        pickedPath,
        metadata,
        totalChars,
        hash,
        hasCover,
        duplicateBookId,
      ];
}

/// The **resolved** book identity handed to [BookRepository.commitImport] — the
/// parsed FB2 metadata after the user has filled in any [Fb2MissingField]s
/// (AC-R2). `title` is non-nullable here precisely because commit only happens
/// once every required field is present (no book row with an empty title is ever
/// persisted — TC-R3-IMPORT-004).
class BookMetadata extends Equatable {
  const BookMetadata({
    required this.title,
    required this.author,
    this.seriesName,
    this.seriesIndex,
  });

  /// Resolved (required) book title.
  final String title;

  /// Resolved (required) author display name.
  final String author;

  /// Optional series name (FB2 `<sequence name=…>`), or `null`.
  final String? seriesName;

  /// Optional series index (FB2 `<sequence number=…>`), kept as TEXT to preserve
  /// odd values like `"2.5"`; `null` when there is no series.
  final String? seriesIndex;

  @override
  List<Object?> get props => [title, author, seriesName, seriesIndex];
}
