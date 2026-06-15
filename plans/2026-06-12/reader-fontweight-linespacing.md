# Reader display settings — font weight + line spacing

> **Status:** ready → implementing (TDD). Owner wants clean, well-tested code.
> Two NEW per-book reader display settings, mirroring the existing
> font-size/family/**margin** pattern exactly (domain → codec → `ReaderSettings`
> table column → DAO resolver → cubit setter → right-side panel control → applied
> in the node body text). Serif/sans toggle KEPT — "font" meant font WEIGHT;
> "spaces" = line spacing.

## Scope

1. **`ReadingFontWeight { light, regular, medium, semibold }`** → `FontWeight
   .w300/w400/w500/w600` (resolved BODY-base weight). Default `regular` (w400).
2. **`ReadingLineSpacing { tight, normal, relaxed, loose }`** → a `height`
   **multiplier override** `1.25 / 1.45 / 1.7 / 1.95`. Default `normal` (≈ the
   current ~1.5–1.55 per-step body leading). Clearly-distinct steps.

Both are per-book ReaderSettings (global default + per-book override), exactly
like `readingMargin`.

## The two value maps (single home — `reading_theme.dart`)

| `ReadingFontWeight` | `FontWeight` |
|---|---|
| light | w300 |
| regular | w400 (default) |
| medium | w500 |
| semibold | w600 |

| `ReadingLineSpacing` | height multiplier |
|---|---|
| tight | 1.25 |
| normal | 1.45 (default) |
| relaxed | 1.7 |
| loose | 1.95 |

`ReadingTokens.fontWeightValue(...)` + `ReadingTokens.lineHeightFor(...)` are the
ONE mapping home (named constants, no raw literals at call sites).

## Strong-vs-base composition (the non-obvious bit)

The body BASE weight becomes `settings.fontWeight`'s resolved `FontWeight`. A
**strong** (`<strong>`) run must stay clearly bolder than the base even under a
`light` base — so `strong` resolves to `max(base + 3 steps, w700)` capped at w900
(`ReadingTokens.strongWeightFor(base)`): light(w300)→w700, regular(w400)→w700,
medium(w500)→w800, semibold(w600)→w900. Emphasis(italic), code(mono) and
sup/sub keep their existing treatment over the new base weight; headings/subtitle
keep their own w700+ scale (independent of the body weight knob).

`lineSpacing` height overrides the per-step body leading on the **prose body
roles** (body/emphasis/strong/caption/quote/attribution/code) — the same set
highlight/selection/indent compose over. Headings/subtitle keep their own
title/subtitle height (a heading's leading is structural, not the body knob).

## Schema v6 → v7

Add nullable `fontWeight TEXT` + `lineSpacing TEXT` to `reader_settings`. Bump
`schemaVersion` 6→**7**. `if (from < 7) { addColumn(fontWeight) + addColumn(
lineSpacing), each guarded by _columnExists }` (leave from<2..from<6 intact; keep
beforeOpen PRAGMA). Resolver resolves `perBook ?? global ?? default` for both.
New frozen `test/helpers/v6_schema.dart` fixture for the migration test.
Regen Drift. Backup snapshot is generic → the two columns auto-covered (NOT
denylisted) → schema-coverage guard stays green.

## Threading the resolved style into the body

`ReadingTextStyles.resolve` gains optional `fontWeight: ReadingFontWeight` +
`lineSpacing: ReadingLineSpacing` (defaulting to `regular`/`normal`, so the many
existing call sites + tests keep compiling and rendering identically). The node
views (`Fb2NodeView` → `_ParagraphView`/quote/etc., `_RunStyler`) +
`ReaderListItem` gain `fontWeight`/`lineSpacing` params; `reader_page.dart` passes
`state.settings.fontWeight` / `state.settings.lineSpacing`.

## Habits banner

Habits epic banners (`plans/2026-06-11/habits-simplification.md` + its
test-specs) currently say Habits = v7. Since THIS change takes v7, update them to
the **next free schema version at implementation time (now v8)**: ladder
v4→v5(controls)→v6(bookmarks/highlights)→v7(font-weight/line-spacing)→v8(habits).

## Tests (TDD)

codec round-trip (both, unknown→default) · v6→v7 migration (schemaVersion==7 +
both columns exist + a settings row resolves them) · resolver default/override ·
cubit setters persist · panel controls drive setters · node-view: body gets the
resolved fontWeight + line-height; strong stays bold (≥w700) under a light base;
highlight + indent + justify still compose. Update existing `schemaVersion==6`
assertions to 7.

## Gates

analyze 0 · `dart format` changed files · full `fvm flutter test` (report count) ·
hard gates: reader_pop_scope, reader_offset_mapping, ac_nf5_grep,
reader_controls_dispatch_grep, C-C-GREP, backup schema-coverage guard · APK build
sanity (`--target-platform android-arm64,android-x64`).
