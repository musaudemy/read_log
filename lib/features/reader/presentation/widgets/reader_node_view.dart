import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/fb2/fb2_document.dart';
import '../../../../core/theme/theme.dart';

/// Renders one [Fb2Node] of the reading canvas in the active reading palette +
/// type scale (design-spec B.1 / Part C). A single dispatcher so the lazy
/// `ListView.builder` builds **one** of these per visible node (the AC-PERF
/// lazy-build invariant) and the switch over the sealed [Fb2Node] is exhaustive
/// (no "unknown node" gap).
///
/// Tokens-only: every color comes from [ReadingThemeColors] and every text
/// style from [ReadingTextStyles]; gaps/padding from [AppSpacing]. No raw
/// color/size literals.
class Fb2NodeView extends StatelessWidget {
  const Fb2NodeView({
    required this.node,
    required this.colors,
    required this.family,
    required this.step,
    required this.binaries,
    this.imageCacheWidth = kReaderImageCacheWidth,
    super.key,
  });

  /// The node to render.
  final Fb2Node node;

  /// The active reading-canvas palette.
  final ReadingThemeColors colors;

  /// The active font family.
  final ReadingFontFamily family;

  /// The active body size step.
  final ReadingFontSizeStep step;

  /// The document binaries (image bytes) for [Fb2Image] resolution.
  final Map<String, Uint8List> binaries;

  /// The lazy-decode `cacheWidth` cap for inline images (the OOM guard, C7).
  final int imageCacheWidth;

  @override
  Widget build(BuildContext context) {
    switch (node) {
      case Fb2Paragraph p:
        return _ParagraphView(
          runs: p.runs,
          colors: colors,
          family: family,
          step: step,
        );
      case Fb2Heading h:
        return _HeadingView(
          runs: h.runs,
          colors: colors,
          family: family,
          step: step,
        );
      case Fb2Image img:
        return ReaderImageView(
          binaryId: img.binaryId,
          binaries: binaries,
          colors: colors,
          family: family,
          step: step,
          cacheWidth: imageCacheWidth,
        );
      case Fb2Epigraph e:
        return _EpigraphView(
          children: e.children,
          colors: colors,
          family: family,
          step: step,
          binaries: binaries,
          imageCacheWidth: imageCacheWidth,
        );
      case Fb2Verse v:
        return _VerseView(
          lines: v.lines,
          colors: colors,
          family: family,
          step: step,
        );
      case Fb2Table t:
        return _TableView(
          rows: t.rows,
          colors: colors,
          family: family,
          step: step,
        );
      case Fb2Footnote f:
        return _FootnoteView(
          footnote: f,
          colors: colors,
          family: family,
          step: step,
        );
    }
  }
}

/// The default lazy-decode width cap for reader images (logical-ish px). Bounds
/// the decoded bitmap so a huge embedded image can't blow memory (Eng C7 /
/// AC-PERF). A named token, not a magic literal.
const int kReaderImageCacheWidth = 1080;

// ---------------------------------------------------------------------------
// Inline runs → TextSpans
// ---------------------------------------------------------------------------

/// Builds a [TextSpan] tree from inline [runs], styling emphasis/strong via
/// [ReadingTextStyles] so italics/bold survive (never flattened — AC-R7).
TextSpan inlineSpan({
  required List<Fb2InlineRun> runs,
  required ReadingThemeColors colors,
  required ReadingFontFamily family,
  required ReadingFontSizeStep step,
}) {
  TextStyle styleFor(Fb2InlineStyle s) {
    switch (s) {
      case Fb2InlineStyle.emphasis:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.emphasis,
        );
      case Fb2InlineStyle.strong:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.strong,
        );
      case Fb2InlineStyle.plain:
        return ReadingTextStyles.resolve(
          family: family,
          step: step,
          role: ReadingTextRole.body,
        );
    }
  }

  return TextSpan(
    children: [
      for (final run in runs)
        TextSpan(
          text: run.text,
          style: styleFor(run.style).copyWith(color: colors.readingText),
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Paragraph
// ---------------------------------------------------------------------------

class _ParagraphView extends StatelessWidget {
  const _ParagraphView({
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
  });

  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  @override
  Widget build(BuildContext context) {
    // An empty paragraph (from <empty-line>) keeps vertical rhythm.
    if (runs.isEmpty) {
      return const SizedBox(height: AppSpacing.lg);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SelectableText.rich(
        inlineSpan(runs: runs, colors: colors, family: family, step: step),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Heading
// ---------------------------------------------------------------------------

class _HeadingView extends StatelessWidget {
  const _HeadingView({
    required this.runs,
    required this.colors,
    required this.family,
    required this.step,
  });

  final List<Fb2InlineRun> runs;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  @override
  Widget build(BuildContext context) {
    final style = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.title,
    ).copyWith(color: colors.readingText);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl, bottom: AppSpacing.md),
      child: SelectableText.rich(
        TextSpan(
          children: [
            for (final run in runs) TextSpan(text: run.text, style: style),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Image (lazy decode + cacheWidth cap — the OOM guard)
// ---------------------------------------------------------------------------

/// An inline FB2 image, decoded **lazily** with a bounded [cacheWidth] (Eng C7 /
/// AC-PERF). Built only when its node scrolls on-screen (the `ListView.builder`
/// guarantee); a missing/undecodable binary degrades to a captioned placeholder
/// (never a broken-image glyph — AC-CONTENT-LEGIBLE / design-spec E.1).
class ReaderImageView extends StatelessWidget {
  const ReaderImageView({
    required this.binaryId,
    required this.binaries,
    required this.colors,
    required this.family,
    required this.step,
    this.cacheWidth = kReaderImageCacheWidth,
    super.key,
  });

  final String binaryId;
  final Map<String, Uint8List> binaries;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  /// The decode width cap passed to [Image.memory] — bounds the rasterised
  /// bitmap regardless of the source image's pixel size.
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final bytes = binaries[binaryId];
    final captionStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
    ).copyWith(color: colors.readingTextSecondary);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: bytes == null
          ? _placeholder(captionStyle)
          : Image.memory(
              bytes,
              fit: BoxFit.contain,
              // The lazy-decode OOM guard: cap the decoded width (C7).
              cacheWidth: cacheWidth,
              // A decode failure degrades to the same captioned placeholder.
              errorBuilder: (context, error, stack) =>
                  _placeholder(captionStyle),
            ),
    );
  }

  Widget _placeholder(TextStyle captionStyle) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text('[image]', style: captionStyle),
        ),
      );
}

// ---------------------------------------------------------------------------
// Epigraph (styled block of inner nodes)
// ---------------------------------------------------------------------------

class _EpigraphView extends StatelessWidget {
  const _EpigraphView({
    required this.children,
    required this.colors,
    required this.family,
    required this.step,
    required this.binaries,
    required this.imageCacheWidth,
  });

  final List<Fb2Node> children;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;
  final Map<String, Uint8List> binaries;
  final int imageCacheWidth;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xl,
        bottom: AppSpacing.md,
      ),
      child: Container(
        padding: const EdgeInsets.only(left: AppSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: colors.readingDivider, width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final child in children)
              Fb2NodeView(
                node: child,
                colors: colors,
                family: family,
                step: step,
                binaries: binaries,
                imageCacheWidth: imageCacheWidth,
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Verse (line-broken)
// ---------------------------------------------------------------------------

class _VerseView extends StatelessWidget {
  const _VerseView({
    required this.lines,
    required this.colors,
    required this.family,
    required this.step,
  });

  final List<List<Fb2InlineRun>> lines;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            SelectableText.rich(
              inlineSpan(
                runs: line,
                colors: colors,
                family: family,
                step: step,
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Table (linearised, legible degradation)
// ---------------------------------------------------------------------------

class _TableView extends StatelessWidget {
  const _TableView({
    required this.rows,
    required this.colors,
    required this.family,
    required this.step,
  });

  final List<List<String>> rows;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  @override
  Widget build(BuildContext context) {
    final bodyStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.body,
    ).copyWith(color: colors.readingText);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Table(
        border: TableBorder.all(color: colors.readingDivider),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        children: [
          for (final row in rows)
            TableRow(
              children: [
                for (final cell in row)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Text(cell, style: bodyStyle),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Footnote marker (reachable, styled — popup deferred to Phase-2)
// ---------------------------------------------------------------------------

class _FootnoteView extends StatelessWidget {
  const _FootnoteView({
    required this.footnote,
    required this.colors,
    required this.family,
    required this.step,
  });

  final Fb2Footnote footnote;
  final ReadingThemeColors colors;
  final ReadingFontFamily family;
  final ReadingFontSizeStep step;

  @override
  Widget build(BuildContext context) {
    final markerStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
    ).copyWith(color: colors.readingLink, fontWeight: FontWeight.w700);
    final noteStyle = ReadingTextStyles.resolve(
      family: family,
      step: step,
      role: ReadingTextRole.caption,
    ).copyWith(color: colors.readingTextSecondary);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: SelectableText.rich(
        TextSpan(
          children: [
            TextSpan(text: '${footnote.marker} ', style: markerStyle),
            if (footnote.noteText.isNotEmpty)
              TextSpan(text: footnote.noteText, style: noteStyle),
          ],
        ),
      ),
    );
  }
}
