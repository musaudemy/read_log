// Reading-theme token specs (design-spec Part C). Asserts the exact palette hex,
// the 6-step body size table, the title scale, and that ReadingTextStyles
// composes the right size/weight/style/family per role.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:read_log/core/theme/reading_theme.dart';

void main() {
  group('ReadingThemeColors palettes (exact spec hex)', () {
    test('paper', () {
      const p = ReadingThemeColors.paper;
      expect(p.readingBackground, const Color(0xFFFAF8F4));
      expect(p.readingText, const Color(0xFF1A1A1A));
      expect(p.readingTextSecondary, const Color(0xFF5C5C5C));
      expect(p.readingLink, const Color(0xFF4F5BD5));
      expect(p.readingDivider, const Color(0xFFE3DED3));
      expect(p.readingSelection, const Color(0x334F5BD5));
      expect(p.isDark, isFalse);
    });

    test('sepia', () {
      const s = ReadingThemeColors.sepia;
      expect(s.readingBackground, const Color(0xFFF4ECD8));
      expect(s.readingText, const Color(0xFF3A2F1B));
      expect(s.readingLink, const Color(0xFF8A5A2B));
      expect(s.isDark, isFalse);
    });

    test('night', () {
      const n = ReadingThemeColors.night;
      expect(n.readingBackground, const Color(0xFF121212));
      expect(n.readingText, const Color(0xFFD9D4CC));
      expect(n.readingLink, const Color(0xFF9FA8FF));
      expect(n.readingDivider, const Color(0xFF2A2A2A));
      expect(n.isDark, isTrue);
    });

    test('of() resolves each palette; lerp + copyWith are sane', () {
      expect(
        ReadingThemeColors.of(ReadingPalette.paper),
        ReadingThemeColors.paper,
      );
      expect(
        ReadingThemeColors.of(ReadingPalette.night),
        ReadingThemeColors.night,
      );
      final lerped = ReadingThemeColors.paper.lerp(
        ReadingThemeColors.night,
        0.0,
      );
      expect(lerped, ReadingThemeColors.paper);
      final copy = ReadingThemeColors.paper.copyWith(
        readingText: const Color(0xFF000000),
      );
      expect(copy.readingText, const Color(0xFF000000));
      expect(
        copy.readingBackground,
        ReadingThemeColors.paper.readingBackground,
      );
    });
  });

  group('ReadingTokens type scale', () {
    test('the 6 body steps carry the exact spec sizes + heights', () {
      const steps = ReadingTokens.bodySizeSteps;
      expect(steps[ReadingFontSizeStep.xs]!.fontSize, 15);
      expect(steps[ReadingFontSizeStep.xs]!.height, 1.5);
      expect(steps[ReadingFontSizeStep.sm]!.fontSize, 17);
      expect(steps[ReadingFontSizeStep.md]!.fontSize, 19);
      expect(steps[ReadingFontSizeStep.md]!.height, 1.55);
      expect(steps[ReadingFontSizeStep.lg]!.fontSize, 21);
      expect(steps[ReadingFontSizeStep.xl]!.fontSize, 24);
      expect(steps[ReadingFontSizeStep.xl]!.height, 1.6);
      expect(steps[ReadingFontSizeStep.xxl]!.fontSize, 28);
      expect(ReadingTokens.defaultStep, ReadingFontSizeStep.md);
      expect(ReadingTokens.titleScale, 1.5);
      expect(ReadingTokens.captionSizeDelta, -2);
    });

    test('stepUp/stepDown clamp at the ends', () {
      expect(
        ReadingTokens.stepUp(ReadingFontSizeStep.md),
        ReadingFontSizeStep.lg,
      );
      expect(
        ReadingTokens.stepDown(ReadingFontSizeStep.md),
        ReadingFontSizeStep.sm,
      );
      expect(
        ReadingTokens.stepUp(ReadingFontSizeStep.xxl),
        ReadingFontSizeStep.xxl,
      );
      expect(
        ReadingTokens.stepDown(ReadingFontSizeStep.xs),
        ReadingFontSizeStep.xs,
      );
      expect(ReadingTokens.isMaxStep(ReadingFontSizeStep.xxl), isTrue);
      expect(ReadingTokens.isMinStep(ReadingFontSizeStep.xs), isTrue);
    });

    // The new `compact` line-spacing step: 5 monotonic steps, compact the
    // tightest (below the former `tight` floor), no schema change.
    test('line-spacing steps: 5 entries, monotonic compact<tight<…<loose', () {
      const h = ReadingTokens.lineSpacingHeights;
      expect(h.length, 5);
      expect(h[ReadingLineSpacing.compact], 1.05);
      expect(h[ReadingLineSpacing.tight], 1.25);
      expect(h[ReadingLineSpacing.normal], 1.45);
      expect(h[ReadingLineSpacing.relaxed], 1.7);
      expect(h[ReadingLineSpacing.loose], 1.95);

      const ordered = ReadingTokens.orderedLineSpacings;
      expect(ordered.length, 5);
      expect(ordered.first, ReadingLineSpacing.compact);
      expect(ordered.last, ReadingLineSpacing.loose);
      for (var i = 1; i < ordered.length; i++) {
        expect(
          ReadingTokens.lineHeightFor(ordered[i]),
          greaterThan(ReadingTokens.lineHeightFor(ordered[i - 1])),
          reason: '${ordered[i]} must be looser than ${ordered[i - 1]}',
        );
      }
      // compact is genuinely tighter than the former floor (tight), and a clean
      // ≥ 1.0 so adjacent lines never clip.
      expect(
        ReadingTokens.lineHeightFor(ReadingLineSpacing.compact),
        lessThan(ReadingTokens.lineHeightFor(ReadingLineSpacing.tight)),
      );
      expect(
        ReadingTokens.lineHeightFor(ReadingLineSpacing.compact),
        greaterThanOrEqualTo(1.0),
      );
      expect(ReadingTokens.defaultLineSpacing, ReadingLineSpacing.normal);
    });

    test('lineSpacingUp/Down clamp at the ends', () {
      expect(
        ReadingTokens.lineSpacingDown(ReadingLineSpacing.normal),
        ReadingLineSpacing.tight,
      );
      expect(
        ReadingTokens.lineSpacingUp(ReadingLineSpacing.normal),
        ReadingLineSpacing.relaxed,
      );
      expect(
        ReadingTokens.lineSpacingDown(ReadingLineSpacing.compact),
        ReadingLineSpacing.compact,
      );
      expect(
        ReadingTokens.lineSpacingUp(ReadingLineSpacing.loose),
        ReadingLineSpacing.loose,
      );
      expect(
        ReadingTokens.isMinLineSpacing(ReadingLineSpacing.compact),
        isTrue,
      );
      expect(ReadingTokens.isMaxLineSpacing(ReadingLineSpacing.loose), isTrue);
      expect(
        ReadingTokens.isMinLineSpacing(ReadingLineSpacing.tight),
        isFalse,
      );
    });
  });

  group('ReadingTextStyles.resolve', () {
    test('body uses the step size + family stack; color omitted', () {
      final body = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.body,
      );
      expect(body.fontSize, 19);
      // reader-display-2 (v7): the body line-height is the line-spacing knob's
      // resolved multiplier (default `normal` = 1.45) — it OVERRIDES the per-step
      // `bodySizeSteps` height. The per-step height constants still exist (tested
      // above) but the body role no longer reads them directly.
      expect(
        body.height,
        ReadingTokens.lineHeightFor(ReadingLineSpacing.normal),
      );
      expect(body.height, 1.45);
      // The default base weight is regular (w400) — unchanged from pre-v7.
      expect(body.fontWeight, FontWeight.w400);
      expect(body.fontFamily, ReadingTokens.serifFamily);
      expect(body.color, isNull, reason: 'color is applied by the canvas');
    });

    // reader-display-2: the body weight + line-spacing knobs drive the resolved
    // style; strong derives a still-bolder weight from the base.
    test('fontWeight + lineSpacing knobs drive the body style', () {
      final body = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.body,
        fontWeight: ReadingFontWeight.medium,
        lineSpacing: ReadingLineSpacing.relaxed,
      );
      expect(body.fontWeight, FontWeight.w500); // medium base
      expect(body.height, 1.7); // relaxed leading

      // Strong over a light base stays bold (>= w700) and bolder than the base.
      final strongLight = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.strong,
        fontWeight: ReadingFontWeight.light,
      );
      expect(strongLight.fontWeight, FontWeight.w700);
      // Headings keep their OWN w700 weight regardless of the body weight knob.
      final title = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.title,
        fontWeight: ReadingFontWeight.light,
        lineSpacing: ReadingLineSpacing.loose,
      );
      expect(title.fontWeight, FontWeight.w700);
      // Structural — the title keeps its own height, not the line-spacing knob.
      expect(title.height, ReadingTokens.titleHeight);
    });

    test('title scales the body size by titleScale, bold, serif-led', () {
      final title = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.title,
      );
      expect(title.fontSize, (19 * 1.5).roundToDouble());
      expect(title.fontWeight, FontWeight.w700);
      expect(title.fontFamily, ReadingTokens.serifFamily);
    });

    test('title follows Sans when the user picked Sans (respect the choice)',
        () {
      final title = ReadingTextStyles.resolve(
        family: ReadingFontFamily.sans,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.title,
      );
      expect(title.fontFamily, ReadingTokens.sansFamily);
    });

    test('emphasis = italic same size; strong = bold same size', () {
      final em = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.lg,
        role: ReadingTextRole.emphasis,
      );
      expect(em.fontStyle, FontStyle.italic);
      expect(em.fontSize, 21);
      final strong = ReadingTextStyles.resolve(
        family: ReadingFontFamily.serif,
        step: ReadingFontSizeStep.lg,
        role: ReadingTextRole.strong,
      );
      expect(strong.fontWeight, FontWeight.w700);
      expect(strong.fontSize, 21);
    });

    test('caption = bodySize + captionSizeDelta, italic', () {
      final cap = ReadingTextStyles.resolve(
        family: ReadingFontFamily.sans,
        step: ReadingFontSizeStep.md,
        role: ReadingTextRole.caption,
      );
      expect(cap.fontSize, 19 - 2);
      expect(cap.fontStyle, FontStyle.italic);
      expect(cap.fontFamily, ReadingTokens.sansFamily);
    });
  });
}
