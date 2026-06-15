import 'package:equatable/equatable.dart';

/// A user-created **highlight** (Epic C / ADR-C2): a colored span over a char
/// range, rendered as a background behind the text on every open/scroll.
///
/// A framework-free value object (no Flutter/Drift) the `BookmarksRepository`
/// maps a Drift `HighlightRow` onto. The span is `[startOffset, endOffset)` with
/// `startOffset < endOffset`; [colorId] is the 4-color palette index
/// (`0..3` — yellow/green/blue/pink, ADR-C4). The actual render color (day/night
/// aware) is resolved by the palette in a later stage; here it is just the int.
class Highlight extends Equatable {
  const Highlight({
    required this.id,
    required this.bookId,
    required this.startOffset,
    required this.endOffset,
    required this.colorId,
    required this.snippet,
    required this.createdAt,
  });

  /// Surrogate row id (the delete key).
  final int id;

  /// The owning book id.
  final int bookId;

  /// Inclusive start char offset of the highlighted span (`start < end`).
  final int startOffset;

  /// Exclusive end char offset of the highlighted span.
  final int endOffset;

  /// The 4-color palette index (`0..3` — the swatch row + color dots + the
  /// derived last-used color all key off this index, ADR-C4).
  final int colorId;

  /// The highlighted text, kept for the bookmarks-sheet list label.
  final String snippet;

  /// When the highlight was created. The most-recent highlight's [colorId] is
  /// the derived "last-used color" (ADR-C4 — no extra column).
  final DateTime createdAt;

  @override
  List<Object?> get props =>
      [id, bookId, startOffset, endOffset, colorId, snippet, createdAt];
}

/// The number of fixed highlight palette colors (Epic C / ADR-C4): yellow(0) /
/// green(1) / blue(2) / pink(3). The actual render colors (day/night aware) land
/// in a later stage's palette; this is the count the `colorId` index lives in
/// (`0..3`). Kept beside [Highlight] so the index domain has a named home.
///
/// This stays a Flutter-free literal **on purpose** — the domain layer must not
/// import the theme/Flutter `HighlightColor` enum. It is the domain mirror of
/// `HighlightColor.count` (== `HighlightColor.values.length`); a cross-assertion
/// test (TC-C-PAL-001) locks the two together so they can never silently diverge
/// if a palette color is added.
const int kHighlightColorCount = 4;

/// The default highlight palette index — yellow (ADR-C4): the "last-used color"
/// fallback when a book has no highlight yet.
const int kDefaultHighlightColorId = 0;
