import 'package:equatable/equatable.dart';

/// A **visible-page-change notification** — the r6→r7 seam (parent plan / Eng
/// C-section; AC-R13).
///
/// The reader ([ReaderCubit]) emits one of these on every change of the
/// on-screen synthetic page: a [charOffset] (the device-independent position,
/// ADR-2/C4), its derived synthetic [page], and an [isJump] flag.
///
///  * [isJump] == `false` — a normal continuous scroll (the candidate for
///    *confirmed* reading progress + the resume bookmark in r7's pure tracker).
///  * [isJump] == `true` — a TOC / go-to **navigation** jump: it moves the
///    bookmark only, and must **never** advance confirmed progress (AC-R13).
///
/// r7 subscribes to `ReaderCubit.pageChanges` and feeds each event (plus the
/// dwell time it measures) into its pure `ReadingTracker`; r6 only *describes*
/// the change — it owns no dwell / confirmed-progress logic (the r6/r7 boundary).
class ReaderPageChange extends Equatable {
  const ReaderPageChange({
    required this.charOffset,
    required this.page,
    required this.isJump,
  });

  /// The current furthest-visible char offset within the book.
  final int charOffset;

  /// The 0-based synthetic page derived from [charOffset]
  /// (`SyntheticPages.pageForOffset`).
  final int page;

  /// Whether this change was a navigation jump (TOC / go-to) rather than a
  /// continuous scroll. r7 uses this to gate confirmed progress (AC-R13).
  final bool isJump;

  @override
  List<Object?> get props => [charOffset, page, isJump];
}
